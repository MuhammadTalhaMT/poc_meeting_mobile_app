import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_local_ai/flutter_local_ai.dart';
import 'package:burj/core/config/model_settings.dart';
import 'package:burj/domain/services/ml_kit_speech_service.dart';
import 'package:burj/domain/services/model_download_service.dart';
import 'package:burj/domain/services/whisper_kit_service.dart';
import 'package:burj/presentation/features/home/screens/home_screen.dart';
import 'package:burj/core/utils/logger.dart';
import 'package:burj/core/utils/app_assets.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/gradient_background.dart';
import 'package:burj/presentation/shared/widgets/gradient_progress_bar.dart';
import 'package:burj/presentation/shared/widgets/gradient_button.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';

class InitializationScreen extends StatefulWidget {
  const InitializationScreen({super.key});

  @override
  State<InitializationScreen> createState() => _InitializationScreenState();
}

class _InitializationScreenState extends State<InitializationScreen>
    with SingleTickerProviderStateMixin {
  String _status = 'Starting...';
  double _progress = 0.0;
  String? _errorMessage;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );
    _animationController.forward();
    _initialize();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      logger.i('Starting app initialization...');

      setState(() {
        _status = 'Checking models...';
        _progress = 0.2;
      });

      final settings = await ModelSettings.load();

      // Check if transcription is ready (provider-aware)
      final bool whisperReady;
      if (settings.transcriptionProvider == 'ml_kit') {
        whisperReady = await MlKitSpeechService().isAvailable(
          locale: settings.whisperLanguage,
        );
      } else if (settings.transcriptionProvider == 'whisper_kit') {
        whisperReady = settings.whisperModelSize.isNotEmpty &&
            await WhisperKitService.isModelDownloaded(
                settings.whisperModelSize);
      } else {
        whisperReady = settings.whisperModelSize.isNotEmpty &&
            await ModelDownloadService.isModelDownloaded(
                settings.whisperModelSize);
      }

      // Check if LLM model is ready (provider-aware)
      final bool llmReady;
      if (settings.llmProvider == 'on_device') {
        llmReady = await FlutterLocalAi().isAvailable();
      } else {
        llmReady = FlutterGemma.hasActiveModel();
      }

      setState(() {
        _status = 'Ready!';
        _progress = 1.0;
      });

      await Future.delayed(const Duration(milliseconds: 500));

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => HomeScreen(
              whisperReady: whisperReady,
              llmReady: llmReady,
            ),
          ),
        );
      }
    } catch (e) {
      logger.e('Initialization failed: $e');
      setState(() {
        _status = 'Initialization failed';
        _errorMessage = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: FadeTransition(
          opacity: _fadeAnimation,
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo
                    Image.asset(
                      AppAssets.logoLight,
                      height: 120,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return const Text(
                          'Transcribe',
                          style: TextStyle(
                            fontSize: 56,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 2,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),

                    // Tagline
                    Text(
                      'Audio Transcription & Summarization',
                      style: TextStyle(
                        fontSize: 16,
                        color: BurjColors.textSecondary,
                        letterSpacing: 1,
                      ),
                    ),

                    const SizedBox(height: 80),

                    // Progress Bar
                    SizedBox(
                      width: 300,
                      child: Column(
                        children: [
                          GradientProgressBar(
                            value: _progress,
                            height: 8,
                            borderRadius: 8,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _status,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: BurjColors.textSecondary,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Error Message
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 40),
                      GlassCard(
                        borderColor: BurjColors.error.withOpacity(0.5),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.error_outline,
                                    color: BurjColors.error, size: 24),
                                const SizedBox(width: 12),
                                const Text(
                                  'Initialization Failed',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: BurjColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 20),
                            GradientButton(
                              onPressed: () {
                                setState(() {
                                  _errorMessage = null;
                                  _progress = 0.0;
                                  _status = 'Retrying...';
                                });
                                _initialize();
                              },
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
