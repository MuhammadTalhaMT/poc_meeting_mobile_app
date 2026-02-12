import 'dart:async';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';
import 'package:burj/domain/services/local_ai_service.dart';

/// On-device LLM analysis using flutter_gemma or flutter_local_ai.
/// Supports Qwen, Gemma, Llama, DeepSeek and other models in .task and
/// .litertlm formats (custom), or OS-provided models via flutter_local_ai
/// (on_device).
class LlmService {
  InferenceModel? _model;
  String? _installedModelPath;
  PreferredBackend? _activeBackend;
  ModelType _activeModelType = ModelType.qwen;
  String _activeProvider = 'custom';

  final LocalAiService _localAiService = LocalAiService();

  bool get isModelLoaded =>
      _activeProvider == 'on_device'
          ? _localAiService.isInitialized
          : _model != null;
  String? get loadedModelPath => _installedModelPath;
  String get activeProvider => _activeProvider;

  /// Map a string backend key to the flutter_gemma PreferredBackend enum.
  static PreferredBackend parseBackend(String backend) {
    switch (backend) {
      case 'cpu':
        return PreferredBackend.cpu;
      case 'npu':
        return PreferredBackend.npu;
      case 'gpu':
      default:
        return PreferredBackend.gpu;
    }
  }

  /// Map a string model type key to the flutter_gemma ModelType enum.
  static ModelType parseModelType(String modelType) {
    switch (modelType) {
      case 'gemmaIt':
        return ModelType.gemmaIt;
      case 'llama':
        return ModelType.llama;
      case 'deepSeek':
        return ModelType.deepSeek;
      case 'hammer':
        return ModelType.hammer;
      case 'general':
        return ModelType.general;
      case 'qwen':
      default:
        return ModelType.qwen;
    }
  }

  /// Determine max tokens based on model filename. Parses `ekv(\d+)` pattern
  /// from the filename (e.g. `ekv1280` → 1280). Falls back to 1024 if not found.
  static int resolveMaxTokens(String modelPath) {
    final fileName = modelPath.split(RegExp(r'[/\\]')).last;
    final match = RegExp(r'ekv(\d+)').firstMatch(fileName);
    if (match != null) {
      final tokens = int.tryParse(match.group(1)!);
      if (tokens != null && tokens > 0) return tokens;
    }
    // Safe default that works with most models
    return 1024;
  }

  /// Install and load a model from the given file path,
  /// or initialize the on-device AI provider.
  Future<void> loadModel({
    required String modelPath,
    String preferredBackend = 'gpu',
    String llmProvider = 'custom',
    String modelType = 'qwen',
  }) async {
    _activeProvider = llmProvider;

    if (llmProvider == 'on_device') {
      // Initialize flutter_local_ai
      if (_localAiService.isInitialized) {
        logger.i('On-device AI already initialized');
        return;
      }

      // Dispose flutter_gemma model if any
      _disposeGemma();

      logger.i('Initializing on-device AI provider...');
      await _localAiService.initialize();
      logger.i('On-device AI provider ready');
      return;
    }

    // Custom model path via flutter_gemma
    final backend = parseBackend(preferredBackend);
    final parsedModelType = parseModelType(modelType);

    // If same model, backend, and type are already loaded, skip
    if (_installedModelPath == modelPath &&
        _activeBackend == backend &&
        _activeModelType == parsedModelType &&
        _model != null) {
      logger.i('LLM model already loaded: $modelPath ($preferredBackend, $modelType)');
      return;
    }

    // Determine maxTokens from filename
    final maxTokens = resolveMaxTokens(modelPath);

    logger.i(
        'Installing LLM model: $modelPath (type=$modelType, maxTokens=$maxTokens, backend=$preferredBackend)');

    // Dispose previous instances
    _disposeGemma();
    _localAiService.dispose();

    // Install model from file path
    await FlutterGemma.installModel(
      modelType: parsedModelType,
    ).fromFile(modelPath).install();

    // Get the active model with the preferred backend
    _model = await FlutterGemma.getActiveModel(
      maxTokens: maxTokens,
      preferredBackend: backend,
    );
    _installedModelPath = modelPath;
    _activeBackend = backend;
    _activeModelType = parsedModelType;

    logger.i('LLM model loaded successfully (type=$modelType, backend=$preferredBackend, maxTokens=$maxTokens)');
  }

  /// Analyze a transcription using the loaded model with a scoring rubric.
  /// Returns a Stream of token strings for real-time display.
  Stream<String> analyze(
    String transcriptionText, {
    required ScoringRubric rubric,
    double temperature = 0.3,
    int maxTokens = 1536,
  }) async* {
    if (_activeProvider == 'on_device') {
      yield* _localAiService.analyze(
        transcriptionText,
        rubric: rubric,
        temperature: temperature,
        maxTokens: maxTokens,
      );
      return;
    }

    if (_model == null) {
      throw StateError('LLM model not loaded. Call loadModel() first.');
    }

    final prompt = _buildAnalysisPrompt(rubric);

    logger.i(
        'Starting analysis (${transcriptionText.length} chars, temp=$temperature, rubric=${rubric.id})');

    final chat = await _model!.createChat(
      temperature: temperature,
      topK: 40,
      modelType: _activeModelType,
    );

    await chat.addQuery(
      Message(text: '$prompt\n$transcriptionText', isUser: true),
    );

    await for (final response in chat.generateChatResponseAsync()) {
      if (response is TextResponse) {
        yield response.token;
      }
    }

    logger.i('Analysis complete');
  }

  /// Lightweight single-call pulse analysis during transcription.
  /// Returns a map with sentiment, topic, quality — or null on failure.
  Future<Map<String, dynamic>?> pulse(
    String text, {
    double temperature = 0.2,
  }) async {
    if (_activeProvider == 'on_device') {
      return _localAiService.pulse(text, temperature: temperature);
    }

    if (_model == null) {
      logger.w('LlmService: pulse() called but model not loaded — skipping');
      return null;
    }

    try {
      final prompt =
          'Quick-analyze this partial transcript. Return ONLY a JSON object:\n'
          '{"sentiment":"positive|neutral|negative","topic":"main topic in 2-3 words","quality":N}\n'
          'quality is 1-10. Be concise. No other text.\n\n'
          'Transcript:\n$text';

      final chat = await _model!.createChat(
        temperature: temperature,
        topK: 40,
        modelType: _activeModelType,
      );

      await chat.addQuery(Message(text: prompt, isUser: true));

      final buf = StringBuffer();
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) {
          buf.write(response.token);
        }
      }

      return LocalAiService.extractJson(buf.toString());
    } catch (e) {
      logger.w('LlmService: pulse() failed: $e');
      return null;
    }
  }

  /// Single-call observation extraction for a transcription chunk.
  /// Returns a one-sentence observation, or null on failure.
  Future<String?> observe(
    String text, {
    double temperature = 0.2,
  }) async {
    if (_activeProvider == 'on_device') {
      return _localAiService.observe(text, temperature: temperature);
    }

    if (_model == null) {
      logger.w('LlmService: observe() called but model not loaded — skipping');
      return null;
    }

    try {
      final prompt =
          'You are a sales coach reviewing a salesperson\'s call. '
          'Identify the most notable sales technique or mistake in this segment. '
          'Flag good techniques (rapport building, objection handling, closing, '
          'active listening, upselling) with a + prefix and bad habits '
          '(talking over customer, ignoring objections, no call-to-action, '
          'being pushy, lack of empathy) with a - prefix.\n'
          'Return ONLY a JSON object: {"observation":"+ or - one clear sentence"}\n'
          'No other text.\n\n'
          'Transcript:\n$text';

      final chat = await _model!.createChat(
        temperature: temperature,
        topK: 40,
        modelType: _activeModelType,
      );

      await chat.addQuery(Message(text: prompt, isUser: true));

      final buf = StringBuffer();
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) {
          buf.write(response.token);
        }
      }

      final parsed = LocalAiService.extractJson(buf.toString());
      return parsed?['observation'] as String?;
    } catch (e) {
      logger.w('LlmService: observe() failed: $e');
      return null;
    }
  }

  /// Build the analysis prompt dynamically from rubric criteria.
  String _buildAnalysisPrompt(ScoringRubric rubric) {
    final criteriaLines = rubric.criteria
        .map((c) => '- ${c.name}: ${c.description}')
        .join('\n');

    return 'You are an expert conversation analyst. Analyze the following transcript and return a JSON object with this exact structure:\n'
        '{"sentiment":"positive|neutral|negative","topics":["topic1","topic2"],"summary":"2-3 sentence summary","action_items":["item1","item2"],"suggestions":["suggestion1","suggestion2"],"scores":[{"name":"CriterionName","score":N,"reason":"brief reason"}]}\n\n'
        'Score each criterion from 1 (worst) to 10 (best).\n\n'
        'Criteria to score:\n'
        '$criteriaLines\n\n'
        'Return ONLY the JSON object. No other text.\n\n'
        'Transcript:\n';
  }

  /// Summarize transcription text using the loaded model.
  /// Returns a Stream of token strings for real-time display.
  @Deprecated('Use analyze() instead')
  Stream<String> summarize(
    String transcriptionText, {
    String? systemPrompt,
    double temperature = 0.7,
    int maxTokens = 1024,
  }) async* {
    if (_model == null) {
      throw StateError('LLM model not loaded. Call loadModel() first.');
    }

    final prompt = systemPrompt ?? 'Summarize the following transcript:\n';

    logger.i(
        'Starting summarization (${transcriptionText.length} chars, temp=$temperature)');

    final chat = await _model!.createChat(
      temperature: temperature,
      topK: 40,
      modelType: _activeModelType,
    );

    await chat.addQuery(
      Message(text: '$prompt\n$transcriptionText', isUser: true),
    );

    await for (final response in chat.generateChatResponseAsync()) {
      if (response is TextResponse) {
        yield response.token;
      }
    }

    logger.i('Summarization complete');
  }

  void _disposeGemma() {
    _model?.close();
    _model = null;
    _installedModelPath = null;
    _activeBackend = null;
  }

  void dispose() {
    _disposeGemma();
    _localAiService.dispose();
  }
}
