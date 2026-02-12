import 'package:flutter/material.dart';
import 'package:burj/presentation/features/dashboard/screens/dashboard_screen.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';

class StatsSummary extends StatelessWidget {
  final DashboardStats stats;

  const StatsSummary({super.key, required this.stats});

  String _formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) return '${minutes}m';
    return '${totalSeconds}s';
  }

  Color _scoreColor(double score) {
    if (score >= 8) return BurjColors.success;
    if (score >= 5) return BurjColors.warning;
    if (score > 0) return BurjColors.error;
    return BurjColors.textHint;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.headset,
                iconColor: BurjColors.accentCyan,
                label: 'Total Sessions',
                value: stats.totalSessions.toString(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                icon: Icons.analytics,
                iconColor: BurjColors.accentViolet,
                label: 'Analyzed',
                value: stats.analyzedSessions > 0
                    ? '${stats.analyzedSessions}/${stats.totalSessions}'
                    : '0',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.trending_up,
                iconColor: _scoreColor(stats.averageScore),
                label: 'Avg Score',
                value: stats.analyzedSessions > 0
                    ? stats.averageScore.toStringAsFixed(1)
                    : '—',
                subtitle: stats.analyzedSessions > 0
                    ? _scoreLabel(stats.averageScore)
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                icon: Icons.emoji_events,
                iconColor: BurjColors.success,
                label: 'Best Score',
                value: stats.bestScore > 0
                    ? stats.bestScore.toStringAsFixed(1)
                    : '—',
                subtitle: stats.bestScore > 0
                    ? _scoreLabel(stats.bestScore)
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.timer,
                iconColor: Colors.white,
                label: 'Audio Time',
                value: stats.totalAudioSeconds > 0
                    ? _formatDuration(stats.totalAudioSeconds)
                    : '—',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                icon: Icons.category,
                iconColor: BurjColors.warning,
                label: 'Criteria Tracked',
                value: stats.criterionAverages.isNotEmpty
                    ? stats.criterionAverages.length.toString()
                    : '—',
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _scoreLabel(double score) {
    if (score >= 9) return 'Excellent';
    if (score >= 8) return 'Great';
    if (score >= 6) return 'Good';
    if (score >= 5) return 'Fair';
    return 'Needs work';
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String? subtitle;

  const _StatTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        value,
                        style: BurjTypography.title.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        subtitle!,
                        style: BurjTypography.small.copyWith(
                          color: iconColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: BurjTypography.small.copyWith(
                    color: BurjColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
