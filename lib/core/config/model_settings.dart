import 'package:shared_preferences/shared_preferences.dart';

/// Settings for Whisper transcription and LLM analysis models.
/// Persisted via SharedPreferences.
class ModelSettings {
  // SharedPreferences keys
  static const String keyWhisperModelSize = 'whisper_model_size';
  static const String keyWhisperLanguage = 'whisper_language';
  static const String keyWhisperTranslate = 'whisper_translate';
  static const String keyLlmModelPath = 'llm_model_path';
  static const String keyLlmModelName = 'llm_model_name';
  static const String keyTemperature = 'llm_temperature';
  static const String keyMaxTokens = 'llm_max_tokens';
  static const String keySelectedRubricId = 'selected_rubric_id';
  static const String keyPreferredBackend = 'llm_preferred_backend';
  static const String keyLlmProvider = 'llm_provider';
  static const String keyLlmModelType = 'llm_model_type';
  static const String keyTranscriptionProvider = 'transcription_provider';

  // Defaults
  static const String defaultWhisperModelSize = 'small';
  static const String defaultWhisperLanguage = 'auto';
  static const bool defaultWhisperTranslate = true;
  static const double defaultTemperature = 0.3;
  static const int defaultMaxTokens = 1536;
  static const String defaultSelectedRubricId = 'general';
  static const String defaultPreferredBackend = 'gpu';
  static const String defaultLlmProvider = 'custom';
  static const String defaultLlmModelType = 'qwen';
  static const String defaultTranscriptionProvider = 'whisper';

  // Validation ranges
  static const double minTemperature = 0.0;
  static const double maxTemperature = 2.0;
  static const int minMaxTokens = 256;
  static const int maxMaxTokens = 4096;

  // Supported whisper model sizes
  static const List<String> whisperModelSizes = [
    'tiny',
    'base',
    'small',
    'medium',
    'turbo',
  ];

  // Supported transcription providers
  static const Map<String, String> supportedTranscriptionProviders = {
    'whisper': 'Whisper (sherpa_onnx)',
    'whisper_kit': 'Whisper.cpp (whisper_kit)',
    'ml_kit': 'On-Device (ML Kit)',
  };

  // whisper_kit supported model sizes (ggml format, no turbo/large)
  static const List<String> whisperKitModelSizes = [
    'tiny',
    'base',
    'small',
    'medium',
  ];

  // Supported LLM providers
  static const Map<String, String> supportedProviders = {
    'custom': 'Custom Model (flutter_gemma)',
    'on_device': 'On-Device AI',
  };

  // Supported LLM model types (maps to flutter_gemma ModelType enum)
  static const Map<String, String> supportedModelTypes = {
    'qwen': 'Qwen',
    'gemmaIt': 'Gemma',
    'llama': 'Llama',
    'deepSeek': 'DeepSeek',
    'hammer': 'Hammer',
    'general': 'General (Phi, Falcon, etc.)',
  };

  // Supported LLM backends
  static const Map<String, String> supportedBackends = {
    'cpu': 'CPU',
    'gpu': 'GPU',
    'npu': 'NPU',
  };

  /// Try to auto-detect the model type from the filename.
  /// Returns null if unable to determine.
  static String? detectModelType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.contains('qwen')) return 'qwen';
    if (lower.contains('gemma')) return 'gemmaIt';
    if (lower.contains('llama') || lower.contains('tinyllama')) return 'llama';
    if (lower.contains('deepseek')) return 'deepSeek';
    if (lower.contains('hammer')) return 'hammer';
    if (lower.contains('phi') || lower.contains('falcon') || lower.contains('stablelm')) return 'general';
    return null;
  }

  /// Extract max KV cache tokens from filename (e.g. "ekv1280" → 1280).
  /// Returns null if not found.
  static int? extractMaxTokensFromFilename(String fileName) {
    final match = RegExp(r'ekv(\d+)').firstMatch(fileName);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  // Supported languages
  static const Map<String, String> supportedLanguages = {
    'auto': 'Auto Detect',
    'en': 'English',
    'ar': 'Arabic',
    'zh': 'Chinese',
    'fr': 'French',
    'de': 'German',
    'es': 'Spanish',
    'ja': 'Japanese',
    'ko': 'Korean',
    'pt': 'Portuguese',
    'ru': 'Russian',
    'tr': 'Turkish',
    'ur': 'Urdu',
  };

  // Current values
  final String whisperModelSize;
  final String whisperLanguage;
  final bool whisperTranslate;
  final String llmModelPath;
  final String llmModelName;
  final double temperature;
  final int maxTokens;
  final String selectedRubricId;
  final String preferredBackend;
  final String llmProvider;
  final String llmModelType;
  final String transcriptionProvider;

  const ModelSettings({
    this.whisperModelSize = defaultWhisperModelSize,
    this.whisperLanguage = defaultWhisperLanguage,
    this.whisperTranslate = defaultWhisperTranslate,
    this.llmModelPath = '',
    this.llmModelName = '',
    this.temperature = defaultTemperature,
    this.maxTokens = defaultMaxTokens,
    this.selectedRubricId = defaultSelectedRubricId,
    this.preferredBackend = defaultPreferredBackend,
    this.llmProvider = defaultLlmProvider,
    this.llmModelType = defaultLlmModelType,
    this.transcriptionProvider = defaultTranscriptionProvider,
  });

  bool get isWhisperConfigured =>
      transcriptionProvider == 'ml_kit' || whisperModelSize.isNotEmpty;
  bool get isLlmConfigured =>
      llmProvider == 'on_device' || llmModelPath.isNotEmpty;

  /// Whether the current LLM model is in .litertlm format (required for NPU).
  bool get isLitertlmModel =>
      llmModelPath.toLowerCase().endsWith('.litertlm');

  static Future<ModelSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ModelSettings(
      whisperModelSize:
          prefs.getString(keyWhisperModelSize) ?? defaultWhisperModelSize,
      whisperLanguage:
          prefs.getString(keyWhisperLanguage) ?? defaultWhisperLanguage,
      whisperTranslate:
          prefs.getBool(keyWhisperTranslate) ?? defaultWhisperTranslate,
      llmModelPath: prefs.getString(keyLlmModelPath) ?? '',
      llmModelName: prefs.getString(keyLlmModelName) ?? '',
      temperature: prefs.getDouble(keyTemperature) ?? defaultTemperature,
      maxTokens: prefs.getInt(keyMaxTokens) ?? defaultMaxTokens,
      selectedRubricId:
          prefs.getString(keySelectedRubricId) ?? defaultSelectedRubricId,
      preferredBackend:
          prefs.getString(keyPreferredBackend) ?? defaultPreferredBackend,
      llmProvider: prefs.getString(keyLlmProvider) ?? defaultLlmProvider,
      llmModelType:
          prefs.getString(keyLlmModelType) ?? defaultLlmModelType,
      transcriptionProvider: prefs.getString(keyTranscriptionProvider) ??
          defaultTranscriptionProvider,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyWhisperModelSize, whisperModelSize);
    await prefs.setString(keyWhisperLanguage, whisperLanguage);
    await prefs.setBool(keyWhisperTranslate, whisperTranslate);
    await prefs.setString(keyLlmModelPath, llmModelPath);
    await prefs.setString(keyLlmModelName, llmModelName);
    await prefs.setDouble(keyTemperature, temperature);
    await prefs.setInt(keyMaxTokens, maxTokens);
    await prefs.setString(keySelectedRubricId, selectedRubricId);
    await prefs.setString(keyPreferredBackend, preferredBackend);
    await prefs.setString(keyLlmProvider, llmProvider);
    await prefs.setString(keyLlmModelType, llmModelType);
    await prefs.setString(keyTranscriptionProvider, transcriptionProvider);
  }

  ModelSettings copyWith({
    String? whisperModelSize,
    String? whisperLanguage,
    bool? whisperTranslate,
    String? llmModelPath,
    String? llmModelName,
    double? temperature,
    int? maxTokens,
    String? selectedRubricId,
    String? preferredBackend,
    String? llmProvider,
    String? llmModelType,
    String? transcriptionProvider,
  }) {
    return ModelSettings(
      whisperModelSize: whisperModelSize ?? this.whisperModelSize,
      whisperLanguage: whisperLanguage ?? this.whisperLanguage,
      whisperTranslate: whisperTranslate ?? this.whisperTranslate,
      llmModelPath: llmModelPath ?? this.llmModelPath,
      llmModelName: llmModelName ?? this.llmModelName,
      temperature: temperature ?? this.temperature,
      maxTokens: maxTokens ?? this.maxTokens,
      selectedRubricId: selectedRubricId ?? this.selectedRubricId,
      preferredBackend: preferredBackend ?? this.preferredBackend,
      llmProvider: llmProvider ?? this.llmProvider,
      llmModelType: llmModelType ?? this.llmModelType,
      transcriptionProvider:
          transcriptionProvider ?? this.transcriptionProvider,
    );
  }
}
