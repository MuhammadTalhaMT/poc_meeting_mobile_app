import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:burj/core/config/model_settings.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/core/utils/toast_helper.dart';
import 'package:burj/domain/entities/analysis_result.dart';
import 'package:burj/domain/entities/pipeline_event.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';
import 'package:burj/domain/services/chunked_pipeline_service.dart';
import 'package:burj/domain/services/llm_service.dart';
import 'package:burj/domain/services/model_download_service.dart';
import 'package:burj/domain/services/whisper_kit_service.dart';
import 'package:burj/domain/services/transcription_history_service.dart';
import 'package:burj/domain/services/rubric_service.dart';
import 'package:burj/domain/entities/transcription_record.dart';
import 'package:burj/presentation/features/transcription/widgets/transcription_history_drawer.dart';
import 'package:burj/presentation/features/transcription/widgets/analysis_result_card.dart';
import 'package:burj/presentation/features/transcription/widgets/live_analysis_panel.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';
import 'package:burj/presentation/shared/widgets/glass_app_bar.dart';
import 'package:burj/presentation/shared/widgets/gradient_button.dart';

class TranscriptionScreen extends StatefulWidget {
  final VoidCallback? onNavigateToModels;
  final VoidCallback? onNavigateToSettings;

  const TranscriptionScreen({
    super.key,
    this.onNavigateToModels,
    this.onNavigateToSettings,
  });

  @override
  State<TranscriptionScreen> createState() => TranscriptionScreenState();
}

class TranscriptionScreenState extends State<TranscriptionScreen> {
  final LlmService _llmService = LlmService();
  final TranscriptionHistoryService _historyService =
      TranscriptionHistoryService();
  final RubricService _rubricService = RubricService();
  final GlobalKey<TranscriptionHistoryDrawerState> _drawerKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _scrollController = ScrollController();

  ModelSettings _settings = const ModelSettings();
  String? _selectedFilePath;
  String? _selectedFileName;
  String _transcriptionText = '';
  String _partialTranscriptionText = ''; // live partial from ML Kit streaming
  List<String> _transcriptSegments = []; // individual text segments for split-panel
  String _rawAnalysisText = '';
  AnalysisResult? _analysisResult;
  bool _analysisParseError = false;
  String? _currentRecordId;
  String _statusMessage = '';

  // Pipeline state
  ChunkedPipelineService? _pipelineService;
  StreamSubscription<PipelineEvent>? _pipelineSubscription;
  bool _isProcessing = false;
  bool _isAnalyzing = false; // standalone analysis of loaded records
  int _totalChunks = 0;
  int _completedPhases = 0; // incremented on each transcription/analysis completed
  double _segmentFraction = 0.0; // 0.0-1.0 progress within current transcription phase
  String _chunkPhase = '';
  int _analysisCallsCompleted = 0; // counts intermediate results (1/3, 2/3, 3/3)

  // Pulse analysis state
  String? _pulseSentiment;
  String? _pulseTopic;
  int? _pulseQuality;

  // Observation feed — grows as Whisper chunks are analyzed
  List<String> _observations = [];

  // Rubric state
  List<ScoringRubric> _rubrics = [];
  ScoringRubric? _selectedRubric;

  @override
  void initState() {
    super.initState();
    _initServices();
  }

  Future<void> _initServices() async {
    try {
      await _historyService.initialize();
      _settings = await ModelSettings.load();
      await _loadRubrics();
      setState(() {});
    } catch (e) {
      logger.e('Failed to init services: $e');
    }
  }

  Future<void> _loadRubrics() async {
    _rubrics = await _rubricService.getAllRubrics();
    _selectedRubric = await _rubricService.getSelectedRubric();
  }

  /// Open the history drawer programmatically (used by HomeScreen).
  void openHistoryDrawer() {
    _scaffoldKey.currentState?.openDrawer();
  }

  /// Called by HomeScreen when model settings change.
  Future<void> reloadModels() async {
    _settings = await ModelSettings.load();
    _llmService.dispose();
    await _loadRubrics();
    setState(() {});
  }

  @override
  void dispose() {
    _pipelineSubscription?.cancel();
    _pipelineService?.dispose();
    _llmService.dispose();
    _historyService.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _pickAudioFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac'],
        dialogTitle: 'Select Audio File',
        allowMultiple: false,
      );

      if (result == null || result.files.single.path == null) return;

      setState(() {
        _selectedFilePath = result.files.single.path;
        _selectedFileName = result.files.single.name;
        _transcriptionText = '';
        _rawAnalysisText = '';
        _analysisResult = null;
        _analysisParseError = false;
        _currentRecordId = null;
        _statusMessage = '';
        _isProcessing = false;
        _chunkPhase = '';
      });
    } catch (e) {
      logger.e('Failed to pick audio file: $e');
      if (mounted) {
        ToastHelper.showError(context, 'Failed to select file: $e');
      }
    }
  }

  /// Unified pipeline: convert → transcribe (background) → analyze → merge.
  Future<void> _processAudio() async {
    if (_selectedFilePath == null) return;

    if (!_settings.isWhisperConfigured) {
      ToastHelper.showError(
          context, 'Please configure the Whisper model first.');
      widget.onNavigateToModels?.call();
      return;
    }

    if (!_settings.isLlmConfigured) {
      ToastHelper.showError(context, 'Please configure the LLM model first.');
      widget.onNavigateToSettings?.call();
      return;
    }

    final rubric = _selectedRubric;
    if (rubric == null) {
      ToastHelper.showWarning(context, 'Please select a rubric first.');
      _showRubricPicker();
      return;
    }

    // Check if the whisper model is downloaded (only for Whisper providers)
    if (_settings.transcriptionProvider == 'whisper') {
      final isDownloaded = await ModelDownloadService.isModelDownloaded(
          _settings.whisperModelSize);
      if (!isDownloaded) {
        if (mounted) {
          ToastHelper.showError(context,
              'Whisper ${_settings.whisperModelSize} model not downloaded. Go to Models tab to download it.');
          widget.onNavigateToModels?.call();
        }
        return;
      }
    } else if (_settings.transcriptionProvider == 'whisper_kit') {
      final isDownloaded = await WhisperKitService.isModelDownloaded(
          _settings.whisperModelSize);
      if (!isDownloaded) {
        if (mounted) {
          ToastHelper.showError(context,
              'Whisper.cpp ${_settings.whisperModelSize} model not downloaded. Go to Models tab to download it.');
          widget.onNavigateToModels?.call();
        }
        return;
      }
    }

    setState(() {
      _isProcessing = true;
      _transcriptionText = '';
      _partialTranscriptionText = '';
      _transcriptSegments = [];
      _rawAnalysisText = '';
      _analysisResult = null;
      _analysisParseError = false;
      _currentRecordId = null;
      _statusMessage = 'Converting audio...';
      _chunkPhase = 'Converting...';
      _totalChunks = 0;
      _completedPhases = 0;
      _segmentFraction = 0.0;
      _analysisCallsCompleted = 0;
      _observations = [];
    });

    _pipelineService?.dispose();
    _pipelineService = ChunkedPipelineService(llmService: _llmService);

    _pipelineSubscription?.cancel();
    _pipelineSubscription = _pipelineService!
        .process(
      audioFilePath: _selectedFilePath!,
      rubric: rubric,
      settings: _settings,
    )
        .listen(
      (event) {
        if (!mounted) return;
        switch (event) {
          case PipelineStarted():
            setState(() {
              _totalChunks = event.totalChunks;
              _chunkPhase = 'Starting transcription...';
              _statusMessage = '';
            });

          case ChunkTranscriptionStarted():
            final chunkLabel = _totalChunks > 1
                ? 'Transcribing chunk ${event.chunkIndex + 1} of $_totalChunks...'
                : 'Transcribing...';
            setState(() {
              _chunkPhase = chunkLabel;
            });

          case ChunkTranscriptionProgress():
            setState(() {
              _segmentFraction = event.totalSegments > 0
                  ? event.completedSegments / event.totalSegments
                  : 0.0;
              // Update phase label with segment detail
              if (_totalChunks > 1) {
                _chunkPhase =
                    'Transcribing chunk ${event.chunkIndex + 1} of $_totalChunks '
                    '(segment ${event.completedSegments}/${event.totalSegments})...';
              } else {
                _chunkPhase =
                    'Transcribing segment ${event.completedSegments} of ${event.totalSegments}...';
              }
            });

          case ChunkTranscriptionPartialText():
            setState(() {
              _partialTranscriptionText = event.text;
            });

          case ChunkTranscriptionCompleted():
            setState(() {
              _transcriptionText = event.cumulativeText;
              _partialTranscriptionText = '';
              if (event.chunkText.trim().isNotEmpty) {
                _transcriptSegments = [..._transcriptSegments, event.chunkText];
              }
              _completedPhases++;
              _segmentFraction = 0.0; // reset for next phase
            });

          case PulseAnalysisResult():
            logger.i('UI: PulseAnalysisResult received — '
                '${event.sentiment}, ${event.topic}, ${event.quality}');
            setState(() {
              _pulseSentiment = event.sentiment;
              _pulseTopic = event.topic;
              _pulseQuality = event.quality;
            });

          case SegmentObservation():
            setState(() {
              _observations = [..._observations, event.observation];
            });

          case ChunkAnalysisStarted():
            final chunkLabel = 'Analyzing segment ${event.chunkIndex + 1}...';
            setState(() {
              _chunkPhase = chunkLabel;
              // Clear raw text for this chunk's streaming tokens
              _rawAnalysisText = '';
              // Clear pulse — full analysis is starting
              _pulseSentiment = null;
              _pulseTopic = null;
              _pulseQuality = null;
            });

          case ChunkAnalysisToken():
            // Accumulate tokens silently (no live raw JSON display)
            _rawAnalysisText += event.token;

          case ChunkAnalysisCompleted():
            setState(() {
              _analysisResult = event.runningMergedResult;
              _rawAnalysisText = '';
              _analysisParseError = false;
              if (event.isIntermediate) {
                _analysisCallsCompleted++;
                _chunkPhase = 'Analyzing ($_analysisCallsCompleted/3)...';
              } else {
                _completedPhases++;
                _analysisCallsCompleted = 0;
              }
            });

          case PipelineCompleted():
            setState(() {
              _isProcessing = false;
              _transcriptionText = event.fullTranscription;
              _partialTranscriptionText = '';
              _statusMessage = '';
              _chunkPhase = '';
              if (event.finalMergedResult != null) {
                _analysisResult = event.finalMergedResult;
                _rawAnalysisText = '';
                _analysisParseError = false;
              }
            });
            if (mounted && event.fullTranscription.isEmpty) {
              ToastHelper.showWarning(
                  context, 'No speech detected in the audio file.');
            }

          case PipelineError():
            logger.e('Pipeline error: ${event.message}');
            // Non-fatal retry messages (e.g. AICore busy) — show warning, keep processing.
            if (event.message.contains('retrying')) {
              if (mounted) {
                ToastHelper.showWarning(context, event.message);
              }
            } else {
              setState(() {
                _isProcessing = false;
                _statusMessage = '';
                _chunkPhase = '';
              });
              if (mounted) {
                ToastHelper.showError(
                    context, 'Processing failed: ${event.message}');
              }
            }
        }
      },
      onError: (e) {
        logger.e('Pipeline stream error: $e');
        if (mounted) {
          setState(() {
            _isProcessing = false;
            _statusMessage = '';
            _chunkPhase = '';
          });
          ToastHelper.showError(context, 'Processing failed: $e');
        }
      },
    );
  }

  void _cancelProcessing() {
    _pipelineService?.cancel();
  }

  void _stopAndAnalyze() {
    _pipelineService?.stopTranscriptionAndAnalyze();
  }

  /// Standalone analysis for records loaded from history.
  Future<void> _analyze() async {
    if (_transcriptionText.isEmpty) return;

    if (!_settings.isLlmConfigured) {
      ToastHelper.showError(context, 'Please configure the LLM model first.');
      widget.onNavigateToModels?.call();
      return;
    }

    final rubric = _selectedRubric;
    if (rubric == null) return;

    try {
      // Load model if needed
      final needsReload = !_llmService.isModelLoaded ||
          (_settings.llmProvider != 'on_device' &&
              _llmService.loadedModelPath != _settings.llmModelPath) ||
          _llmService.activeProvider != _settings.llmProvider;
      if (needsReload) {
        setState(() => _statusMessage = 'Loading LLM model...');
        await _llmService.loadModel(
          modelPath: _settings.llmModelPath,
          preferredBackend: _settings.preferredBackend,
          llmProvider: _settings.llmProvider,
          modelType: _settings.llmModelType,
        );
      }

      setState(() {
        _isAnalyzing = true;
        _rawAnalysisText = '';
        _analysisResult = null;
        _analysisParseError = false;
        _statusMessage = 'Analyzing...';
      });

      await for (final token in _llmService.analyze(
        _transcriptionText,
        rubric: rubric,
        temperature: _settings.temperature,
        maxTokens: _settings.maxTokens,
      )) {
        if (!mounted) break;
        // Accumulate tokens silently (no live raw JSON display)
        _rawAnalysisText += token;
        // Try progressive parsing — show AnalysisResultCard as soon as valid
        final progressive = AnalysisResult.tryParse(_rawAnalysisText);
        if (progressive != null) {
          setState(() {
            _analysisResult = progressive;
            _analysisParseError = false;
          });
        }
      }

      // Try to parse the completed analysis
      final parsed = AnalysisResult.tryParse(_rawAnalysisText);
      setState(() {
        _isAnalyzing = false;
        _statusMessage = '';
        if (parsed != null) {
          _analysisResult = parsed;
          _analysisParseError = false;
        } else {
          _analysisParseError = true;
        }
      });
    } catch (e) {
      logger.e('Analysis failed: $e');
      setState(() {
        _isAnalyzing = false;
        _statusMessage = '';
      });
      if (mounted) {
        ToastHelper.showError(context, 'Analysis failed: $e');
      }
    }
  }

  Future<void> _saveToHistory() async {
    if (_transcriptionText.isEmpty || _selectedFileName == null) return;

    try {
      // Build analysis JSON string if we have a parsed result
      String? analysisJson;
      if (_analysisResult != null) {
        analysisJson = jsonEncode(_analysisResult!.toJson());
      }

      // Build summary from analysis for backward compat
      final summaryText = _analysisResult?.summary ??
          (_rawAnalysisText.isNotEmpty ? _rawAnalysisText : null);

      if (_currentRecordId != null) {
        // Update existing record
        if (summaryText != null && summaryText.isNotEmpty) {
          await _historyService.updateSummary(_currentRecordId!, summaryText);
        }
        if (analysisJson != null) {
          await _historyService.updateAnalysis(
              _currentRecordId!, analysisJson);
        }
      } else {
        final record = await _historyService.saveTranscription(
          audioFileName: _selectedFileName!,
          audioFilePath: _selectedFilePath,
          transcriptionText: _transcriptionText,
          summaryText: summaryText,
          analysisJson: analysisJson,
        );
        _currentRecordId = record.id;
      }

      _drawerKey.currentState?.loadRecords();

      if (mounted) {
        ToastHelper.showSuccess(context, 'Saved to history');
      }
    } catch (e) {
      logger.e('Failed to save: $e');
      if (mounted) {
        ToastHelper.showError(context, 'Failed to save: $e');
      }
    }
  }

  void loadRecord(TranscriptionRecord record) {
    setState(() {
      _selectedFileName = record.audioFileName;
      _selectedFilePath = record.audioFilePath;
      _transcriptionText = record.transcriptionText;
      _currentRecordId = record.id;
      _statusMessage = '';
      _isProcessing = false;
      _chunkPhase = '';

      // Check for analysis first, then fallback to summary
      if (record.hasAnalysis) {
        _analysisResult = record.analysisResult;
        _rawAnalysisText = record.analysisJson!;
        _analysisParseError = _analysisResult == null;
      } else {
        _rawAnalysisText = record.summaryText ?? '';
        _analysisResult = null;
        _analysisParseError = false;
      }
    });
  }

  Future<void> _clearAll() async {
    await _historyService.clearAll();
    _drawerKey.currentState?.loadRecords();
    if (mounted) {
      ToastHelper.showSuccess(context, 'History cleared');
    }
  }

  void _newTranscription() {
    _pipelineSubscription?.cancel();
    _pipelineService?.dispose();
    _pipelineService = null;
    setState(() {
      _selectedFilePath = null;
      _selectedFileName = null;
      _transcriptionText = '';
      _transcriptSegments = [];
      _rawAnalysisText = '';
      _analysisResult = null;
      _analysisParseError = false;
      _currentRecordId = null;
      _statusMessage = '';
      _isProcessing = false;
      _isAnalyzing = false;
      _chunkPhase = '';
      _pulseSentiment = null;
      _pulseTopic = null;
      _pulseQuality = null;
      _observations = [];
    });
  }

  void _showRubricPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _buildRubricPickerSheet(),
    );
  }

  Widget _buildRubricPickerSheet() {
    return Container(
      decoration: BoxDecoration(
        color: BurjColors.deepNavy.withOpacity(0.95),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(color: Colors.white.withOpacity(0.1)),
          left: BorderSide(color: Colors.white.withOpacity(0.1)),
          right: BorderSide(color: Colors.white.withOpacity(0.1)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select Rubric',
              style: BurjTypography.title,
            ),
            const SizedBox(height: 16),
            ..._rubrics.map((rubric) => ListTile(
                  leading: Icon(
                    rubric.id == _selectedRubric?.id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: BurjColors.accentCyan,
                  ),
                  title: Text(
                    rubric.name,
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    '${rubric.criteria.length} criteria',
                    style: TextStyle(color: BurjColors.textHint),
                  ),
                  onTap: () {
                    setState(() => _selectedRubric = rubric);
                    _rubricService.setSelectedRubricId(rubric.id);
                    Navigator.pop(context);
                    ToastHelper.showSuccess(context, 'Rubric: ${rubric.name}');
                  },
                )),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      // Hide the app bar during processing — LiveAnalysisPanel has its own header.
      appBar: _isProcessing
          ? null
          : GlassAppBar(
              title: 'Transcribe',
              actions: [
                if (_transcriptionText.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.add, color: Colors.white),
                    onPressed: _newTranscription,
                    tooltip: 'New Transcription',
                  ),
              ],
            ),
      drawer: TranscriptionHistoryDrawer(
        key: _drawerKey,
        historyService: _historyService,
        onRecordSelected: loadRecord,
        onClearAll: _clearAll,
      ),
      body: _isProcessing ? _buildProcessingBody() : _buildIdleBody(),
    );
  }

  /// Split-panel layout shown during pipeline processing.
  Widget _buildProcessingBody() {
    final progress = _totalChunks > 0
        ? ((_completedPhases + _segmentFraction) / (_totalChunks * 2))
            .clamp(0.0, 1.0)
        : 0.0;

    return LiveAnalysisPanel(
      fileName: _selectedFileName,
      phase: _chunkPhase.isNotEmpty ? _chunkPhase : _statusMessage,
      progress: progress,
      transcriptSegments: _transcriptSegments,
      partialText: _partialTranscriptionText,
      pulseSentiment: _pulseSentiment,
      pulseTopic: _pulseTopic,
      pulseQuality: _pulseQuality,
      observations: _observations,
      analysisResult: _analysisResult,
      onCancel: _cancelProcessing,
      onStopAndAnalyze:
          (_chunkPhase.contains('Transcribing') || _chunkPhase.contains('Analyzing'))
              ? _stopAndAnalyze
              : null,
    );
  }

  /// Stacked card layout shown when idle (file selection, results, history).
  Widget _buildIdleBody() {
    return SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + kToolbarHeight + 16,
        left: 16,
        right: 16,
        bottom: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Readiness banner
          _buildReadinessBanner(),

          // File Selection Card
          _buildFileSelectionCard(),
          const SizedBox(height: 16),

          // Status indicator (standalone analysis)
          if (_statusMessage.isNotEmpty) ...[
            _buildStatusCard(),
            const SizedBox(height: 16),
          ],

          // Transcription Card
          if (_transcriptionText.isNotEmpty) ...[
            _buildTranscriptionCard(),
            const SizedBox(height: 16),
          ],

          // Analysis Card
          if (_transcriptionText.isNotEmpty) ...[
            _buildAnalysisCard(),
            const SizedBox(height: 16),
          ],

          // Save button
          if (_transcriptionText.isNotEmpty) _buildSaveButton(),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildReadinessBanner() {
    final issues = <_ReadinessIssue>[];

    if (!_settings.isWhisperConfigured) {
      issues.add(_ReadinessIssue(
        icon: Icons.mic_off,
        text: 'Whisper model not configured',
        action: 'Set up in Settings',
        onTap: widget.onNavigateToModels,
      ));
    }

    if (!_settings.isLlmConfigured) {
      issues.add(_ReadinessIssue(
        icon: Icons.psychology_outlined,
        text: 'LLM model not configured',
        action: 'Set up in Settings',
        onTap: widget.onNavigateToModels,
      ));
    }

    if (_selectedRubric == null) {
      issues.add(_ReadinessIssue(
        icon: Icons.rule,
        text: 'No rubric selected',
        action: 'Select a rubric',
        onTap: _showRubricPicker,
      ));
    }

    if (issues.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        borderColor: BurjColors.warning.withOpacity(0.4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: issues.map((issue) {
            return GestureDetector(
              onTap: issue.onTap != null ? () => issue.onTap!() : null,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(issue.icon, color: BurjColors.warning, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        issue.text,
                        style: BurjTypography.caption.copyWith(
                          color: BurjColors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      issue.action,
                      style: BurjTypography.small.copyWith(
                        color: BurjColors.accentCyan,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right,
                        color: BurjColors.accentCyan, size: 16),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildFileSelectionCard() {
    final isBusy = _isProcessing || _isAnalyzing;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.audio_file, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text(
                'Audio File',
                style: BurjTypography.title,
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (_selectedFileName != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: BurjColors.glassFillNested,
                borderRadius: BorderRadius.circular(BurjRadius.nested),
                border: Border.all(color: Colors.white.withOpacity(0.06)),
              ),
              child: Row(
                children: [
                  Icon(Icons.music_note,
                      color: BurjColors.accentCyan, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _selectedFileName!,
                      style: BurjTypography.body.copyWith(color: Colors.white),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Rubric picker chip (shown when file is selected, before processing)
          if (_selectedFileName != null &&
              _transcriptionText.isEmpty &&
              !isBusy) ...[
            GestureDetector(
              onTap: _showRubricPicker,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: BurjColors.glassFillNested,
                  borderRadius: BorderRadius.circular(BurjRadius.chip),
                  border: Border.all(
                    color: BurjColors.accentCyan.withOpacity(0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.rule, color: BurjColors.accentCyan, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      _selectedRubric?.name ?? 'Select Rubric',
                      style: BurjTypography.caption.copyWith(
                        color: BurjColors.accentCyan,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_drop_down,
                        color: BurjColors.accentCyan, size: 18),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          Row(
            children: [
              Expanded(
                child: GradientButton(
                  onPressed: isBusy ? null : _pickAudioFile,
                  icon: const Icon(Icons.folder_open),
                  label: Text(
                      _selectedFileName == null ? 'Pick Audio File' : 'Change File'),
                ),
              ),
              if (_selectedFileName != null &&
                  _transcriptionText.isEmpty &&
                  !isBusy) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: GradientButton(
                    onPressed: _processAudio,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Process'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard() {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      borderColor: BurjColors.accentCyan.withOpacity(0.2),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(BurjColors.accentCyan),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              _statusMessage,
              style: BurjTypography.body.copyWith(
                color: BurjColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTranscriptionCard() {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.text_snippet, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Transcription',
                  style: BurjTypography.title,
                ),
              ),
              if (_transcriptionText.isNotEmpty)
                IconButton(
                  icon: Icon(Icons.copy, color: BurjColors.textHint, size: 20),
                  onPressed: () {
                    Clipboard.setData(
                        ClipboardData(text: _transcriptionText));
                    ToastHelper.showSuccess(context, 'Copied to clipboard');
                  },
                  tooltip: 'Copy',
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (_transcriptionText.isNotEmpty ||
              _partialTranscriptionText.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 300),
              child: SingleChildScrollView(
                child: RichText(
                  text: TextSpan(
                    children: [
                      if (_transcriptionText.isNotEmpty)
                        TextSpan(
                          text: _transcriptionText,
                          style: BurjTypography.body.copyWith(
                            color: BurjColors.textPrimary,
                          ),
                        ),
                      if (_partialTranscriptionText.isNotEmpty) ...[
                        if (_transcriptionText.isNotEmpty)
                          TextSpan(
                            text: ' ',
                            style: BurjTypography.body,
                          ),
                        TextSpan(
                          text: _partialTranscriptionText,
                          style: BurjTypography.body.copyWith(
                            color: BurjColors.textHint,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else
            Text(
              _isProcessing ? 'Processing...' : 'Transcribing...',
              style: BurjTypography.body.copyWith(
                color: BurjColors.textHint,
                fontStyle: FontStyle.italic,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAnalysisCard() {
    // If we have a parsed analysis result, show the structured card
    if (_analysisResult != null) {
      return AnalysisResultCard(
        analysis: _analysisResult!,
        rubric: _selectedRubric,
      );
    }

    // If analysis is streaming (standalone or pipeline), show a spinner card
    final isStreamingAnalysis = _isAnalyzing ||
        (_isProcessing &&
            (_rawAnalysisText.isNotEmpty || _chunkPhase.contains('Analyzing')));
    if (isStreamingAnalysis) {
      return GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.analytics, color: Colors.white, size: 24),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Analysis',
                    style: BurjTypography.title,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(BurjColors.accentCyan),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Generating analysis...',
                  style: BurjTypography.body.copyWith(
                    color: BurjColors.textHint,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Parse error — show raw text as fallback
    if (_analysisParseError && _rawAnalysisText.isNotEmpty) {
      return GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.analytics, color: Colors.white, size: 24),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Analysis',
                    style: BurjTypography.title,
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.copy, color: BurjColors.textHint, size: 20),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _rawAnalysisText));
                    ToastHelper.showSuccess(context, 'Copied to clipboard');
                  },
                  tooltip: 'Copy',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: BurjColors.warning.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: BurjColors.warning.withOpacity(0.2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.warning_amber, color: BurjColors.warning, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Could not parse structured analysis',
                    style: TextStyle(
                      color: BurjColors.warning,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              _rawAnalysisText,
              style: BurjTypography.body.copyWith(
                color: BurjColors.textPrimary,
              ),
            ),
          ],
        ),
      );
    }

    // No analysis yet — show the analyze button with rubric picker
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.analytics, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text(
                'Analysis',
                style: BurjTypography.title,
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Rubric picker chip
          GestureDetector(
            onTap: _showRubricPicker,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: BurjColors.glassFillNested,
                borderRadius: BorderRadius.circular(BurjRadius.chip),
                border: Border.all(
                  color: BurjColors.accentCyan.withOpacity(0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.rule, color: BurjColors.accentCyan, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    _selectedRubric?.name ?? 'Select Rubric',
                    style: BurjTypography.caption.copyWith(
                      color: BurjColors.accentCyan,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_drop_down,
                      color: BurjColors.accentCyan, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: GradientButton(
              onPressed: _analyze,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Analyze'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return GradientButton.outlined(
      onPressed: _saveToHistory,
      icon: const Icon(Icons.save),
      label: Text(
          _currentRecordId != null ? 'Update in History' : 'Save to History'),
      padding: const EdgeInsets.symmetric(vertical: 14),
    );
  }
}

class _ReadinessIssue {
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback? onTap;

  const _ReadinessIssue({
    required this.icon,
    required this.text,
    required this.action,
    this.onTap,
  });
}
