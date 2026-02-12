import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:burj/core/utils/logger.dart';

/// Downloads and manages sherpa-onnx Whisper ONNX model files.
/// Each model size requires 3 files: encoder, decoder, and tokens.
/// Also manages the Silero VAD model for segmenting long audio.
class ModelDownloadService {
  static const String _baseUrl =
      'https://huggingface.co/csukuangfj/sherpa-onnx-whisper';

  static const String _vadModelUrl =
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/silero_vad.onnx';

  /// Model file sizes (approximate, int8 quantized).
  static const Map<String, String> modelSizeDescriptions = {
    'tiny': '~117 MB - Fastest, lower accuracy',
    'base': '~180 MB - Good balance of speed/accuracy',
    'small': '~366 MB - Recommended for Arabic',
    'medium': '~811 MB - Best accuracy, slower',
    'turbo': '~1 GB - Large-v3-Turbo, best accuracy, heavy',
  };

  /// Get path to the Silero VAD model.
  static Future<String> vadModelPath() async {
    final appDir = await getApplicationDocumentsDirectory();
    return '${appDir.path}/sherpa-vad/silero_vad.onnx';
  }

  /// Check if the VAD model is downloaded.
  static Future<bool> isVadModelDownloaded() async {
    return File(await vadModelPath()).exists();
  }

  /// Get the directory where model files are stored.
  static Future<String> modelDirectory(String size) async {
    final appDir = await getApplicationDocumentsDirectory();
    return '${appDir.path}/sherpa-whisper-$size';
  }

  /// Get paths to the 3 model files for a given size.
  static Future<Map<String, String>> modelPaths(String size) async {
    final dir = await modelDirectory(size);
    return {
      'encoder': '$dir/$size-encoder.int8.onnx',
      'decoder': '$dir/$size-decoder.int8.onnx',
      'tokens': '$dir/$size-tokens.txt',
    };
  }

  /// Check if all 3 model files exist for a given size.
  static Future<bool> isModelDownloaded(String size) async {
    final paths = await modelPaths(size);
    for (final path in paths.values) {
      if (!await File(path).exists()) return false;
    }
    return true;
  }

  /// Download the Silero VAD model if not already present.
  static Future<void> ensureVadModel() async {
    if (await isVadModelDownloaded()) return;

    final vadPath = await vadModelPath();
    final vadDir = File(vadPath).parent;
    await vadDir.create(recursive: true);

    logger.i('Downloading Silero VAD model...');
    final request = http.Request('GET', Uri.parse(_vadModelUrl));
    final response = await http.Client().send(request);
    if (response.statusCode != 200) {
      throw Exception('Failed to download VAD model: HTTP ${response.statusCode}');
    }
    final sink = File(vadPath).openWrite();
    await for (final chunk in response.stream) {
      sink.add(chunk);
    }
    await sink.close();
    logger.i('Silero VAD model downloaded');
  }

  /// Download all 3 model files for the given size (plus VAD model).
  /// [onProgress] reports 0.0 to 1.0 across all files combined.
  Future<void> downloadModel(
    String size, {
    void Function(double progress)? onProgress,
  }) async {
    // Ensure VAD model is downloaded first
    await ensureVadModel();

    final dir = await modelDirectory(size);
    await Directory(dir).create(recursive: true);

    final files = [
      _ModelFile(
        url: '$_baseUrl-$size/resolve/main/$size-encoder.int8.onnx',
        localPath: '$dir/$size-encoder.int8.onnx',
      ),
      _ModelFile(
        url: '$_baseUrl-$size/resolve/main/$size-decoder.int8.onnx',
        localPath: '$dir/$size-decoder.int8.onnx',
      ),
      _ModelFile(
        url: '$_baseUrl-$size/resolve/main/$size-tokens.txt',
        localPath: '$dir/$size-tokens.txt',
      ),
    ];

    // First pass: get total size for progress reporting
    int totalBytes = 0;
    final fileSizes = <int>[];
    for (final file in files) {
      final headReq = http.Request('HEAD', Uri.parse(file.url));
      final headResp = await http.Client().send(headReq);
      final contentLength = headResp.contentLength ?? 0;
      fileSizes.add(contentLength);
      totalBytes += contentLength;
      headResp.stream.drain();
    }

    logger.i('Downloading $size model: ${(totalBytes / 1024 / 1024).toStringAsFixed(1)} MB total');

    int downloadedBytes = 0;

    for (int i = 0; i < files.length; i++) {
      final file = files[i];
      logger.i('Downloading ${file.url}');

      final request = http.Request('GET', Uri.parse(file.url));
      final response = await http.Client().send(request);

      if (response.statusCode != 200) {
        throw Exception(
            'Failed to download ${file.url}: HTTP ${response.statusCode}');
      }

      final sink = File(file.localPath).openWrite();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        downloadedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress?.call(downloadedBytes / totalBytes);
        }
      }
      await sink.close();

      logger.i('Downloaded: ${file.localPath}');
    }

    logger.i('All model files for $size downloaded successfully');
  }

  /// Delete all model files for the given size.
  static Future<void> deleteModel(String size) async {
    final dir = await modelDirectory(size);
    final directory = Directory(dir);
    if (await directory.exists()) {
      await directory.delete(recursive: true);
      logger.i('Deleted model files for $size');
    }
  }
}

class _ModelFile {
  final String url;
  final String localPath;

  const _ModelFile({required this.url, required this.localPath});
}
