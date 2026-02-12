import 'dart:async';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

import 'package:burj/core/utils/wav_chunked_reader.dart';
import 'package:burj/domain/services/whisper_service.dart';

// ---------------------------------------------------------------------------
// Worker events — simple classes that cross the isolate boundary via SendPort.
// Only primitive types and typed data (String, int, double, bool, List, Map).
// ---------------------------------------------------------------------------

sealed class WorkerEvent {
  const WorkerEvent();
}

class WorkerStarted extends WorkerEvent {
  final int totalChunks;
  final double totalDurationSeconds;

  const WorkerStarted({
    required this.totalChunks,
    required this.totalDurationSeconds,
  });
}

class WorkerChunkStarted extends WorkerEvent {
  final int chunkIndex;
  final double startSeconds;
  final double endSeconds;

  const WorkerChunkStarted({
    required this.chunkIndex,
    required this.startSeconds,
    required this.endSeconds,
  });
}

class WorkerSegmentProgress extends WorkerEvent {
  final int chunkIndex;
  final int completedSegments;
  final int totalSegments;

  const WorkerSegmentProgress({
    required this.chunkIndex,
    required this.completedSegments,
    required this.totalSegments,
  });
}

class WorkerChunkCompleted extends WorkerEvent {
  final int chunkIndex;
  final String text;

  const WorkerChunkCompleted({
    required this.chunkIndex,
    required this.text,
  });
}

class WorkerCompleted extends WorkerEvent {
  const WorkerCompleted();
}

class WorkerError extends WorkerEvent {
  final String message;

  const WorkerError({required this.message});
}

// ---------------------------------------------------------------------------
// Messages sent FROM main TO the worker isolate.
// ---------------------------------------------------------------------------

class _TranscribeRequest {
  final String wavPath;
  final String modelSize;
  final String language;
  final bool translate;
  final int chunkDurationMs;

  const _TranscribeRequest({
    required this.wavPath,
    required this.modelSize,
    required this.language,
    required this.translate,
    required this.chunkDurationMs,
  });
}

/// A signal to cancel the current transcription job.
class _CancelSignal {
  const _CancelSignal();
}

// ---------------------------------------------------------------------------
// TranscriptionWorker — manages a background Dart isolate for Whisper work.
// ---------------------------------------------------------------------------

/// Runs Whisper transcription in a background Dart isolate so the main UI
/// thread never freezes from synchronous FFI calls.
class TranscriptionWorker {
  final Isolate _isolate;
  final SendPort _workerSendPort;
  final ReceivePort _mainReceivePort;
  final StreamController<WorkerEvent> _eventController;
  bool _disposed = false;

  TranscriptionWorker._({
    required Isolate isolate,
    required SendPort workerSendPort,
    required ReceivePort mainReceivePort,
    required StreamController<WorkerEvent> eventController,
  })  : _isolate = isolate,
        _workerSendPort = workerSendPort,
        _mainReceivePort = mainReceivePort,
        _eventController = eventController;

  /// Spawn the background isolate. Call once, reuse for multiple jobs.
  static Future<TranscriptionWorker> spawn() async {
    final mainReceivePort = ReceivePort();
    final eventController = StreamController<WorkerEvent>();
    final rootToken = RootIsolateToken.instance!;

    final isolate = await Isolate.spawn(
      _workerEntryPoint,
      (mainReceivePort.sendPort, rootToken),
    );

    // First message from worker is its SendPort
    final completer = Completer<SendPort>();

    mainReceivePort.listen((message) {
      if (message is SendPort) {
        completer.complete(message);
      } else if (message is WorkerEvent) {
        eventController.add(message);
      }
    });

    // Listen for isolate exit to handle crashes
    final exitPort = ReceivePort();
    isolate.addOnExitListener(exitPort.sendPort);
    exitPort.listen((_) {
      if (!eventController.isClosed) {
        eventController.add(
          const WorkerError(message: 'Worker isolate exited unexpectedly'),
        );
      }
      exitPort.close();
    });

    final workerSendPort = await completer.future;

    return TranscriptionWorker._(
      isolate: isolate,
      workerSendPort: workerSendPort,
      mainReceivePort: mainReceivePort,
      eventController: eventController,
    );
  }

  /// Send a transcription job to the background worker.
  /// Returns a broadcast stream of [WorkerEvent]s for this (and future) jobs.
  Stream<WorkerEvent> transcribe({
    required String wavPath,
    required String modelSize,
    required String language,
    required bool translate,
    Duration chunkDuration = const Duration(minutes: 5),
  }) {
    _workerSendPort.send(_TranscribeRequest(
      wavPath: wavPath,
      modelSize: modelSize,
      language: language,
      translate: translate,
      chunkDurationMs: chunkDuration.inMilliseconds,
    ));
    return _eventController.stream;
  }

  /// Cancel in-progress transcription work.
  void cancel() {
    if (!_disposed) {
      _workerSendPort.send(const _CancelSignal());
    }
  }

  /// Kill the background isolate and release resources.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _isolate.kill(priority: Isolate.immediate);
    _mainReceivePort.close();
    _eventController.close();
  }
}

// ---------------------------------------------------------------------------
// Isolate entry point (top-level function — required by Dart isolates).
// ---------------------------------------------------------------------------

void _workerEntryPoint((SendPort, RootIsolateToken) args) {
  final (mainSendPort, rootToken) = args;

  // Enable platform channel access in this background isolate.
  // Required because WhisperService → ModelDownloadService → path_provider
  // uses platform channels to resolve file paths.
  BackgroundIsolateBinaryMessenger.ensureInitialized(rootToken);

  final workerReceivePort = ReceivePort();
  mainSendPort.send(workerReceivePort.sendPort);

  // Load the sherpa_onnx dynamic library in this isolate.
  // DynamicLibrary.open() is process-wide, so this works in any isolate.
  sherpa_onnx.initBindings();

  // Own WhisperService instance for this isolate (FFI objects can't be shared).
  final whisperService = WhisperService();
  bool cancelled = false;

  workerReceivePort.listen((message) async {
    if (message is _CancelSignal) {
      cancelled = true;
      return;
    }

    if (message is _TranscribeRequest) {
      cancelled = false;

      try {
        // Initialize Whisper recognizer in this isolate
        await whisperService.initialize(
          modelSize: message.modelSize,
          language: message.language,
          translate: message.translate,
        );

        final chunkDuration =
            Duration(milliseconds: message.chunkDurationMs);

        // Open the WAV file for chunked reading
        final reader = await WavChunkedReader.open(message.wavPath);
        final totalChunks = reader.chunkCount(chunkDuration);
        final chunkSeconds = chunkDuration.inMilliseconds / 1000.0;

        mainSendPort.send(WorkerStarted(
          totalChunks: totalChunks,
          totalDurationSeconds: reader.durationSeconds,
        ));

        for (int i = 0; i < totalChunks; i++) {
          if (cancelled) break;

          final startSecs = i * chunkSeconds;
          final endSecs =
              (startSecs + chunkSeconds).clamp(0.0, reader.durationSeconds);

          mainSendPort.send(WorkerChunkStarted(
            chunkIndex: i,
            startSeconds: startSecs,
            endSeconds: endSecs,
          ));

          final samples = await reader.readChunk(i, chunkDuration);

          if (cancelled) break;

          // Transcribe (may use VAD internally for >30s chunks)
          final text = await whisperService.transcribeSamples(
            samples,
            reader.sampleRate,
            onSegmentProgress: (completed, total) {
              mainSendPort.send(WorkerSegmentProgress(
                chunkIndex: i,
                completedSegments: completed,
                totalSegments: total,
              ));
            },
          );

          mainSendPort.send(WorkerChunkCompleted(
            chunkIndex: i,
            text: text,
          ));
        }

        await reader.close();
        mainSendPort.send(const WorkerCompleted());
      } catch (e) {
        mainSendPort.send(WorkerError(message: e.toString()));
      }
    }
  });
}
