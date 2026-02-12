import 'dart:typed_data';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;
import 'package:burj/core/utils/logger.dart';
import 'package:burj/domain/services/model_download_service.dart';

/// On-device audio transcription using sherpa-onnx (ONNX runtime) with Whisper models.
/// Uses Silero VAD to segment long audio into chunks for Whisper (30s limit).
class WhisperService {
  sherpa_onnx.OfflineRecognizer? _recognizer;
  String? _currentModelSize;
  String? _currentLanguage;
  String? _currentTask;
  bool _isTranscribing = false;

  bool get isInitialized => _recognizer != null;
  bool get isTranscribing => _isTranscribing;
  String? get currentModelSize => _currentModelSize;

  /// Initialize or reinitialize with a whisper model size.
  /// Model files must already be downloaded via ModelDownloadService.
  Future<void> initialize({
    required String modelSize,
    String language = '',
    bool translate = false,
  }) async {
    final task = translate ? 'translate' : 'transcribe';
    final lang = language == 'auto' ? '' : language;

    // Skip if already initialized with same config
    if (_currentModelSize == modelSize &&
        _currentLanguage == lang &&
        _currentTask == task &&
        _recognizer != null) {
      logger.i('WhisperService already initialized with model: $modelSize');
      return;
    }

    // Check model files exist
    if (!await ModelDownloadService.isModelDownloaded(modelSize)) {
      throw StateError(
          'Whisper $modelSize model not downloaded. Download it from the Models tab first.');
    }

    // Free previous recognizer
    _recognizer?.free();
    _recognizer = null;

    final paths = await ModelDownloadService.modelPaths(modelSize);
    logger.i(
        'Initializing sherpa-onnx WhisperService: size=$modelSize, lang=$lang, task=$task');

    final config = sherpa_onnx.OfflineRecognizerConfig(
      model: sherpa_onnx.OfflineModelConfig(
        whisper: sherpa_onnx.OfflineWhisperModelConfig(
          encoder: paths['encoder']!,
          decoder: paths['decoder']!,
          language: lang,
          task: task,
        ),
        tokens: paths['tokens']!,
        modelType: 'whisper',
        numThreads: 4,
        debug: false,
      ),
    );

    _recognizer = sherpa_onnx.OfflineRecognizer(config);
    _currentModelSize = modelSize;
    _currentLanguage = lang;
    _currentTask = task;

    logger.i('WhisperService initialized with sherpa-onnx');
  }

  /// Transcribe a WAV file (16kHz mono PCM).
  /// Uses VAD to split long audio into segments for Whisper.
  Future<String> transcribe(
    String wavPath, {
    String language = 'auto',
    bool translate = false,
  }) async {
    if (_recognizer == null) {
      throw StateError(
          'WhisperService not initialized. Call initialize() first.');
    }
    if (_isTranscribing) {
      throw StateError('A transcription is already in progress.');
    }

    _isTranscribing = true;
    logger.i(
        'Starting transcription: $wavPath (lang=$language, translate=$translate)');

    try {
      // Re-initialize if language/task changed
      final task = translate ? 'translate' : 'transcribe';
      final lang = language == 'auto' ? '' : language;
      if (lang != _currentLanguage || task != _currentTask) {
        await initialize(
          modelSize: _currentModelSize!,
          language: language,
          translate: translate,
        );
      }

      // Read the WAV file
      final waveData = sherpa_onnx.readWave(wavPath);
      final durationSecs = waveData.samples.length / waveData.sampleRate;
      logger.i('Audio duration: ${durationSecs.toStringAsFixed(1)}s');

      // For short audio (<= 30s), transcribe directly
      if (durationSecs <= 30.0) {
        return _transcribeSamples(waveData.samples, waveData.sampleRate);
      }

      // For long audio, use VAD to segment
      return await _transcribeWithVad(waveData.samples, waveData.sampleRate);
    } finally {
      _isTranscribing = false;
    }
  }

  /// Transcribe raw Float32 samples. Applies VAD internally if >30s.
  ///
  /// Used by [TranscriptionWorker] in the background isolate. Does NOT use the
  /// [_isTranscribing] guard — the worker ensures sequential calls.
  ///
  /// [onSegmentProgress] is called after each VAD segment is transcribed,
  /// with (completedSegments, totalSegments) for live progress updates.
  Future<String> transcribeSamples(
    Float32List samples,
    int sampleRate, {
    void Function(int completed, int total)? onSegmentProgress,
  }) async {
    if (_recognizer == null) {
      throw StateError('WhisperService not initialized. Call initialize() first.');
    }
    final durationSecs = samples.length / sampleRate;
    if (durationSecs <= 30.0) {
      onSegmentProgress?.call(1, 1);
      return _transcribeSamples(samples, sampleRate);
    }
    return await _transcribeWithVad(samples, sampleRate,
        onSegmentProgress: onSegmentProgress);
  }

  /// Transcribe a single audio segment directly.
  String _transcribeSamples(Float32List samples, int sampleRate) {
    final stream = _recognizer!.createStream();
    stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
    _recognizer!.decode(stream);
    final result = _recognizer!.getResult(stream);
    stream.free();
    return result.text.trim();
  }

  /// Use VAD to segment long audio, then transcribe each segment.
  Future<String> _transcribeWithVad(
    Float32List samples,
    int sampleRate, {
    void Function(int completed, int total)? onSegmentProgress,
  }) async {
    // Ensure VAD model is downloaded
    await ModelDownloadService.ensureVadModel();
    final vadPath = await ModelDownloadService.vadModelPath();

    final vadConfig = sherpa_onnx.VadModelConfig(
      sileroVad: sherpa_onnx.SileroVadModelConfig(
        model: vadPath,
        threshold: 0.5,
        minSilenceDuration: 0.5,
        minSpeechDuration: 0.25,
        windowSize: 512,
        maxSpeechDuration: 30.0,
      ),
      sampleRate: sampleRate,
      numThreads: 1,
      debug: false,
    );

    final vad = sherpa_onnx.VoiceActivityDetector(
      config: vadConfig,
      bufferSizeInSeconds: 60.0,
    );

    // Feed audio to VAD in chunks of windowSize
    const chunkSize = 512;
    final segments = <Float32List>[];

    for (int i = 0; i + chunkSize <= samples.length; i += chunkSize) {
      final chunk = samples.sublist(i, i + chunkSize);
      vad.acceptWaveform(chunk);

      while (!vad.isEmpty()) {
        final segment = vad.front();
        if (segment.samples.isNotEmpty) {
          segments.add(Float32List.fromList(segment.samples));
        }
        vad.pop();
      }
    }

    // Flush remaining audio
    vad.flush();
    while (!vad.isEmpty()) {
      final segment = vad.front();
      if (segment.samples.isNotEmpty) {
        segments.add(Float32List.fromList(segment.samples));
      }
      vad.pop();
    }

    vad.free();

    logger.i('VAD found ${segments.length} speech segments');

    // Transcribe each segment
    final results = <String>[];
    for (int i = 0; i < segments.length; i++) {
      final segDuration = segments[i].length / sampleRate;
      logger.i(
          'Transcribing segment ${i + 1}/${segments.length} (${segDuration.toStringAsFixed(1)}s)');
      final text = _transcribeSamples(segments[i], sampleRate);
      if (text.isNotEmpty) {
        results.add(text);
      }
      onSegmentProgress?.call(i + 1, segments.length);
    }

    final fullText = results.join(' ').trim();
    logger.i('Transcription complete: ${fullText.length} chars from ${segments.length} segments');
    return fullText;
  }

  void dispose() {
    _recognizer?.free();
    _recognizer = null;
    _currentModelSize = null;
    _currentLanguage = null;
    _currentTask = null;
    _isTranscribing = false;
  }
}
