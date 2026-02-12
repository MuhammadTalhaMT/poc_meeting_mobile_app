import 'dart:async';

import 'package:burj/core/config/model_settings.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/domain/entities/analysis_result.dart';
import 'package:burj/domain/entities/merged_analysis_result.dart';
import 'package:burj/domain/entities/pipeline_event.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';
import 'package:burj/core/utils/wav_chunked_reader.dart';
import 'package:burj/domain/services/audio_converter_service.dart';
import 'package:burj/domain/services/llm_service.dart';
import 'package:burj/domain/services/ml_kit_speech_service.dart';
import 'package:burj/domain/services/transcription_worker.dart';
import 'package:burj/domain/services/whisper_kit_service.dart';

/// A chunk of transcribed text awaiting LLM analysis.
class _PendingChunk {
  final int chunkIndex;
  final String text;
  const _PendingChunk(this.chunkIndex, this.text);
}

/// Mutable state for the Whisper pipeline's observation + analysis queue.
class _AnalysisPipelineState {
  final merger = MergedAnalysisResult();
  final cumulativeTextParts = <String>[];
  final analysisQueue = <_PendingChunk>[];
  bool analysisRunning = false;
  bool transcriptionDone = false;
  // Stored for final analysis in _checkWhisperCompletion.
  ScoringRubric? rubric;
  ModelSettings? settings;
}

/// Orchestrates the audio processing pipeline.
///
/// **Whisper path**: pipeline parallelism — transcribe chunk N+1 in a background
/// isolate while analyzing chunk N on the main isolate.
///
/// **ML Kit path**: per-segment — transcribe a 60s segment, then immediately
/// run full LLM analysis on it before moving to the next segment. Pulse data
/// is derived from the analysis result (no separate call).
///
/// Flow:
/// 1. Convert audio → WAV (main isolate, FFmpeg)
/// 2. Transcribe (background isolate for Whisper, EventChannel for ML Kit)
/// 3. Analyze — Whisper: concurrent with step 2; ML Kit: after step 2 completes
/// 4. Emit progressive [PipelineEvent]s for UI updates
class ChunkedPipelineService {
  static const defaultChunkDuration = Duration(minutes: 5);

  final AudioConverterService _audioConverter;
  final LlmService _llmService;
  final WhisperKitService _whisperKitService = WhisperKitService();

  TranscriptionWorker? _worker;
  StreamSubscription<WorkerEvent>? _workerSubscription;
  StreamSubscription<MlKitTranscriptionEvent>? _mlKitSubscription;
  bool _cancelled = false;

  // ML Kit state -- class-level so stopTranscriptionAndAnalyze() can access it.
  Completer<void>? _transcriptionCompleter;
  List<String> _mlKitTextParts = [];
  String _mlKitLastPartial = '';
  StreamController<PipelineEvent>? _activeController;
  MergedAnalysisResult? _mlKitMerger;

  // Whisper state -- class-level so stopTranscriptionAndAnalyze() can access it.
  _AnalysisPipelineState? _whisperState;

  /// Set by [stopTranscriptionAndAnalyze] to break the segment loop.
  bool _stopRequested = false;

  ChunkedPipelineService({
    AudioConverterService? audioConverter,
    LlmService? llmService,
  })  : _audioConverter = audioConverter ?? AudioConverterService(),
        _llmService = llmService ?? LlmService();

  /// Run the full pipeline. Returns a stream of [PipelineEvent]s.
  Stream<PipelineEvent> process({
    required String audioFilePath,
    required ScoringRubric rubric,
    required ModelSettings settings,
    Duration chunkDuration = defaultChunkDuration,
  }) {
    final controller = StreamController<PipelineEvent>();
    _runPipeline(
      controller: controller,
      audioFilePath: audioFilePath,
      rubric: rubric,
      settings: settings,
      chunkDuration: chunkDuration,
    );
    return controller.stream;
  }

  /// Internal async driver.
  Future<void> _runPipeline({
    required StreamController<PipelineEvent> controller,
    required String audioFilePath,
    required ScoringRubric rubric,
    required ModelSettings settings,
    required Duration chunkDuration,
  }) async {
    _cancelled = false;
    _stopRequested = false;

    try {
      // Step 1: Convert to WAV.
      logger.i('Pipeline: converting audio to WAV...');
      final wavPath = await _audioConverter.convertToWav(audioFilePath);
      if (_cancelled) {
        _emitCancelled(controller, [], null);
        return;
      }

      // Step 2: Ensure LLM is loaded.
      final needsReload = !_llmService.isModelLoaded ||
          (settings.llmProvider != 'on_device' &&
              _llmService.loadedModelPath != settings.llmModelPath) ||
          _llmService.activeProvider != settings.llmProvider;
      if (needsReload) {
        logger.i('Pipeline: loading LLM model...');
        await _llmService.loadModel(
          modelPath: settings.llmModelPath,
          preferredBackend: settings.preferredBackend,
          llmProvider: settings.llmProvider,
          modelType: settings.llmModelType,
        );
      }
      if (_cancelled) {
        _emitCancelled(controller, [], null);
        return;
      }

      // Step 3: Branch by transcription provider.
      if (settings.transcriptionProvider == 'ml_kit') {
        await _runMlKitTranscription(
          controller: controller,
          wavPath: wavPath,
          rubric: rubric,
          settings: settings,
        );
      } else if (settings.transcriptionProvider == 'whisper_kit') {
        await _runWhisperKitTranscription(
          controller: controller,
          wavPath: wavPath,
          rubric: rubric,
          settings: settings,
          chunkDuration: chunkDuration,
        );
      } else {
        await _runWhisperTranscription(
          controller: controller,
          wavPath: wavPath,
          rubric: rubric,
          settings: settings,
          chunkDuration: chunkDuration,
        );
      }
    } catch (e) {
      logger.e('Pipeline error: $e');
      controller.add(PipelineError(message: e.toString()));
      await controller.close();
      _cleanup();
    }
  }

  // ===========================================================================
  // ML Kit path -- transcribe all audio, then analyze once at the end
  // ===========================================================================

  /// Max retries when ML Kit fails at startup with AICore runtime limits.
  static const int _mlKitStartRetries = 2;
  static const int _mlKitRetryDelayMs = 5000;

  Future<void> _runMlKitTranscription({
    required StreamController<PipelineEvent> controller,
    required String wavPath,
    required ScoringRubric rubric,
    required ModelSettings settings,
  }) async {
    for (var attempt = 0; attempt <= _mlKitStartRetries; attempt++) {
      final retryable = await _attemptMlKitTranscription(
        controller: controller,
        wavPath: wavPath,
        settings: settings,
      );

      if (!retryable) break; // success or non-retryable error

      // Retryable AICore error — wait and try again.
      if (attempt < _mlKitStartRetries && !_cancelled) {
        final delaySec = _mlKitRetryDelayMs ~/ 1000;
        logger.i('Pipeline: AICore runtime limit — '
            'retrying in ${delaySec}s (attempt ${attempt + 2}/${_mlKitStartRetries + 1})...');
        controller.add(PipelineError(
          message: 'AICore busy — retrying in ${delaySec}s...',
        ));
        await Future<void>.delayed(
            const Duration(milliseconds: _mlKitRetryDelayMs));
      } else {
        // Out of retries.
        controller.add(const PipelineError(
          message: 'AICore runtime limits reached. '
              'Please wait a minute and try again.',
        ));
        await controller.close();
        _cleanup();
        return;
      }
    }

    // Cancel the subscription (no-op if already done).
    _mlKitSubscription?.cancel();
    _mlKitSubscription = null;

    if (_cancelled) {
      _emitCancelled(controller, _mlKitTextParts, _mlKitMerger);
      return;
    }

    // --- All transcription done — run final analysis on complete text ---
    final fullText = _mlKitTextParts.join(' ');

    if (fullText.trim().isNotEmpty && !_stopRequested) {
      logger.i('Pipeline: ML Kit transcription complete, '
          'running final analysis on ${fullText.length} chars');

      controller.add(const ChunkAnalysisStarted(chunkIndex: 0));

      final finalParsed = await _streamAnalysis(
        controller: controller,
        chunkIndex: 0,
        text: fullText,
        rubric: rubric,
        settings: settings,
      );

      if (finalParsed != null) {
        _mlKitMerger?.addChunkResult(0, finalParsed, fullText);
      }

      final mergedResult =
          finalParsed ?? _mergerResult(_mlKitMerger);
      if (mergedResult != null) {
        controller.add(ChunkAnalysisCompleted(
          chunkIndex: 0,
          chunkResult: finalParsed,
          runningMergedResult: mergedResult,
        ));
      }
    }

    controller.add(PipelineCompleted(
      fullTranscription: fullText,
      finalMergedResult: _mergerResult(_mlKitMerger),
    ));
    await controller.close();
    _cleanup();
  }

  /// Stream the entire WAV file through ML Kit in one go (no segmentation).
  /// Returns `true` if the error is retryable (AICore runtime limits at
  /// startup), `false` otherwise.
  Future<bool> _attemptMlKitTranscription({
    required StreamController<PipelineEvent> controller,
    required String wavPath,
    required ModelSettings settings,
  }) async {
    logger.i('Pipeline: using ML Kit speech recognition (whole file)...');
    final mlKit = MlKitSpeechService();
    _activeController = controller;
    _mlKitTextParts = [];
    _mlKitLastPartial = '';
    _mlKitMerger = MergedAnalysisResult();

    bool transcriptionStartedEmitted = false;
    int segmentIndex = 0;

    controller.add(const PipelineStarted(
      totalDurationSeconds: 0,
      totalChunks: 0,
    ));

    if (_cancelled) {
      _emitCancelled(controller, [], null);
      return false;
    }

    _transcriptionCompleter = Completer<void>();

    final stream = mlKit.transcribeStream(
      wavPath,
      locale: settings.whisperLanguage,
    );

    _mlKitSubscription = stream.listen(
      (event) {
        if (_cancelled || _stopRequested) return;

        if (!transcriptionStartedEmitted) {
          transcriptionStartedEmitted = true;
          controller.add(const ChunkTranscriptionStarted(
            chunkIndex: 0,
            totalChunks: 1,
            chunkStartSeconds: 0,
            chunkEndSeconds: 0,
          ));
        }

        switch (event) {
          case MlKitPartialText():
            _mlKitLastPartial = event.text;
            controller.add(ChunkTranscriptionPartialText(
              chunkIndex: segmentIndex,
              text: event.text,
            ));

          case MlKitFinalText():
            _mlKitLastPartial = '';
            final segIdx = segmentIndex++;
            logger.i('Pipeline: ML Kit final text $segIdx '
                '(${event.text.length} chars)');
            if (event.text.isNotEmpty) {
              _mlKitTextParts.add(event.text);
            }
            controller.add(ChunkTranscriptionCompleted(
              chunkIndex: segIdx,
              chunkText: event.text,
              cumulativeText: _mlKitTextParts.join(' '),
            ));

          case MlKitCompleted():
            _finalizeMlKitPartial(controller, segmentIndex);
            logger.i('Pipeline: ML Kit transcription complete '
                '(${_mlKitTextParts.length} parts, '
                '${_mlKitTextParts.join(" ").length} chars)');
            if (!_transcriptionCompleter!.isCompleted) {
              _transcriptionCompleter!.complete();
            }
        }
      },
      onError: (e) {
        logger.e('Pipeline: ML Kit stream error: $e');
        if (!_transcriptionCompleter!.isCompleted) {
          _transcriptionCompleter!.completeError(e);
        }
      },
      onDone: () {
        if (!_transcriptionCompleter!.isCompleted) {
          _finalizeMlKitPartial(controller, segmentIndex);
          _transcriptionCompleter!.complete();
        }
      },
    );

    // Wait for the entire file to finish.
    try {
      await _transcriptionCompleter!.future;
    } catch (e) {
      _mlKitSubscription?.cancel();
      _mlKitSubscription = null;

      final msg = e.toString();

      // Retryable AICore startup error (only if no text yet).
      if (msg.contains('AICORE_NOT_ENABLED_RUNTIME_LIMITS') &&
          _mlKitTextParts.isEmpty) {
        return true; // retryable
      }

      logger.e('Pipeline: ML Kit error: $msg');
      controller.add(PipelineError(message: msg));
    }

    _mlKitSubscription?.cancel();
    _mlKitSubscription = null;

    logger.i('Pipeline: ML Kit transcription done '
        '(${_mlKitTextParts.length} parts, '
        '${_mlKitTextParts.join(" ").length} chars, '
        'stop=$_stopRequested)');
    return false; // success — not retryable
  }

  /// Finalize any lingering partial text from ML Kit (happens when audio ends
  /// mid-sentence — ML Kit sends CompletedResponse without a final FinalText).
  void _finalizeMlKitPartial(
      StreamController<PipelineEvent> controller, int segmentIndex) {
    if (_mlKitLastPartial.isNotEmpty) {
      final text = _mlKitLastPartial;
      _mlKitLastPartial = '';
      logger.i('Pipeline: finalizing lingering partial text '
          '($segmentIndex, ${text.length} chars)');
      if (text.trim().isNotEmpty) {
        _mlKitTextParts.add(text);
      }
      controller.add(ChunkTranscriptionCompleted(
        chunkIndex: segmentIndex,
        chunkText: text,
        cumulativeText: _mlKitTextParts.join(' '),
      ));
    }
  }

  /// Stop transcription and immediately proceed to analysis on whatever text
  /// has been collected so far. Works for both ML Kit and Whisper paths.
  void stopTranscriptionAndAnalyze() {
    _stopRequested = true;

    // --- ML Kit path ---
    _mlKitSubscription?.cancel();
    _mlKitSubscription = null;

    // Finalize lingering partial text.
    if (_mlKitLastPartial.isNotEmpty && _activeController != null) {
      final text = _mlKitLastPartial;
      _mlKitLastPartial = '';
      if (text.trim().isNotEmpty) {
        _mlKitTextParts.add(text);
      }
      _activeController!.add(ChunkTranscriptionCompleted(
        chunkIndex: _mlKitTextParts.length - 1,
        chunkText: text,
        cumulativeText: _mlKitTextParts.join(' '),
      ));
    }

    // Unblock the current segment so the loop exits.
    if (_transcriptionCompleter != null &&
        !_transcriptionCompleter!.isCompleted) {
      _transcriptionCompleter!.complete();
    }

    // --- Whisper path ---
    // Cancel the background worker and trigger final analysis.
    _workerSubscription?.cancel();
    _workerSubscription = null;
    _worker?.cancel();

    final state = _whisperState;
    if (state != null && _activeController != null && !state.transcriptionDone) {
      state.transcriptionDone = true;
      state.analysisQueue.clear();
      // Wait for any in-progress observation to finish, then run final analysis.
      if (!state.analysisRunning) {
        _checkWhisperCompletion(state: state, controller: _activeController!);
      }
      // If analysisRunning is true, _drainObservationQueue will call
      // _checkWhisperCompletion when it finishes (it checks _stopRequested).
    }
  }

  // ===========================================================================
  // Whisper path — chunked, background isolate based, pipeline parallelism
  // ===========================================================================

  /// Drains the Whisper observation queue. Each chunk gets a single lightweight
  /// [observe()] call (not full 3-call analysis). Observations accumulate as a
  /// growing list in the UI. Full analysis runs once at the end.
  Future<void> _drainObservationQueue({
    required _AnalysisPipelineState state,
    required StreamController<PipelineEvent> controller,
  }) async {
    if (state.analysisRunning || _cancelled) return;

    while (state.analysisQueue.isNotEmpty && !_cancelled && !_stopRequested) {
      state.analysisRunning = true;
      final pending = state.analysisQueue.removeAt(0);

      logger.i('Pipeline: observing chunk ${pending.chunkIndex} '
          '(${pending.text.length} chars)');

      final observation = await _llmService.observe(pending.text);

      if (_cancelled || _stopRequested) {
        state.analysisRunning = false;
        break;
      }

      if (observation != null && observation.isNotEmpty) {
        controller.add(SegmentObservation(
          chunkIndex: pending.chunkIndex,
          observation: observation,
        ));
      }

      state.analysisRunning = false;
    }

    _checkWhisperCompletion(state: state, controller: controller);
  }

  /// If Whisper transcription is finished and no observations are pending,
  /// run full analysis on the complete text, then emit [PipelineCompleted].
  Future<void> _checkWhisperCompletion({
    required _AnalysisPipelineState state,
    required StreamController<PipelineEvent> controller,
  }) async {
    if (!state.transcriptionDone ||
        state.analysisQueue.isNotEmpty ||
        state.analysisRunning ||
        _cancelled) {
      return;
    }

    final fullText = state.cumulativeTextParts.join(' ');

    // Run full analysis on the complete transcription.
    if (fullText.trim().isNotEmpty && state.rubric != null) {
      logger.i('Pipeline: running final analysis on ${fullText.length} chars');

      controller.add(const ChunkAnalysisStarted(chunkIndex: 0));

      final finalParsed = await _streamAnalysis(
        controller: controller,
        chunkIndex: 0,
        text: fullText,
        rubric: state.rubric!,
        settings: state.settings!,
      );

      if (finalParsed != null) {
        state.merger.addChunkResult(0, finalParsed, fullText);
      }

      controller.add(ChunkAnalysisCompleted(
        chunkIndex: 0,
        chunkResult: finalParsed,
        runningMergedResult:
            finalParsed ?? state.merger.toAnalysisResult(),
      ));
    }

    controller.add(PipelineCompleted(
      fullTranscription: fullText,
      finalMergedResult: _mergerResult(state.merger),
    ));
    controller.close();
    _cleanup();
  }

  Future<void> _runWhisperTranscription({
    required StreamController<PipelineEvent> controller,
    required String wavPath,
    required ScoringRubric rubric,
    required ModelSettings settings,
    required Duration chunkDuration,
  }) async {
    logger.i('Pipeline: spawning transcription worker...');
    _activeController = controller;
    _worker = await TranscriptionWorker.spawn();
    if (_cancelled) {
      _cleanup();
      _emitCancelled(controller, [], null);
      return;
    }

    final workerStream = _worker!.transcribe(
      wavPath: wavPath,
      modelSize: settings.whisperModelSize,
      language: settings.whisperLanguage,
      translate: settings.whisperTranslate,
      chunkDuration: chunkDuration,
    );

    final state = _AnalysisPipelineState()
      ..rubric = rubric
      ..settings = settings;
    _whisperState = state;
    int totalChunks = 0;

    _workerSubscription = workerStream.listen(
      (event) {
        if (_cancelled) return;

        switch (event) {
          case WorkerStarted():
            totalChunks = event.totalChunks;
            controller.add(PipelineStarted(
              totalDurationSeconds: event.totalDurationSeconds,
              totalChunks: event.totalChunks,
            ));

          case WorkerChunkStarted():
            controller.add(ChunkTranscriptionStarted(
              chunkIndex: event.chunkIndex,
              totalChunks: totalChunks,
              chunkStartSeconds: event.startSeconds,
              chunkEndSeconds: event.endSeconds,
            ));

          case WorkerSegmentProgress():
            controller.add(ChunkTranscriptionProgress(
              chunkIndex: event.chunkIndex,
              completedSegments: event.completedSegments,
              totalSegments: event.totalSegments,
            ));

          case WorkerChunkCompleted():
            if (event.text.isNotEmpty) {
              state.cumulativeTextParts.add(event.text);
            }
            final cumulativeText = state.cumulativeTextParts.join(' ');

            controller.add(ChunkTranscriptionCompleted(
              chunkIndex: event.chunkIndex,
              chunkText: event.text,
              cumulativeText: cumulativeText,
            ));

            if (event.text.trim().isNotEmpty) {
              state.analysisQueue
                  .add(_PendingChunk(event.chunkIndex, event.text));
              _drainObservationQueue(
                state: state,
                controller: controller,
              );
            }

          case WorkerCompleted():
            state.transcriptionDone = true;
            logger.i('Pipeline: all transcription done, '
                '${state.analysisQueue.length} chunks pending analysis');
            if (!state.analysisRunning && state.analysisQueue.isEmpty) {
              _checkWhisperCompletion(state: state, controller: controller);
            }

          case WorkerError():
            controller.add(PipelineError(message: event.message));
            controller.close();
            _cleanup();
        }
      },
      onError: (e) {
        logger.e('Pipeline worker stream error: $e');
        controller.add(PipelineError(message: e.toString()));
        controller.close();
        _cleanup();
      },
    );
  }

  // ===========================================================================
  // whisper_kit path — whisper.cpp via FFI, runs in its own Isolate.run()
  // ===========================================================================

  Future<void> _runWhisperKitTranscription({
    required StreamController<PipelineEvent> controller,
    required String wavPath,
    required ScoringRubric rubric,
    required ModelSettings settings,
    required Duration chunkDuration,
  }) async {
    logger.i('Pipeline: using whisper_kit (whisper.cpp)...');
    _activeController = controller;

    // Initialize whisper_kit with the selected model.
    try {
      await _whisperKitService.initialize(
        modelSize: settings.whisperModelSize,
        language: settings.whisperLanguage,
        translate: settings.whisperTranslate,
      );
    } catch (e) {
      controller.add(PipelineError(message: 'WhisperKit init failed: $e'));
      await controller.close();
      _cleanup();
      return;
    }

    if (_cancelled) {
      _emitCancelled(controller, [], null);
      return;
    }

    // Open WAV for chunked reading.
    final reader = await WavChunkedReader.open(wavPath);
    final totalChunks = reader.chunkCount(chunkDuration);
    final chunkSeconds = chunkDuration.inMilliseconds / 1000.0;

    final state = _AnalysisPipelineState()
      ..rubric = rubric
      ..settings = settings;
    _whisperState = state;

    controller.add(PipelineStarted(
      totalDurationSeconds: reader.durationSeconds,
      totalChunks: totalChunks,
    ));

    for (int i = 0; i < totalChunks; i++) {
      if (_cancelled || _stopRequested) break;

      final startSecs = i * chunkSeconds;
      final endSecs =
          (startSecs + chunkSeconds).clamp(0.0, reader.durationSeconds);

      controller.add(ChunkTranscriptionStarted(
        chunkIndex: i,
        totalChunks: totalChunks,
        chunkStartSeconds: startSecs,
        chunkEndSeconds: endSecs,
      ));

      final samples = await reader.readChunk(i, chunkDuration);
      if (_cancelled || _stopRequested) break;

      // whisper_kit runs transcription in Isolate.run() internally.
      final text = await _whisperKitService.transcribeSamples(
        samples,
        reader.sampleRate,
        onSegmentProgress: (completed, total) {
          controller.add(ChunkTranscriptionProgress(
            chunkIndex: i,
            completedSegments: completed,
            totalSegments: total,
          ));
        },
      );

      if (_cancelled || _stopRequested) break;

      if (text.isNotEmpty) {
        state.cumulativeTextParts.add(text);
      }
      final cumulativeText = state.cumulativeTextParts.join(' ');

      controller.add(ChunkTranscriptionCompleted(
        chunkIndex: i,
        chunkText: text,
        cumulativeText: cumulativeText,
      ));

      // Queue observation for this chunk.
      if (text.trim().isNotEmpty) {
        state.analysisQueue.add(_PendingChunk(i, text));
        _drainObservationQueue(state: state, controller: controller);
      }
    }

    await reader.close();

    state.transcriptionDone = true;
    logger.i('Pipeline: whisper_kit transcription done, '
        '${state.analysisQueue.length} chunks pending observation');

    if (!state.analysisRunning && state.analysisQueue.isEmpty) {
      _checkWhisperCompletion(state: state, controller: controller);
    }
  }

  // ===========================================================================
  // Shared utilities
  // ===========================================================================

  /// Convert a [MergedAnalysisResult] to an [AnalysisResult] if it has data,
  /// otherwise return null.
  static AnalysisResult? _mergerResult(MergedAnalysisResult? merger) {
    if (merger == null || merger.chunksProcessed == 0) return null;
    return merger.toAnalysisResult();
  }

  /// Stream LLM analysis tokens for [text], emitting pipeline events.
  /// Returns the final parsed [AnalysisResult], or null if parsing failed.
  Future<AnalysisResult?> _streamAnalysis({
    required StreamController<PipelineEvent> controller,
    required int chunkIndex,
    required String text,
    required ScoringRubric rubric,
    required ModelSettings settings,
  }) async {
    final buf = StringBuffer();
    AnalysisResult? latestParsed;

    try {
      await for (final token in _llmService.analyze(
        text,
        rubric: rubric,
        temperature: settings.temperature,
        maxTokens: settings.maxTokens,
      )) {
        if (_cancelled || _stopRequested) break;

        final parsed = AnalysisResult.tryParse(token);
        if (parsed != null) {
          latestParsed = parsed;
          controller.add(ChunkAnalysisCompleted(
            chunkIndex: chunkIndex,
            chunkResult: parsed,
            runningMergedResult: parsed,
            isIntermediate: true,
          ));
        } else {
          buf.write(token);
          controller.add(ChunkAnalysisToken(
            chunkIndex: chunkIndex,
            token: token,
          ));
        }
      }
    } catch (e) {
      logger.w('Pipeline: LLM analysis failed for chunk $chunkIndex: $e');
    }

    return latestParsed ?? AnalysisResult.tryParse(buf.toString());
  }

  void _emitCancelled(
    StreamController<PipelineEvent> controller,
    List<String> textParts,
    MergedAnalysisResult? merger,
  ) {
    controller.add(PipelineCompleted(
      fullTranscription: textParts.join(' '),
      finalMergedResult: _mergerResult(merger),
    ));
    controller.close();
    _cleanup();
  }

  /// Cancel the in-progress pipeline. Partial results are preserved.
  void cancel() {
    _cancelled = true;
    _stopRequested = true;
    _worker?.cancel();
    // For ML Kit: cancel subscription and unblock the completer.
    _mlKitSubscription?.cancel();
    _mlKitSubscription = null;
    if (_transcriptionCompleter != null &&
        !_transcriptionCompleter!.isCompleted) {
      _transcriptionCompleter!.complete();
    }
  }

  void _cleanup() {
    _workerSubscription?.cancel();
    _workerSubscription = null;
    _mlKitSubscription?.cancel();
    _mlKitSubscription = null;
    _worker?.dispose();
    _worker = null;
    _whisperKitService.dispose();
    _transcriptionCompleter = null;
    _activeController = null;
    _stopRequested = false;
    _mlKitMerger = null;
    _whisperState = null;
  }

  void dispose() {
    cancel();
    _cleanup();
  }
}
