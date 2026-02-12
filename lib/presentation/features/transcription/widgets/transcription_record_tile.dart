import 'package:flutter/material.dart';
import 'package:burj/domain/entities/transcription_record.dart';
import 'package:burj/presentation/features/transcription/widgets/score_indicator.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';

class TranscriptionRecordTile extends StatelessWidget {
  final TranscriptionRecord record;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const TranscriptionRecordTile({
    super.key,
    required this.record,
    this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final dateStr = _formatDate(record.createdAt);
    final hasSummary = record.summaryText != null && record.summaryText!.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Dismissible(
        key: Key(record.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: BurjColors.error.withOpacity(0.3),
            borderRadius: BorderRadius.circular(BurjRadius.nested),
          ),
          child: const Icon(Icons.delete, color: Colors.white),
        ),
        onDismissed: (_) => onDelete?.call(),
        child: GestureDetector(
          onTap: onTap,
          child: GlassCard(
            padding: const EdgeInsets.all(14),
            borderRadius: BurjRadius.nested,
            blurSigma: BurjBlur.nested,
            fillColor: BurjColors.glassFillNested,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.audio_file,
                      color: BurjColors.accentCyan,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        record.audioFileName,
                        style: BurjTypography.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    _buildBadge(hasSummary),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  record.transcriptionPreview,
                  style: BurjTypography.caption.copyWith(
                    color: BurjColors.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      dateStr,
                      style: BurjTypography.small.copyWith(
                        color: BurjColors.textHint,
                      ),
                    ),
                    if (record.audioDurationSeconds != null) ...[
                      const SizedBox(width: 8),
                      Icon(Icons.timer_outlined,
                          color: BurjColors.textHint, size: 12),
                      const SizedBox(width: 3),
                      Text(
                        _formatDuration(record.audioDurationSeconds!),
                        style: BurjTypography.small.copyWith(
                          color: BurjColors.textHint,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBadge(bool hasSummary) {
    // Show score indicator for analyzed records
    if (record.hasAnalysis) {
      final score = record.quickScore;
      if (score != null && score > 0) {
        return ScoreIndicator(score: score, size: 36);
      }
    }

    // Show "Summarized" badge for legacy summarized records
    if (hasSummary) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: BurjColors.accentCyan.withOpacity(0.15),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'Summarized',
          style: BurjTypography.small.copyWith(
            color: BurjColors.accentCyan,
            fontWeight: FontWeight.bold,
            fontSize: 10,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }
}
