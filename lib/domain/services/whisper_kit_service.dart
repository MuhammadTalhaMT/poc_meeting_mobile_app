import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_kit/whisper_kit.dart';
import 'package:whisper_kit/download_model.dart';
import 'package:burj/core/utils/logger.dart';

/// On-device audio transcription using whisper.cpp via whisper_kit.
/// Faster than sherpa_onnx on ARM due to hand-tuned NEON SIMD kernels.
///
/// Unlike sherpa_onnx, whisper_kit runs transcription in its own isolate
/// internally, so callers don't need to manage a separate background isolate.
class WhisperKitService {
  Whisper? _whisper;
  String? _currentModelSize;
  String? _currentLanguage;
  bool _currentTranslate = false;

  bool get isInitialized => _whisper != null;
  String? get currentModelSize => _currentModelSize;

  /// Map our model size strings to WhisperModel enum.
  static WhisperModel _parseModel(String size) {
    switch (size) {
      case 'tiny':
        return WhisperModel.tiny;
      case 'base':
        return WhisperModel.base;
      case 'small':
        return WhisperModel.small;
      case 'medium':
        return WhisperModel.medium;
      default:
        return WhisperModel.small;
    }
  }

  /// Get the model directory for a given size.
  static Future<String> modelDirectory(String size) async {
    final appDir = await getApplicationDocumentsDirectory();
    return '${appDir.path}/whisper-kit-$size';
  }

  /// Check if the model is downloaded.
  static Future<bool> isModelDownloaded(String size) async {
    final dir = await modelDirectory(size);
    final model = _parseModel(size);
    return File(model.getPath(dir)).exists();
  }

  /// Download a model with progress reporting.
  static Future<void> download(
    String size, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await modelDirectory(size);
    await Directory(dir).create(recursive: true);

    final model = _parseModel(size);
    logger.i('WhisperKit: downloading ${model.modelName} to $dir');

    await downloadModel(
      model: model,
      destinationPath: dir,
      onDownloadProgress: (received, total) {
        if (total > 0) onProgress?.call(received / total);
      },
    );

    logger.i('WhisperKit: ${model.modelName} downloaded');
  }

  /// Initialize with a model size.
  Future<void> initialize({
    required String modelSize,
    String language = '',
    bool translate = false,
  }) async {
    final lang = language == 'auto' ? 'auto' : (language.isEmpty ? 'auto' : language);

    if (_currentModelSize == modelSize &&
        _currentLanguage == lang &&
        _currentTranslate == translate &&
        _whisper != null) {
      logger.i('WhisperKit already initialized with model: $modelSize');
      return;
    }

    final dir = await modelDirectory(modelSize);
    final model = _parseModel(modelSize);

    if (!await isModelDownloaded(modelSize)) {
      throw StateError(
          'Whisper $modelSize model not downloaded. Download it first.');
    }

    logger.i('WhisperKit: initializing model=$modelSize, lang=$lang');

    _whisper = Whisper(model: model, modelDir: dir);
    _currentModelSize = modelSize;
    _currentLanguage = lang;
    _currentTranslate = translate;

    logger.i('WhisperKit initialized');
  }

  /// Transcribe a WAV file. whisper.cpp handles segmentation internally.
  Future<String> transcribe(String wavPath) async {
    if (_whisper == null) {
      throw StateError('WhisperKit not initialized. Call initialize() first.');
    }

    logger.i('WhisperKit: transcribing $wavPath');

    final request = TranscribeRequest(
      audio: wavPath,
      language: _currentLanguage ?? 'auto',
      isTranslate: _currentTranslate,
      threads: 4,
      nProcessors: 1,
      splitOnWord: true,
    );

    final result = await _whisper!.transcribe(transcribeRequest: request);
    final text = result.text.trim();

    logger.i('WhisperKit: done (${text.length} chars)');
    return text;
  }

  /// Transcribe raw Float32 samples by writing a temp WAV file.
  /// Maintains compatibility with the TranscriptionWorker chunked interface.
  Future<String> transcribeSamples(
    Float32List samples,
    int sampleRate, {
    void Function(int completed, int total)? onSegmentProgress,
  }) async {
    if (_whisper == null) {
      throw StateError('WhisperKit not initialized. Call initialize() first.');
    }

    final tempDir = await getApplicationCacheDirectory();
    final tempPath =
        '${tempDir.path}/wk_chunk_${DateTime.now().millisecondsSinceEpoch}.wav';
    await _writeWav(tempPath, samples, sampleRate);

    try {
      onSegmentProgress?.call(0, 1);
      final text = await transcribe(tempPath);
      onSegmentProgress?.call(1, 1);
      return text;
    } finally {
      try {
        await File(tempPath).delete();
      } catch (_) {}
    }
  }

  /// Write Float32 samples as a 16kHz 16-bit mono PCM WAV file.
  static Future<void> _writeWav(
      String path, Float32List samples, int sampleRate) async {
    final numSamples = samples.length;
    final dataSize = numSamples * 2;
    final fileSize = 44 + dataSize;

    final buffer = ByteData(fileSize);
    // RIFF header
    for (var i = 0; i < 4; i++) {
      buffer.setUint8(i, 'RIFF'.codeUnitAt(i));
    }
    buffer.setUint32(4, fileSize - 8, Endian.little);
    for (var i = 0; i < 4; i++) {
      buffer.setUint8(8 + i, 'WAVE'.codeUnitAt(i));
    }
    // fmt chunk
    for (var i = 0; i < 4; i++) {
      buffer.setUint8(12 + i, 'fmt '.codeUnitAt(i));
    }
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little); // PCM
    buffer.setUint16(22, 1, Endian.little); // mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    // data chunk
    for (var i = 0; i < 4; i++) {
      buffer.setUint8(36 + i, 'data'.codeUnitAt(i));
    }
    buffer.setUint32(40, dataSize, Endian.little);
    // samples
    for (var i = 0; i < numSamples; i++) {
      final v = (samples[i].clamp(-1.0, 1.0) * 32767).round().clamp(-32768, 32767);
      buffer.setInt16(44 + i * 2, v, Endian.little);
    }
    await File(path).writeAsBytes(buffer.buffer.asUint8List());
  }

  void dispose() {
    _whisper = null;
    _currentModelSize = null;
    _currentLanguage = null;
    _currentTranslate = false;
  }
}
