import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';
import 'package:burj/presentation/shared/widgets/gradient_progress_bar.dart';

/// Displays chunked pipeline progress with chunk info, progress bar, phase
/// indicator, and a cancel button.
class PipelineProgressCard extends StatelessWidget {
  final int currentChunkIndex;
  final int totalChunks;
  final double chunkStartSeconds;
  final double chunkEndSeconds;
  final String phase; // "Converting...", "Transcribing...", "Analyzing..."
  final double progress; // 0.0 to 1.0, computed by caller
  final VoidCallback? onCancel;
  final VoidCallback? onStopAndAnalyze;

  const PipelineProgressCard({
    super.key,
    required this.currentChunkIndex,
    required this.totalChunks,
    required this.chunkStartSeconds,
    required this.chunkEndSeconds,
    required this.phase,
    required this.progress,
    this.onCancel,
    this.onStopAndAnalyze,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      borderColor: BurjColors.accentCyan.withOpacity(0.2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: chunk info + cancel button
          Row(
            children: [
              const Icon(Icons.memory, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  totalChunks > 1
                      ? 'Chunk ${currentChunkIndex + 1} of $totalChunks '
                          '(${_formatTime(chunkStartSeconds)} - ${_formatTime(chunkEndSeconds)})'
                      : 'Processing audio...',
                  style: BurjTypography.subtitle,
                ),
              ),
              if (onStopAndAnalyze != null) ...[
                GestureDetector(
                  onTap: onStopAndAnalyze,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: BurjColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: BurjColors.primary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      'Stop & Analyze',
                      style: BurjTypography.caption.copyWith(
                        color: BurjColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (onCancel != null)
                GestureDetector(
                  onTap: onCancel,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: BurjColors.error.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: BurjColors.error.withOpacity(0.3),
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: BurjTypography.caption.copyWith(
                        color: BurjColors.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Progress bar
          GradientProgressBar(value: progress),

          const SizedBox(height: 10),

          // Phase indicator + percentage
          Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(BurjColors.accentCyan),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  phase,
                  style: BurjTypography.body.copyWith(
                    color: BurjColors.textSecondary,
                    fontSize: 13,
                    height: 1.0,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).toInt()}%',
                style: BurjTypography.caption.copyWith(
                  color: BurjColors.textHint,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _formatTime(double seconds) {
    final totalSecs = seconds.toInt();
    final h = totalSecs ~/ 3600;
    final m = (totalSecs % 3600) ~/ 60;
    final s = totalSecs % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:'
          '${m.toString().padLeft(2, '0')}:'
          '${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}
