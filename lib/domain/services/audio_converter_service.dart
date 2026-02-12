import 'dart:io';
import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'package:burj/core/utils/logger.dart';

/// Converts audio files (MP3, M4A, etc.) to 16kHz mono WAV for whisper.cpp.
class AudioConverterService {
  /// Convert any audio file to 16kHz mono 16-bit PCM WAV.
  /// Returns the path to the converted WAV file in the temp directory.
  Future<String> convertToWav(String inputPath) async {
    final tempDir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final outputPath = '${tempDir.path}/whisper_input_$timestamp.wav';

    logger.i('Converting audio: $inputPath -> $outputPath');

    final command =
        '-y -i "$inputPath" -ar 16000 -ac 1 -c:a pcm_s16le "$outputPath"';

    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();

    if (!ReturnCode.isSuccess(returnCode)) {
      final output = await session.getOutput();
      logger.e('FFmpeg conversion failed: $output');
      throw Exception('Audio conversion failed. Ensure the file is a valid audio file.');
    }

    final file = File(outputPath);
    if (!await file.exists()) {
      throw Exception('Converted WAV file not found.');
    }

    logger.i('Audio conversion complete: ${await file.length()} bytes');
    return outputPath;
  }

  /// Remove temporary WAV files from previous conversions.
  Future<void> cleanupTempFiles() async {
    try {
      final tempDir = await getTemporaryDirectory();
      final dir = Directory(tempDir.path);
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.contains('whisper_input_') && entity.path.endsWith('.wav')) {
          await entity.delete();
        }
      }
      logger.i('Cleaned up temporary WAV files');
    } catch (e) {
      logger.w('Failed to clean up temp files: $e');
    }
  }
}
