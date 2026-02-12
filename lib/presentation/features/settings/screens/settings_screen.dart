import 'package:flutter/material.dart';
import 'package:burj/core/config/model_settings.dart';
import 'package:burj/core/utils/toast_helper.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';
import 'package:burj/domain/services/rubric_service.dart';
import 'package:burj/presentation/features/settings/widgets/rubric_editor_sheet.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';
import 'package:burj/presentation/shared/widgets/glass_app_bar.dart';
import 'package:burj/presentation/shared/widgets/gradient_button.dart';
import 'package:burj/presentation/features/model_management/screens/model_management_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback? onNavigateToTranscription;
  final VoidCallback? onSettingsSaved;

  const SettingsScreen({
    super.key,
    this.onNavigateToTranscription,
    this.onSettingsSaved,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isLoading = true;
  ModelSettings? _settings;
  ModelSettings? _pendingSettings;
  bool _hasUnsavedChanges = false;
  String _appVersion = '';

  final RubricService _rubricService = RubricService();
  List<ScoringRubric> _rubrics = [];
  String _selectedRubricId = RubricService.defaultRubricId;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() => _isLoading = true);
    try {
      final settings = await ModelSettings.load();
      final packageInfo = await PackageInfo.fromPlatform();
      _rubrics = await _rubricService.getAllRubrics();
      _selectedRubricId = await _rubricService.getSelectedRubricId();

      setState(() {
        _settings = settings;
        _pendingSettings = settings;
        _hasUnsavedChanges = false;
        _appVersion = packageInfo.version;
        _isLoading = false;
      });
    } catch (e) {
      logger.e('Failed to load settings: $e');
      setState(() => _isLoading = false);
    }
  }

  ScoringRubric? get _selectedRubric {
    for (final r in _rubrics) {
      if (r.id == _selectedRubricId) return r;
    }
    return _rubrics.isNotEmpty ? _rubrics.first : null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: 'Settings',
        leading: widget.onNavigateToTranscription != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: widget.onNavigateToTranscription,
                tooltip: 'Back to Transcription',
              )
            : null,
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
                _buildWhisperSettingsSection(),
                const SizedBox(height: 24),
                _buildLlmSettingsSection(),
                const SizedBox(height: 24),
                _buildManageModelsSection(),
                const SizedBox(height: 24),
                _buildRubricSection(),
                const SizedBox(height: 24),
                _buildAboutSection(),
              ],
            ),
    );
  }

  Widget _buildWhisperSettingsSection() {
    if (_pendingSettings == null) return const SizedBox.shrink();

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.mic, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text(
                'Transcription Settings',
                style: BurjTypography.title,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Transcription Provider
          _buildDropdownTile(
            title: 'Transcription Provider',
            subtitle: 'Engine used for speech-to-text',
            icon: Icons.record_voice_over,
            value: _pendingSettings!.transcriptionProvider,
            items: ModelSettings.supportedTranscriptionProviders.entries
                .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _pendingSettings =
                      _pendingSettings!.copyWith(transcriptionProvider: value);
                  _hasUnsavedChanges = true;
                });
              }
            },
          ),

          // ML Kit info text
          if (_pendingSettings!.transcriptionProvider == 'ml_kit')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BurjColors.accentCyan.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: BurjColors.accentCyan.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        color: BurjColors.accentCyan, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Uses your device\'s built-in speech recognition model. No download needed.',
                        style: TextStyle(
                          fontSize: 12,
                          color: BurjColors.accentCyan,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // whisper_kit info text
          if (_pendingSettings!.transcriptionProvider == 'whisper_kit')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BurjColors.accentCyan.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: BurjColors.accentCyan.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        color: BurjColors.accentCyan, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'whisper.cpp with ARM NEON — faster than sherpa_onnx on mobile. Android only.',
                        style: TextStyle(
                          fontSize: 12,
                          color: BurjColors.accentCyan,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Language dropdown
          _buildDropdownTile(
            title: 'Language',
            subtitle: 'Audio language for transcription',
            icon: Icons.language,
            value: _pendingSettings!.whisperLanguage,
            items: ModelSettings.supportedLanguages.entries
                .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _pendingSettings =
                      _pendingSettings!.copyWith(whisperLanguage: value);
                  _hasUnsavedChanges = true;
                });
              }
            },
          ),

          // Translate toggle (Whisper / whisper_kit only)
          if (_pendingSettings!.transcriptionProvider == 'whisper' ||
              _pendingSettings!.transcriptionProvider == 'whisper_kit') ...[
          const SizedBox(height: 12),

          _buildSwitchTile(
            title: 'Translate to English',
            subtitle: 'Translate non-English audio to English',
            icon: Icons.translate,
            value: _pendingSettings!.whisperTranslate,
            onChanged: (value) {
              setState(() {
                _pendingSettings =
                    _pendingSettings!.copyWith(whisperTranslate: value);
                _hasUnsavedChanges = true;
              });
            },
          ),
          ],
        ],
      ),
    );
  }

  Widget _buildLlmSettingsSection() {
    if (_pendingSettings == null) return const SizedBox.shrink();

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text(
                'LLM Settings',
                style: BurjTypography.title,
              ),
              if (_hasUnsavedChanges) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: BurjColors.warning.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Unsaved',
                    style: TextStyle(
                      color: BurjColors.warning,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),

          // AI Provider
          _buildDropdownTile(
            title: 'AI Provider',
            subtitle: 'Choose the AI engine for analysis',
            icon: Icons.auto_awesome,
            value: _pendingSettings!.llmProvider,
            items: ModelSettings.supportedProviders.entries
                .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _pendingSettings =
                      _pendingSettings!.copyWith(llmProvider: value);
                  _hasUnsavedChanges = true;
                });
              }
            },
          ),

          // On-device AI info text
          if (_pendingSettings!.llmProvider == 'on_device')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BurjColors.accentCyan.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: BurjColors.accentCyan.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        color: BurjColors.accentCyan, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Uses your device\'s built-in AI model. No model download required.',
                        style: TextStyle(
                          fontSize: 12,
                          color: BurjColors.accentCyan,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Preferred Backend (only for custom provider)
          if (_pendingSettings!.llmProvider == 'custom') ...[
            _buildDropdownTile(
              title: 'Inference Backend',
              subtitle: 'Hardware for LLM processing',
              icon: Icons.developer_board,
              value: _pendingSettings!.preferredBackend,
              items: ModelSettings.supportedBackends.entries
                  .map((e) => DropdownMenuItem(
                        value: e.key,
                        child: Row(
                          children: [
                            Text(e.value),
                            if (e.key == 'npu')
                              Text(
                                '  (.litertlm)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: BurjColors.textHint,
                                ),
                              ),
                          ],
                        ),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _pendingSettings =
                        _pendingSettings!.copyWith(preferredBackend: value);
                    _hasUnsavedChanges = true;
                  });
                }
              },
            ),

            // NPU warning if selected but model isn't .litertlm
            if (_pendingSettings!.preferredBackend == 'npu' &&
                _pendingSettings!.isLlmConfigured &&
                !_pendingSettings!.isLitertlmModel)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: BurjColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: BurjColors.warning.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber,
                          color: BurjColors.warning, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'NPU requires a .litertlm model file. Your current model is .task format.',
                          style: TextStyle(
                            fontSize: 12,
                            color: BurjColors.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 12),
          ],

          // Temperature
          _buildSliderTile(
            title: 'Temperature',
            subtitle: 'Controls analysis consistency',
            value: _pendingSettings!.temperature,
            min: ModelSettings.minTemperature,
            max: ModelSettings.maxTemperature,
            divisions: 20,
            valueLabel: _pendingSettings!.temperature.toStringAsFixed(2),
            icon: Icons.thermostat,
            onChanged: (value) {
              setState(() {
                _pendingSettings =
                    _pendingSettings!.copyWith(temperature: value);
                _hasUnsavedChanges = true;
              });
            },
          ),

          const SizedBox(height: 12),

          // Max Tokens
          _buildSliderTile(
            title: 'Max Tokens',
            subtitle: 'Maximum analysis length',
            value: _pendingSettings!.maxTokens.toDouble(),
            min: ModelSettings.minMaxTokens.toDouble(),
            max: ModelSettings.maxMaxTokens.toDouble(),
            divisions: 15,
            valueLabel: _pendingSettings!.maxTokens.toString(),
            icon: Icons.memory,
            onChanged: (value) {
              setState(() {
                _pendingSettings =
                    _pendingSettings!.copyWith(maxTokens: value.round());
                _hasUnsavedChanges = true;
              });
            },
          ),

          const SizedBox(height: 20),

          // Save button
          SizedBox(
            width: double.infinity,
            child: GradientButton(
              onPressed: _hasUnsavedChanges ? _saveSettings : null,
              icon: const Icon(Icons.save, size: 18),
              label: const Text('Save Settings'),
            ),
          ),

          const SizedBox(height: 12),

          // Reset button
          SizedBox(
            width: double.infinity,
            child: GradientButton.outlined(
              onPressed: _resetToDefaults,
              icon: const Icon(Icons.restore, size: 18),
              label: const Text('Reset to Defaults'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManageModelsSection() {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ModelManagementScreen(
              onNavigateToTranscription: () {
                Navigator.pop(context);
                widget.onNavigateToTranscription?.call();
              },
              onModelsChanged: () {
                widget.onSettingsSaved?.call();
              },
            ),
          ),
        );
      },
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: BurjColors.primary.withValues(alpha: 0.1),
              ),
              child: Icon(Icons.download, color: BurjColors.primary, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Manage Models', style: BurjTypography.subtitle),
                  const SizedBox(height: 2),
                  Text(
                    'Download and configure AI models',
                    style: BurjTypography.caption.copyWith(
                      color: BurjColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: BurjColors.textHint, size: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildRubricSection() {
    final rubric = _selectedRubric;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.rule, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text(
                'Analysis Rubric',
                style: BurjTypography.title,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Rubric dropdown
          _buildDropdownTile(
            title: 'Scoring Rubric',
            subtitle: 'Select criteria for conversation analysis',
            icon: Icons.grading,
            value: _selectedRubricId,
            items: _rubrics
                .map((r) => DropdownMenuItem(
                      value: r.id,
                      child: Text(r.name),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _selectedRubricId = value);
                _rubricService.setSelectedRubricId(value);
                _pendingSettings =
                    _pendingSettings?.copyWith(selectedRubricId: value);
                _hasUnsavedChanges = true;
              }
            },
          ),

          // Rubric preview
          if (rubric != null) ...[
            const SizedBox(height: 16),
            Text(
              rubric.description,
              style: BurjTypography.caption.copyWith(
                color: BurjColors.textSecondary,
                fontSize: 13,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 12),
            ...rubric.criteria.map((c) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: BurjColors.accentCyan.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${(c.weight * 100).round()}%',
                          style: BurjTypography.small.copyWith(
                            color: BurjColors.accentCyan,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          c.name,
                          style: BurjTypography.caption,
                        ),
                      ),
                    ],
                  ),
                )),
          ],

          const SizedBox(height: 16),

          // Create custom rubric button
          SizedBox(
            width: double.infinity,
            child: GradientButton.outlined(
              onPressed: _createCustomRubric,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Create Custom Rubric'),
            ),
          ),

          // Delete custom rubric (only for non-built-in)
          if (rubric != null && !rubric.isBuiltIn) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: () => _deleteCustomRubric(rubric.id),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Delete This Rubric'),
                style: TextButton.styleFrom(
                  foregroundColor: BurjColors.error.withOpacity(0.8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAboutSection() {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text(
                'About',
                style: BurjTypography.title,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildInfoRow('App Name', 'Transcribe', Icons.badge),
          const SizedBox(height: 12),
          _buildInfoRow('Version', _appVersion, Icons.numbers),
          const SizedBox(height: 12),
          _buildInfoRow('Description', 'Audio Transcription & Analysis',
              Icons.description),
        ],
      ),
    );
  }

  // ============================================================================
  // Widget Builders
  // ============================================================================

  Widget _buildSliderTile({
    required String title,
    required String subtitle,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String valueLabel,
    required IconData icon,
    required ValueChanged<double> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BurjColors.glassFillNested,
        borderRadius: BorderRadius.circular(BurjRadius.nested),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: BurjColors.accentCyan, size: 24),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: BurjTypography.subtitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: BurjTypography.caption.copyWith(
                        color: BurjColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: BurjColors.glassFill,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: Text(
                  valueLabel,
                  style: TextStyle(
                    color: BurjColors.accentCyan,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: BurjColors.accentCyan,
              inactiveTrackColor: Colors.white.withOpacity(0.08),
              thumbColor: BurjColors.accentCyan,
              overlayColor: BurjColors.accentCyan.withOpacity(0.2),
              trackHeight: 4,
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BurjColors.glassFillNested,
        borderRadius: BorderRadius.circular(BurjRadius.nested),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Row(
        children: [
          Icon(icon, color: BurjColors.accentCyan, size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: BurjColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: BurjColors.accentCyan,
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownTile<T>({
    required String title,
    required String subtitle,
    required IconData icon,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BurjColors.glassFillNested,
        borderRadius: BorderRadius.circular(BurjRadius.nested),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: BurjColors.accentCyan, size: 24),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: BurjTypography.subtitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: BurjTypography.caption.copyWith(
                        color: BurjColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: BurjColors.glassFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                dropdownColor: BurjColors.deepNavy,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                icon: Icon(Icons.arrow_drop_down,
                    color: BurjColors.accentCyan),
                items: items,
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: BurjColors.textHint, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: BurjTypography.caption.copyWith(
                  color: BurjColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: BurjTypography.body,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _saveSettings() async {
    if (_pendingSettings == null) return;

    await _pendingSettings!.save();
    setState(() {
      _settings = _pendingSettings;
      _hasUnsavedChanges = false;
    });

    widget.onSettingsSaved?.call();

    if (mounted) {
      ToastHelper.showSuccess(context, 'Settings saved');
    }
  }

  Future<void> _resetToDefaults() async {
    // Keep model paths, reset only tuning parameters
    final defaults = ModelSettings(
      llmModelPath: _settings?.llmModelPath ?? '',
      llmModelName: _settings?.llmModelName ?? '',
      whisperModelSize: _settings?.whisperModelSize ?? 'base',
    );
    await defaults.save();
    await _rubricService.setSelectedRubricId(RubricService.defaultRubricId);

    setState(() {
      _settings = defaults;
      _pendingSettings = defaults;
      _hasUnsavedChanges = false;
      _selectedRubricId = RubricService.defaultRubricId;
    });

    if (mounted) {
      ToastHelper.showSuccess(context, 'Settings reset to defaults');
    }
  }

  Future<void> _createCustomRubric() async {
    final rubric = await RubricEditorSheet.show(
      context,
      baseRubric: _selectedRubric,
    );
    if (rubric == null) return;

    await _rubricService.saveCustomRubric(rubric);
    await _rubricService.setSelectedRubricId(rubric.id);
    _rubrics = await _rubricService.getAllRubrics();
    setState(() {
      _selectedRubricId = rubric.id;
      _pendingSettings =
          _pendingSettings?.copyWith(selectedRubricId: rubric.id);
      _hasUnsavedChanges = true;
    });

    if (mounted) {
      ToastHelper.showSuccess(context, 'Custom rubric created');
    }
  }

  Future<void> _deleteCustomRubric(String id) async {
    final deleted = await _rubricService.deleteCustomRubric(id);
    if (!deleted) return;

    _rubrics = await _rubricService.getAllRubrics();
    _selectedRubricId = await _rubricService.getSelectedRubricId();
    setState(() {
      _pendingSettings =
          _pendingSettings?.copyWith(selectedRubricId: _selectedRubricId);
      _hasUnsavedChanges = true;
    });

    if (mounted) {
      ToastHelper.showSuccess(context, 'Rubric deleted');
    }
  }
}
