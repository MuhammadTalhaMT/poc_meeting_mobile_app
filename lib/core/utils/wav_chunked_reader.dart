import 'dart:io';
import 'dart:typed_data';

import 'package:burj/core/utils/logger.dart';

/// Seek-based WAV reader that reads arbitrary time ranges from a 16kHz mono
/// 16-bit PCM WAV file without loading the entire file into memory.
///
/// Properly parses RIFF chunk structure — handles extra chunks (LIST, fact,
/// etc.) that FFmpeg may insert between "fmt " and "data".
class WavChunkedReader {
  static const int _bytesPerSample = 2; // 16-bit PCM

  final RandomAccessFile _file;
  final int sampleRate;
  final int _dataOffset; // byte offset where PCM data begins
  final int _dataSize; // total PCM data bytes

  WavChunkedReader._(this._file, this.sampleRate, this._dataOffset, this._dataSize);

  /// Open and validate a WAV file. Scans chunk headers to find "data".
  static Future<WavChunkedReader> open(String wavPath) async {
    final file = await File(wavPath).open(mode: FileMode.read);

    try {
      // --- Read RIFF header (12 bytes) ---
      await file.setPosition(0);
      final riffHeader = await file.read(12);
      if (riffHeader.length < 12) {
        throw FormatException('WAV file too short: ${riffHeader.length} bytes');
      }

      final riff = String.fromCharCodes(riffHeader.sublist(0, 4));
      if (riff != 'RIFF') {
        throw FormatException('Not a RIFF file (got "$riff")');
      }

      final wave = String.fromCharCodes(riffHeader.sublist(8, 12));
      if (wave != 'WAVE') {
        throw FormatException('Not a WAVE file (got "$wave")');
      }

      // --- Iterate through chunks to find "fmt " and "data" ---
      int sampleRate = 0;
      int dataOffset = 0;
      int dataSize = 0;
      bool foundFmt = false;
      bool foundData = false;

      int pos = 12; // current position after RIFF header
      final fileLength = await file.length();

      while (pos + 8 <= fileLength) {
        await file.setPosition(pos);
        final chunkHeader = await file.read(8);
        if (chunkHeader.length < 8) break;

        final chunkId = String.fromCharCodes(chunkHeader.sublist(0, 4));
        final chunkSize =
            ByteData.sublistView(chunkHeader).getUint32(4, Endian.little);

        if (chunkId == 'fmt ') {
          // Read the fmt chunk body
          final fmtData = await file.read(chunkSize);
          if (fmtData.length < 16) {
            throw FormatException('fmt chunk too short: ${fmtData.length}');
          }
          final fmt = ByteData.sublistView(fmtData);

          final audioFormat = fmt.getUint16(0, Endian.little);
          if (audioFormat != 1) {
            throw FormatException(
                'Unsupported audio format: $audioFormat (expected 1=PCM)');
          }

          final channels = fmt.getUint16(2, Endian.little);
          if (channels != 1) {
            throw FormatException(
                'Expected mono audio, got $channels channels');
          }

          sampleRate = fmt.getUint32(4, Endian.little);

          final bitsPerSample = fmt.getUint16(14, Endian.little);
          if (bitsPerSample != 16) {
            throw FormatException(
                'Expected 16-bit audio, got $bitsPerSample bits');
          }

          foundFmt = true;
        } else if (chunkId == 'data') {
          dataOffset = pos + 8; // PCM data starts right after chunk header
          dataSize = chunkSize;
          foundData = true;
          break; // found what we need
        }

        // Advance to next chunk (chunks are 2-byte aligned)
        pos += 8 + chunkSize;
        if (chunkSize % 2 != 0) pos += 1; // padding byte
      }

      if (!foundFmt) {
        throw FormatException('WAV file missing "fmt " chunk');
      }
      if (!foundData) {
        throw FormatException('WAV file missing "data" chunk');
      }

      final duration = dataSize / (sampleRate * _bytesPerSample);
      logger.i(
          'WavChunkedReader opened: ${sampleRate}Hz, mono, 16-bit, '
          '${duration.toStringAsFixed(1)}s (data at offset $dataOffset)');

      return WavChunkedReader._(file, sampleRate, dataOffset, dataSize);
    } catch (e) {
      await file.close();
      rethrow;
    }
  }

  /// Total audio duration in seconds.
  double get durationSeconds => _dataSize / (sampleRate * _bytesPerSample);

  /// Total number of samples.
  int get totalSamples => _dataSize ~/ _bytesPerSample;

  /// Number of chunks for the given chunk duration.
  int chunkCount(Duration chunkDuration) {
    final chunkSeconds = chunkDuration.inMilliseconds / 1000.0;
    if (durationSeconds <= 0) return 0;
    return (durationSeconds / chunkSeconds).ceil();
  }

  /// Read a specific chunk by index. Returns Float32List of samples.
  ///
  /// Each chunk is [chunkDuration] long, except the last which may be shorter.
  /// Seeks directly to the byte offset — no intermediate buffering.
  Future<Float32List> readChunk(int index, Duration chunkDuration) async {
    final chunkSeconds = chunkDuration.inMilliseconds / 1000.0;
    final startSeconds = index * chunkSeconds;
    final endSeconds = (startSeconds + chunkSeconds).clamp(0.0, durationSeconds);

    final startSample = (startSeconds * sampleRate).toInt();
    final endSample = (endSeconds * sampleRate).toInt().clamp(0, totalSamples);
    final sampleCount = endSample - startSample;

    if (sampleCount <= 0) return Float32List(0);

    // Seek to byte offset within data section
    final byteOffset = _dataOffset + (startSample * _bytesPerSample);
    final bytesToRead = sampleCount * _bytesPerSample;

    await _file.setPosition(byteOffset);
    final rawBytes = await _file.read(bytesToRead);

    // Convert Int16 PCM to Float32 (divide by 32768.0)
    final byteData = ByteData.sublistView(rawBytes);
    final samples = Float32List(rawBytes.length ~/ _bytesPerSample);
    for (int i = 0; i < samples.length; i++) {
      final int16Value = byteData.getInt16(i * _bytesPerSample, Endian.little);
      samples[i] = int16Value / 32768.0;
    }

    return samples;
  }

  /// Close the underlying file handle.
  Future<void> close() async {
    await _file.close();
  }
}
