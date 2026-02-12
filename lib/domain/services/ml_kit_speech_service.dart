import 'package:flutter/services.dart';
import 'package:burj/core/utils/logger.dart';

/// Events emitted by ML Kit speech recognition stream.
sealed class MlKitTranscriptionEvent {
  const MlKitTranscriptionEvent();
}

class MlKitPartialText extends MlKitTranscriptionEvent {
  final String text;
  const MlKitPartialText(this.text);
}

class MlKitFinalText extends MlKitTranscriptionEvent {
  final String text;
  const MlKitFinalText(this.text);
}

class MlKitCompleted extends MlKitTranscriptionEvent {
  const MlKitCompleted();
}

/// Dart wrapper around the ML Kit GenAI Speech Recognition platform channels.
class MlKitSpeechService {
  static const _channel = MethodChannel('com.example.burj/ml_kit_speech');
  static const _eventChannel =
      EventChannel('com.example.burj/ml_kit_speech_stream');

  /// Maps ISO language codes to ML Kit locale strings.
  static const Map<String, String> _localeMap = {
    'auto': 'en-US',
    'en': 'en-US',
    'ar': 'ar-SA',
    'zh': 'zh-CN',
    'fr': 'fr-FR',
    'de': 'de-DE',
    'es': 'es-ES',
    'ja': 'ja-JP',
    'ko': 'ko-KR',
    'pt': 'pt-BR',
    'ru': 'ru-RU',
    'tr': 'tr-TR',
    'ur': 'en-US', // Urdu not supported, fallback
  };

  /// Resolves an ISO language code to an ML Kit locale string.
  static String _resolveLocale(String language) {
    return _localeMap[language] ?? 'en-US';
  }

  /// Checks whether ML Kit speech recognition is available on this device.
  ///
  /// Returns `true` if the feature status is "available" or "downloadable".
  Future<bool> isAvailable({
    String locale = 'en',
    String mode = 'advanced',
  }) async {
    try {
      final status = await _channel.invokeMethod<String>('checkAvailability', {
        'locale': _resolveLocale(locale),
        'mode': mode,
      });
      logger.i('ML Kit speech availability: $status');
      return status == 'available' || status == 'downloadable';
    } on PlatformException catch (e) {
      logger.w('ML Kit availability check failed: ${e.message}');
      return false;
    }
  }

  /// Streams transcription events from ML Kit GenAI Speech Recognition.
  ///
  /// [wavPath] must be an absolute path to a WAV audio file.
  /// [locale] is an ISO language code (e.g. 'en', 'ar').
  /// [mode] is 'basic' or 'advanced'.
  ///
  /// Yields [MlKitPartialText] for interim results, [MlKitFinalText] for
  /// finalized segments, and [MlKitCompleted] when recognition finishes.
  Stream<MlKitTranscriptionEvent> transcribeStream(
    String wavPath, {
    String locale = 'en',
    String mode = 'advanced',
  }) {
    return _eventChannel
        .receiveBroadcastStream({
          'filePath': wavPath,
          'locale': _resolveLocale(locale),
          'mode': mode,
        })
        .map((event) {
          final map = Map<String, dynamic>.from(event as Map);
          return switch (map['type']) {
            'partial' => MlKitPartialText(map['text'] as String),
            'final' => MlKitFinalText(map['text'] as String),
            'completed' => const MlKitCompleted(),
            _ => throw StateError('Unknown ML Kit event type: ${map['type']}'),
          };
        });
  }
}
