import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:burj/core/config/model_settings.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/core/utils/toast_helper.dart';
import 'package:burj/domain/services/llm_service.dart';
import 'package:burj/domain/services/model_download_service.dart';
import 'package:burj/domain/services/whisper_kit_service.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';
import 'package:burj/presentation/shared/widgets/glass_app_bar.dart';
import 'package:burj/presentation/shared/widgets/gradient_button.dart';
import 'package:burj/presentation/shared/widgets/gradient_progress_bar.dart';

class ModelManagementScreen extends StatefulWidget {
  final VoidCallback? onNavigateToTranscription;
  final VoidCallback? onModelsChanged;

  const ModelManagementScreen({
    super.key,
    this.onNavigateToTranscription,
    this.onModelsChanged,
  });

  @override
  State<ModelManagementScreen> createState() => _ModelManagementScreenState();
}

class _ModelManagementScreenState extends State<ModelManagementScreen> {
  ModelSettings _settings = const ModelSettings();
  bool _isLoading = true;
  bool _isPickingFile = false;

  // Whisper (sherpa_onnx) download state
  final Map<String, bool> _downloadedModels = {};
  String? _downloadingSize;
  double _downloadProgress = 0.0;
  final ModelDownloadService _downloadService = ModelDownloadService();

  // whisper_kit (whisper.cpp) download state
  final Map<String, bool> _wkDownloadedModels = {};
  String? _wkDownloadingSize;
  double _wkDownloadProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() => _isLoading = true);
    try {
      _settings = await ModelSettings.load();
      // Check download status for each model size (sherpa_onnx)
      for (final size in ModelSettings.whisperModelSizes) {
        _downloadedModels[size] =
            await ModelDownloadService.isModelDownloaded(size);
      }
      // Check download status for whisper_kit models
      for (final size in ModelSettings.whisperKitModelSizes) {
        _wkDownloadedModels[size] =
            await WhisperKitService.isModelDownloaded(size);
      }
    } catch (e) {
      logger.e('Failed to load settings: $e');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _downloadWhisperModel(String size) async {
    if (_downloadingSize != null) return;

    setState(() {
      _downloadingSize = size;
      _downloadProgress = 0.0;
    });

    try {
      await _downloadService.downloadModel(
        size,
        onProgress: (progress) {
          if (mounted) {
            setState(() => _downloadProgress = progress);
          }
        },
      );

      _downloadedModels[size] = true;

      // Auto-select the downloaded model
      _settings = _settings.copyWith(whisperModelSize: size);
      await _settings.save();
      widget.onModelsChanged?.call();

      if (mounted) {
        ToastHelper.showSuccess(context, 'Whisper $size model downloaded');
      }
    } catch (e) {
      logger.e('Failed to download $size model: $e');
      if (mounted) {
        ToastHelper.showError(context, 'Download failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloadingSize = null;
          _downloadProgress = 0.0;
        });
      }
    }
  }

  Future<void> _deleteWhisperModel(String size) async {
    try {
      await ModelDownloadService.deleteModel(size);
      _downloadedModels[size] = false;

      // If the deleted model was selected, clear the selection
      if (_settings.whisperModelSize == size) {
        _settings = _settings.copyWith(whisperModelSize: '');
        await _settings.save();
        widget.onModelsChanged?.call();
      }

      setState(() {});
      if (mounted) {
        ToastHelper.showSuccess(context, 'Whisper $size model deleted');
      }
    } catch (e) {
      logger.e('Failed to delete $size model: $e');
      if (mounted) {
        ToastHelper.showError(context, 'Failed to delete: $e');
      }
    }
  }

  Future<void> _selectWhisperModel(String size) async {
    _settings = _settings.copyWith(whisperModelSize: size);
    await _settings.save();
    widget.onModelsChanged?.call();
    setState(() {});
    if (mounted) {
      ToastHelper.showSuccess(context, 'Whisper model set to: $size');
    }
  }

  // --- whisper_kit (whisper.cpp) model management ---

  Future<void> _downloadWkModel(String size) async {
    if (_wkDownloadingSize != null) return;

    setState(() {
      _wkDownloadingSize = size;
      _wkDownloadProgress = 0.0;
    });

    try {
      await WhisperKitService.download(
        size,
        onProgress: (progress) {
          if (mounted) {
            setState(() => _wkDownloadProgress = progress);
          }
        },
      );

      _wkDownloadedModels[size] = true;

      // Auto-select and switch provider to whisper_kit
      _settings = _settings.copyWith(
        whisperModelSize: size,
        transcriptionProvider: 'whisper_kit',
      );
      await _settings.save();
      widget.onModelsChanged?.call();

      if (mounted) {
        ToastHelper.showSuccess(context, 'Whisper.cpp $size model downloaded');
      }
    } catch (e) {
      logger.e('Failed to download whisper_kit $size model: $e');
      if (mounted) {
        ToastHelper.showError(context, 'Download failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _wkDownloadingSize = null;
          _wkDownloadProgress = 0.0;
        });
      }
    }
  }

  Future<void> _deleteWkModel(String size) async {
    try {
      final dir = await WhisperKitService.modelDirectory(size);
      final directory = Directory(dir);
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
      _wkDownloadedModels[size] = false;

      if (_settings.transcriptionProvider == 'whisper_kit' &&
          _settings.whisperModelSize == size) {
        _settings = _settings.copyWith(whisperModelSize: '');
        await _settings.save();
        widget.onModelsChanged?.call();
      }

      setState(() {});
      if (mounted) {
        ToastHelper.showSuccess(context, 'Whisper.cpp $size model deleted');
      }
    } catch (e) {
      logger.e('Failed to delete whisper_kit $size model: $e');
      if (mounted) {
        ToastHelper.showError(context, 'Failed to delete: $e');
      }
    }
  }

  Future<void> _selectWkModel(String size) async {
    _settings = _settings.copyWith(
      whisperModelSize: size,
      transcriptionProvider: 'whisper_kit',
    );
    await _settings.save();
    widget.onModelsChanged?.call();
    setState(() {});
    if (mounted) {
      ToastHelper.showSuccess(context, 'Whisper.cpp model set to: $size');
    }
  }

  Future<void> _selectLlmModel() async {
    if (_isPickingFile) return;

    try {
      setState(() => _isPickingFile = true);

      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        dialogTitle: 'Select LLM Model File (.task / .litertlm)',
        allowMultiple: false,
      );

      if (!mounted || result == null || result.files.single.path == null) {
        return;
      }

      final selectedFile = result.files.single;
      final filePath = selectedFile.path!;
      final fileName = selectedFile.name;

      // Auto-detect model type from filename
      final detectedType = ModelSettings.detectModelType(fileName) ??
          _settings.llmModelType;

      // Detect maxTokens for logging
      final detectedTokens = ModelSettings.extractMaxTokensFromFilename(fileName);
      logger.i('LLM model selected: $fileName (detected type=$detectedType, '
          'maxTokens=${detectedTokens ?? "default"})');

      final modelType = LlmService.parseModelType(detectedType);

      await FlutterGemma.installModel(
        modelType: modelType,
      ).fromFile(filePath).install();

      _settings = _settings.copyWith(
        llmModelPath: filePath,
        llmModelName: fileName,
        llmModelType: detectedType,
      );
      await _settings.save();
      widget.onModelsChanged?.call();

      if (mounted) {
        final typeName = ModelSettings.supportedModelTypes[detectedType] ?? detectedType;
        ToastHelper.showSuccess(context, 'LLM model installed: $fileName ($typeName)');
        setState(() {});
      }
    } catch (e) {
      logger.e('Failed to select LLM model: $e');
      if (mounted) {
        ToastHelper.showError(context, 'Failed to select model: $e');
      }
    } finally {
      if (mounted) setState(() => _isPickingFile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: 'Models',
        actions: [
          if (widget.onNavigateToTranscription != null)
            IconButton(
              icon: const Icon(Icons.transcribe, color: Colors.white),
              onPressed: widget.onNavigateToTranscription,
              tooltip: 'Go to Transcription',
            ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(BurjColors.accentCyan),
              ),
            )
          : ListView(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + kToolbarHeight + 16,
                left: 16,
                right: 16,
                bottom: 16,
              ),
              children: [
                _buildWhisperCard(),
                const SizedBox(height: 16),
                _buildWhisperKitCard(),
                const SizedBox(height: 16),
                _buildLlmCard(),
                const SizedBox(height: 24),
                _buildInfoCard(),
              ],
            ),
    );
  }

  Widget _buildWhisperCard() {
    final hasDownloaded =
        _downloadedModels.values.any((downloaded) => downloaded);

    return GlassCard(
      borderColor: hasDownloaded
          ? BurjColors.success.withOpacity(0.25)
          : BurjColors.warning.withOpacity(0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasDownloaded ? Icons.check_circle : Icons.mic,
                color: hasDownloaded ? BurjColors.success : BurjColors.warning,
                size: 24,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Whisper (Transcription)',
                  style: BurjTypography.title,
                ),
              ),
              if (_settings.whisperModelSize.isNotEmpty &&
                  (_downloadedModels[_settings.whisperModelSize] ?? false))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: BurjColors.success.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: BurjColors.success.withOpacity(0.3),
                    ),
                  ),
                  child: Text(
                    _settings.whisperModelSize.toUpperCase(),
                    style: BurjTypography.caption.copyWith(
                      color: BurjColors.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Download ONNX Whisper models for on-device transcription.',
            style: BurjTypography.body.copyWith(
              color: BurjColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),

          // Model size rows
          ...ModelSettings.whisperModelSizes.map((size) {
            return _buildWhisperModelRow(size);
          }),
        ],
      ),
    );
  }

  Widget _buildWhisperModelRow(String size) {
    final isDownloaded = _downloadedModels[size] ?? false;
    final isSelected = _settings.whisperModelSize == size;
    final isDownloading = _downloadingSize == size;
    final isAnyDownloading = _downloadingSize != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isSelected && isDownloaded
            ? BurjColors.accentCyan.withOpacity(0.06)
            : BurjColors.glassFillNested,
        borderRadius: BorderRadius.circular(BurjRadius.nested),
        border: isSelected && isDownloaded
            ? Border.all(
                color: BurjColors.accentCyan.withOpacity(0.3), width: 1)
            : Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Status icon
              if (isDownloaded)
                Icon(Icons.check_circle, color: BurjColors.success, size: 20)
              else if (isDownloading)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(BurjColors.accentCyan),
                  ),
                )
              else
                Icon(Icons.cloud_download,
                    color: BurjColors.textHint, size: 20),

              const SizedBox(width: 12),

              // Model info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      size.toUpperCase(),
                      style: BurjTypography.subtitle.copyWith(
                        color: isSelected && isDownloaded
                            ? BurjColors.accentCyan
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ModelDownloadService.modelSizeDescriptions[size] ?? '',
                      style: BurjTypography.small.copyWith(
                        color: BurjColors.textHint,
                      ),
                    ),
                  ],
                ),
              ),

              // Action buttons
              if (isDownloaded) ...[
                // Select button (if not already selected)
                if (!isSelected)
                  SizedBox(
                    height: 32,
                    child: TextButton(
                      onPressed: () => _selectWhisperModel(size),
                      style: TextButton.styleFrom(
                        foregroundColor: BurjColors.accentCyan,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Text('Use', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                // Delete button
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    icon: Icon(Icons.delete_outline,
                        color: BurjColors.error.withOpacity(0.6), size: 18),
                    onPressed: isAnyDownloading
                        ? null
                        : () => _deleteWhisperModel(size),
                    padding: EdgeInsets.zero,
                    tooltip: 'Delete model',
                  ),
                ),
              ] else if (!isDownloading) ...[
                SizedBox(
                  height: 32,
                  child: TextButton.icon(
                    onPressed:
                        isAnyDownloading ? null : () => _downloadWhisperModel(size),
                    icon: const Icon(Icons.download, size: 16),
                    label:
                        const Text('Download', style: TextStyle(fontSize: 12)),
                    style: TextButton.styleFrom(
                      foregroundColor: BurjColors.accentCyan,
                      disabledForegroundColor: Colors.white24,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                  ),
                ),
              ],
            ],
          ),

          // Download progress bar
          if (isDownloading) ...[
            const SizedBox(height: 8),
            GradientProgressBar(
              value: _downloadProgress,
              height: 4,
              borderRadius: 4,
            ),
            const SizedBox(height: 4),
            Text(
              '${(_downloadProgress * 100).toStringAsFixed(1)}%',
              style: TextStyle(
                color: BurjColors.textHint,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // --- whisper_kit (whisper.cpp) UI ---

  static const Map<String, String> _wkModelDescriptions = {
    'tiny': '~75 MB - Fastest, lower accuracy',
    'base': '~142 MB - Good balance',
    'small': '~466 MB - Recommended for Arabic',
    'medium': '~1.5 GB - Best accuracy, slower',
  };

  Widget _buildWhisperKitCard() {
    final hasDownloaded =
        _wkDownloadedModels.values.any((downloaded) => downloaded);
    final isActiveProvider = _settings.transcriptionProvider == 'whisper_kit';

    return GlassCard(
      borderColor: hasDownloaded && isActiveProvider
          ? BurjColors.success.withOpacity(0.25)
          : hasDownloaded
              ? BurjColors.accentCyan.withOpacity(0.15)
              : BurjColors.warning.withOpacity(0.15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasDownloaded ? Icons.check_circle : Icons.speed,
                color: hasDownloaded && isActiveProvider
                    ? BurjColors.success
                    : hasDownloaded
                        ? BurjColors.accentCyan
                        : BurjColors.textHint,
                size: 24,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Whisper.cpp (Faster)',
                  style: BurjTypography.title,
                ),
              ),
              if (isActiveProvider &&
                  _settings.whisperModelSize.isNotEmpty &&
                  (_wkDownloadedModels[_settings.whisperModelSize] ?? false))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: BurjColors.success.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: BurjColors.success.withOpacity(0.3),
                    ),
                  ),
                  child: Text(
                    _settings.whisperModelSize.toUpperCase(),
                    style: BurjTypography.caption.copyWith(
                      color: BurjColors.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'whisper.cpp with ARM NEON SIMD — faster on mobile. '
            'Android only.',
            style: BurjTypography.body.copyWith(
              color: BurjColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),

          ...ModelSettings.whisperKitModelSizes.map((size) {
            return _buildWkModelRow(size);
          }),
        ],
      ),
    );
  }

  Widget _buildWkModelRow(String size) {
    final isDownloaded = _wkDownloadedModels[size] ?? false;
    final isActiveProvider = _settings.transcriptionProvider == 'whisper_kit';
    final isSelected = isActiveProvider && _settings.whisperModelSize == size;
    final isDownloading = _wkDownloadingSize == size;
    final isAnyDownloading =
        _wkDownloadingSize != null || _downloadingSize != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isSelected && isDownloaded
            ? BurjColors.accentCyan.withOpacity(0.06)
            : BurjColors.glassFillNested,
        borderRadius: BorderRadius.circular(BurjRadius.nested),
        border: isSelected && isDownloaded
            ? Border.all(
                color: BurjColors.accentCyan.withOpacity(0.3), width: 1)
            : Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              if (isDownloaded)
                Icon(Icons.check_circle, color: BurjColors.success, size: 20)
              else if (isDownloading)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(BurjColors.accentCyan),
                  ),
                )
              else
                Icon(Icons.cloud_download,
                    color: BurjColors.textHint, size: 20),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      size.toUpperCase(),
                      style: BurjTypography.subtitle.copyWith(
                        color: isSelected && isDownloaded
                            ? BurjColors.accentCyan
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _wkModelDescriptions[size] ?? '',
                      style: BurjTypography.small.copyWith(
                        color: BurjColors.textHint,
                      ),
                    ),
                  ],
                ),
              ),

              if (isDownloaded) ...[
                if (!isSelected)
                  SizedBox(
                    height: 32,
                    child: TextButton(
                      onPressed: () => _selectWkModel(size),
                      style: TextButton.styleFrom(
                        foregroundColor: BurjColors.accentCyan,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Text('Use', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    icon: Icon(Icons.delete_outline,
                        color: BurjColors.error.withOpacity(0.6), size: 18),
                    onPressed: isAnyDownloading
                        ? null
                        : () => _deleteWkModel(size),
                    padding: EdgeInsets.zero,
                    tooltip: 'Delete model',
                  ),
                ),
              ] else if (!isDownloading) ...[
                SizedBox(
                  height: 32,
                  child: TextButton.icon(
                    onPressed:
                        isAnyDownloading ? null : () => _downloadWkModel(size),
                    icon: const Icon(Icons.download, size: 16),
                    label:
                        const Text('Download', style: TextStyle(fontSize: 12)),
                    style: TextButton.styleFrom(
                      foregroundColor: BurjColors.accentCyan,
                      disabledForegroundColor: Colors.white24,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (isDownloading) ...[
            const SizedBox(height: 8),
            GradientProgressBar(
              value: _wkDownloadProgress,
              height: 4,
              borderRadius: 4,
            ),
            const SizedBox(height: 4),
            Text(
              '${(_wkDownloadProgress * 100).toStringAsFixed(1)}%',
              style: TextStyle(
                color: BurjColors.textHint,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _changeLlmModelType(String newType) async {
    _settings = _settings.copyWith(llmModelType: newType);
    await _settings.save();
    widget.onModelsChanged?.call();
    setState(() {});
  }

  Widget _buildLlmCard() {
    final hasModel = _settings.isLlmConfigured;
    final modelTypeName =
        ModelSettings.supportedModelTypes[_settings.llmModelType] ??
            _settings.llmModelType;

    return GlassCard(
      borderColor: hasModel
          ? BurjColors.success.withOpacity(0.25)
          : BurjColors.warning.withOpacity(0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasModel ? Icons.check_circle : Icons.psychology,
                color: hasModel ? BurjColors.success : BurjColors.warning,
                size: 24,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'LLM (Analysis)',
                  style: BurjTypography.title,
                ),
              ),
              if (hasModel)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: BurjColors.accentCyan.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: BurjColors.accentCyan.withOpacity(0.3),
                    ),
                  ),
                  child: Text(
                    modelTypeName,
                    style: BurjTypography.caption.copyWith(
                      color: BurjColors.accentCyan,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Select a .task or .litertlm model file. Supports Qwen, Gemma, Llama, DeepSeek and more.',
            style: BurjTypography.body.copyWith(
              color: BurjColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),

          if (hasModel) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: BurjColors.glassFillNested,
                borderRadius: BorderRadius.circular(BurjRadius.nested),
                border: Border.all(color: Colors.white.withOpacity(0.06)),
              ),
              child: Row(
                children: [
                  Icon(Icons.file_present,
                      color: BurjColors.accentCyan, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _settings.llmModelName,
                          style: BurjTypography.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        () {
                          final tokens = ModelSettings
                              .extractMaxTokensFromFilename(
                                  _settings.llmModelName);
                          if (tokens == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'KV cache: $tokens tokens',
                              style: BurjTypography.small.copyWith(
                                color: BurjColors.textHint,
                              ),
                            ),
                          );
                        }(),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Model type selector
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: BurjColors.glassFillNested,
                borderRadius: BorderRadius.circular(BurjRadius.nested),
                border: Border.all(color: Colors.white.withOpacity(0.04)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Model Type',
                    style: BurjTypography.caption.copyWith(
                      color: BurjColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: BurjColors.glassFill,
                      borderRadius: BorderRadius.circular(8),
                      border:
                          Border.all(color: Colors.white.withOpacity(0.08)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _settings.llmModelType,
                        isExpanded: true,
                        dropdownColor: BurjColors.deepNavy,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 14),
                        icon: Icon(Icons.arrow_drop_down,
                            color: BurjColors.accentCyan),
                        items: ModelSettings.supportedModelTypes.entries
                            .map((e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ))
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            _changeLlmModelType(value);
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          SizedBox(
            width: double.infinity,
            child: GradientButton(
              onPressed: _isPickingFile ? null : _selectLlmModel,
              icon: _isPickingFile
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.folder_open),
              label: Text(hasModel ? 'Change Model' : 'Select Model File'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard() {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline,
                  color: BurjColors.textHint, size: 20),
              const SizedBox(width: 8),
              Text(
                'Getting Models',
                style: BurjTypography.subtitle.copyWith(
                  color: BurjColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Whisper models are downloaded from HuggingFace.\n'
            'For Arabic, "turbo" (large-v3-turbo) gives the best accuracy.\n'
            '"small" or "medium" are good lighter alternatives.\n\n'
            'For LLM analysis, download a .task model file from HuggingFace '
            'and transfer it to your device. Supported: Qwen, Gemma, Llama, DeepSeek and more.',
            style: BurjTypography.body.copyWith(
              color: BurjColors.textHint,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
