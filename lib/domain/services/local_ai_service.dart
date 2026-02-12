import 'dart:async';
import 'dart:convert';
import 'package:flutter_local_ai/flutter_local_ai.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';

/// On-device AI wrapper using flutter_local_ai.
/// Uses OS-provided models (Gemini Nano on Android, Apple Foundation Models on iOS).
///
/// Gemini Nano on Android caps maxOutputTokens at 256, so analysis is split
/// into multiple calls that each fit within the limit, then merged.
class LocalAiService {
  static const int maxOutputTokensLimit = 256;

  /// Safe character limit for transcript text sent to Gemini Nano.
  /// Gemini Nano supports ~4096 input tokens; with prompt overhead (~300 chars)
  /// and ~3-4 chars/token for mixed-language text, 10 000 chars is safe.
  static const int _maxTranscriptChars = 10000;

  final FlutterLocalAi _ai = FlutterLocalAi();
  bool _initialized = false;

  bool get isInitialized => _initialized;

  /// Check if the device supports on-device AI.
  Future<bool> isAvailable() async {
    try {
      return await _ai.isAvailable();
    } catch (e) {
      logger.e('LocalAiService: isAvailable check failed: $e');
      return false;
    }
  }

  /// Initialize the on-device AI with system instructions.
  Future<void> initialize({String? systemInstructions}) async {
    if (_initialized) {
      logger.i('LocalAiService: already initialized');
      return;
    }

    logger.i('LocalAiService: initializing...');
    final success = await _ai.initialize(instructions: systemInstructions);
    if (!success) {
      throw StateError(
          'Failed to initialize on-device AI. Ensure your device supports it.');
    }
    _initialized = true;
    logger.i('LocalAiService: initialized successfully');
  }

  /// Analyze transcription text using the on-device AI.
  /// Splits into 3 calls to fit within the 256-token output limit,
  /// then yields the merged JSON as a single token.
  Stream<String> analyze(
    String transcriptionText, {
    required ScoringRubric rubric,
    double temperature = 0.3,
    int maxTokens = 1536,
  }) async* {
    if (!_initialized) {
      throw StateError(
          'LocalAiService not initialized. Call initialize() first.');
    }

    logger.i(
        'LocalAiService: starting analysis (${transcriptionText.length} chars, temp=$temperature, rubric=${rubric.id})');

    final config = GenerationConfig(
      maxTokens: maxOutputTokensLimit,
      temperature: temperature,
    );

    final totalSw = Stopwatch()..start();

    // --- Call 1: sentiment, topics, summary ---
    final part1Prompt = _buildPart1Prompt(transcriptionText);
    logger.i('LocalAiService: call 1/3 — sentiment, topics, summary');
    var sw = Stopwatch()..start();
    final part1Raw = await _generate(part1Prompt, config);
    sw.stop();
    logger.i('LocalAiService: call 1/3 done in ${sw.elapsedMilliseconds}ms');
    final part1 = extractJson(part1Raw);

    // Yield progressive result after call 1 (sentiment, topics, summary)
    yield jsonEncode(<String, dynamic>{
      'sentiment': part1?['sentiment'] ?? 'neutral',
      'topics': part1?['topics'] ?? [],
      'summary': part1?['summary'] ?? '',
      'action_items': <String>[],
      'suggestions': <String>[],
      'scores': <dynamic>[],
    });

    // Cooldown before next call to avoid Gemini Nano BUSY errors.
    await Future<void>.delayed(
        const Duration(milliseconds: _interCallCooldownMs));

    // --- Call 2: action items, suggestions ---
    final part2Prompt = _buildPart2Prompt(transcriptionText);
    logger.i('LocalAiService: call 2/3 — action_items, suggestions');
    sw = Stopwatch()..start();
    final part2Raw = await _generate(part2Prompt, config);
    sw.stop();
    logger.i('LocalAiService: call 2/3 done in ${sw.elapsedMilliseconds}ms');
    final part2 = extractJson(part2Raw);

    // Yield progressive result after call 2 (+action_items, suggestions)
    yield jsonEncode(<String, dynamic>{
      'sentiment': part1?['sentiment'] ?? 'neutral',
      'topics': part1?['topics'] ?? [],
      'summary': part1?['summary'] ?? '',
      'action_items': part2?['action_items'] ?? [],
      'suggestions': part2?['suggestions'] ?? [],
      'scores': <dynamic>[],
    });

    // Cooldown before next call to avoid Gemini Nano BUSY errors.
    await Future<void>.delayed(
        const Duration(milliseconds: _interCallCooldownMs));

    // --- Call 3: scores ---
    final part3Prompt =
        _buildPart3Prompt(transcriptionText, rubric);
    logger.i('LocalAiService: call 3/3 — scores (${rubric.criteria.length} criteria)');
    sw = Stopwatch()..start();
    final part3Raw = await _generate(part3Prompt, config);
    sw.stop();
    logger.i('LocalAiService: call 3/3 done in ${sw.elapsedMilliseconds}ms');
    final part3 = extractJson(part3Raw);

    totalSw.stop();

    // Yield final complete result (+scores)
    final result = jsonEncode(<String, dynamic>{
      'sentiment': part1?['sentiment'] ?? 'neutral',
      'topics': part1?['topics'] ?? [],
      'summary': part1?['summary'] ?? '',
      'action_items': part2?['action_items'] ?? [],
      'suggestions': part2?['suggestions'] ?? [],
      'scores': part3?['scores'] ?? [],
    });
    logger.i('LocalAiService: analysis complete in ${totalSw.elapsedMilliseconds}ms total '
        '(merged ${result.length} chars)');
    yield result;
  }

  static const int _maxRetries = 3;
  static const List<int> _retryDelaysMs = [5000, 10000, 15000];

  /// Cooldown between sequential calls within a single analysis to avoid
  /// overwhelming Gemini Nano (which returns ErrorCode 9 BUSY).
  static const int _interCallCooldownMs = 3000;

  /// Generate text and return the raw string.
  /// Retries up to [_maxRetries] times on ErrorCode 9 (BUSY / rate limit).
  /// On "input text length exceeds the limit", retries once with halved prompt.
  Future<String> _generate(String prompt, GenerationConfig config) async {
    logger.i('LocalAiService: sending prompt (${prompt.length} chars input)');

    for (var attempt = 0; attempt <= _maxRetries; attempt++) {
      try {
        final activePrompt = attempt == 0 ? prompt : prompt;
        final response =
            await _ai.generateText(prompt: activePrompt, config: config);
        logger.i(
            'LocalAiService: response (${response.text.length} chars output): '
            '${response.text.substring(0, response.text.length.clamp(0, 300))}');
        return response.text;
      } catch (e) {
        final msg = e.toString();

        // Input too long — halve the prompt and retry once.
        if (msg.contains('exceeds the limit') ||
            msg.contains('countTokens')) {
          if (prompt.length > 500) {
            final halved = prompt.substring(0, prompt.length ~/ 2);
            logger.w('LocalAiService: input too long (${prompt.length} chars), '
                'retrying with ${halved.length} chars');
            try {
              final response =
                  await _ai.generateText(prompt: halved, config: config);
              return response.text;
            } catch (e2) {
              logger.w('LocalAiService: halved prompt also failed: $e2');
              rethrow;
            }
          }
          rethrow;
        }

        final isRetryable = attempt < _maxRetries &&
            msg.contains('ErrorCode 9');
        if (!isRetryable) rethrow;

        final delayMs = _retryDelaysMs[attempt];
        logger.w('LocalAiService: ErrorCode 9 (BUSY) on attempt '
            '${attempt + 1}/$_maxRetries, retrying in ${delayMs}ms...');
        await Future<void>.delayed(Duration(milliseconds: delayMs));
      }
    }

    // Unreachable — rethrow on last attempt guarantees exit above.
    throw StateError('Unreachable');
  }

  /// Try to extract a JSON object from the raw LLM response.
  static Map<String, dynamic>? extractJson(String raw) {
    // Strategy 1: direct decode
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}

    // Strategy 2: extract first {...} block
    final match = RegExp(r'\{[\s\S]*\}').firstMatch(raw);
    if (match != null) {
      final extracted = match.group(0)!;
      try {
        final decoded = jsonDecode(extracted);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}

      // Strategy 3: fix common LLM issues
      try {
        var fixed = extracted;
        fixed = fixed.replaceAllMapped(
          RegExp(r"(?<=[\[{,:\s])'|'(?=[\]},:;\s])"),
          (m) => '"',
        );
        fixed = fixed.replaceAll(RegExp(r',\s*([}\]])'), r'$1');
        final decoded = jsonDecode(fixed);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }

    logger.w('LocalAiService: could not extract JSON from: '
        '${raw.substring(0, raw.length.clamp(0, 200))}');
    return null;
  }

  /// Truncate transcript to fit within Gemini Nano's input token limit.
  /// Keeps the beginning and end of the text (most important for analysis)
  /// with a "[...truncated...]" marker in the middle.
  static String _truncateTranscript(String text) {
    if (text.length <= _maxTranscriptChars) return text;

    // Keep 60% from the start, 40% from the end (start has more context).
    final headLen = (_maxTranscriptChars * 0.6).round();
    final tailLen = _maxTranscriptChars - headLen - 30; // 30 for marker
    final head = text.substring(0, headLen);
    final tail = text.substring(text.length - tailLen);
    logger.i('LocalAiService: truncated transcript from ${text.length} to '
        '~$_maxTranscriptChars chars');
    return '$head\n[...truncated...]\n$tail';
  }

  // ---------------------------------------------------------------------------
  // Prompts — each requests a small JSON that fits in 256 tokens
  // ---------------------------------------------------------------------------

  static String _buildPart1Prompt(String transcript) {
    final t = _truncateTranscript(transcript);
    return 'Analyze this transcript. Return ONLY a JSON object with exactly these 3 keys:\n'
        '{"sentiment":"positive|neutral|negative","topics":["topic1","topic2"],"summary":"1-2 sentences"}\n'
        'Be concise. No other text.\n\n'
        'Transcript:\n$t';
  }

  static String _buildPart2Prompt(String transcript) {
    final t = _truncateTranscript(transcript);
    return 'Analyze this transcript. Return ONLY a JSON object with exactly these 2 keys:\n'
        '{"action_items":["item1","item2"],"suggestions":["suggestion1","suggestion2"]}\n'
        'List 2-3 items max per key. Be concise. No other text.\n\n'
        'Transcript:\n$t';
  }

  static String _buildPart3Prompt(
      String transcript, ScoringRubric rubric) {
    final t = _truncateTranscript(transcript);
    final criteriaLines =
        rubric.criteria.map((c) => '- ${c.name}').join('\n');

    return 'Score this transcript on each criterion from 1 (worst) to 10 (best). '
        'Return ONLY a JSON object:\n'
        '{"scores":[{"name":"CriterionName","score":N,"reason":"2-3 words"}]}\n\n'
        'Criteria:\n$criteriaLines\n\n'
        'Keep reasons to 2-3 words. No other text.\n\n'
        'Transcript:\n$t';
  }

  /// Lightweight single-call pulse analysis. Returns a map with sentiment,
  /// topic, and quality, or null on failure. Fits within 256 output tokens.
  ///
  /// Unlike [_generate], this does NOT retry on BUSY — it's fire-and-forget
  /// with a 15-second timeout so it never blocks transcription.
  Future<Map<String, dynamic>?> pulse(
    String text, {
    double temperature = 0.2,
  }) async {
    if (!_initialized) {
      logger.w('LocalAiService: pulse() called before init — skipping');
      return null;
    }

    final config = GenerationConfig(
      maxTokens: maxOutputTokensLimit,
      temperature: temperature,
    );

    final prompt = _buildPulsePrompt(text);
    logger.i('LocalAiService: pulse sending (${text.length} chars input)');

    try {
      final response = await _ai
          .generateText(prompt: prompt, config: config)
          .timeout(const Duration(seconds: 15));
      logger.i('LocalAiService: pulse response '
          '(${response.text.length} chars): '
          '${response.text.substring(0, response.text.length.clamp(0, 200))}');
      final parsed = extractJson(response.text);
      if (parsed != null) {
        logger.i('LocalAiService: pulse result — $parsed');
      } else {
        logger.w('LocalAiService: pulse — could not parse JSON');
      }
      return parsed;
    } on TimeoutException {
      logger.w('LocalAiService: pulse timed out after 15s');
      return null;
    } catch (e) {
      logger.w('LocalAiService: pulse failed: $e');
      return null;
    }
  }

  /// Single-call observation extraction. Returns a one-sentence observation
  /// about the key point in this segment, or null on failure.
  /// Uses [_generate] (with BUSY retries) since this runs in parallel with
  /// Whisper transcription — AICore is free.
  Future<String?> observe(
    String text, {
    double temperature = 0.2,
  }) async {
    if (!_initialized) {
      logger.w('LocalAiService: observe() called before init — skipping');
      return null;
    }

    final config = GenerationConfig(
      maxTokens: maxOutputTokensLimit,
      temperature: temperature,
    );

    final t = _truncateTranscript(text);
    final prompt =
        'You are a sales coach reviewing a salesperson\'s call. '
        'Identify the most notable sales technique or mistake in this segment. '
        'Flag good techniques (rapport building, objection handling, closing, '
        'active listening, upselling) with a + prefix and bad habits '
        '(talking over customer, ignoring objections, no call-to-action, '
        'being pushy, lack of empathy) with a - prefix.\n'
        'Return ONLY a JSON object: {"observation":"+ or - one clear sentence"}\n'
        'No other text.\n\n'
        'Transcript:\n$t';

    try {
      final raw = await _generate(prompt, config);
      final parsed = extractJson(raw);
      final observation = parsed?['observation'] as String?;
      if (observation != null && observation.isNotEmpty) {
        logger.i('LocalAiService: observe result — $observation');
        return observation;
      }
      logger.w('LocalAiService: observe — no observation in response');
      return null;
    } catch (e) {
      logger.w('LocalAiService: observe failed: $e');
      return null;
    }
  }

  static String _buildPulsePrompt(String transcript) {
    final t = _truncateTranscript(transcript);
    return 'Quick-analyze this partial transcript. Return ONLY a JSON object:\n'
        '{"sentiment":"positive|neutral|negative","topic":"main topic in 2-3 words","quality":N}\n'
        'quality is 1-10. Be concise. No other text.\n\n'
        'Transcript:\n$t';
  }

  void dispose() {
    _initialized = false;
  }
}
