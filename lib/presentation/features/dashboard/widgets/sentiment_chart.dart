import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';

class SentimentChart extends StatelessWidget {
  final Map<String, int> sentimentCounts;

  const SentimentChart({super.key, required this.sentimentCounts});

  static const _colorMap = <String, Color>{
    'positive': BurjColors.success,
    'neutral': Color(0xFF90A4AE),
    'negative': BurjColors.error,
  };

  static const _iconMap = <String, IconData>{
    'positive': Icons.sentiment_satisfied_alt,
    'neutral': Icons.sentiment_neutral,
    'negative': Icons.sentiment_dissatisfied,
  };

  @override
  Widget build(BuildContext context) {
    final total =
        sentimentCounts.values.fold<int>(0, (sum, v) => sum + v);
    if (total == 0) return const SizedBox.shrink();

    // Ordered: positive, neutral, negative
    final order = ['positive', 'neutral', 'negative'];
    final sections = <PieChartSectionData>[];

    for (final key in order) {
      final count = sentimentCounts[key] ?? 0;
      if (count == 0) continue;
      final pct = (count / total * 100);
      final color = _colorMap[key] ?? BurjColors.textHint;

      sections.add(PieChartSectionData(
        value: count.toDouble(),
        color: color,
        radius: 24,
        title: '${pct.round()}%',
        titleStyle: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        titlePositionPercentageOffset: 1.8,
      ));
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.donut_small, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text('Sentiment', style: BurjTypography.title),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 100,
                height: 100,
                child: PieChart(
                  PieChartData(
                    sections: sections,
                    centerSpaceRadius: 22,
                    sectionsSpace: 2,
                    startDegreeOffset: -90,
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: order
                      .where((k) => (sentimentCounts[k] ?? 0) > 0)
                      .map((key) => _buildLegendRow(
                            key,
                            sentimentCounts[key]!,
                            total,
                          ))
                      .toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendRow(String key, int count, int total) {
    final color = _colorMap[key] ?? BurjColors.textHint;
    final icon = _iconMap[key] ?? Icons.circle;
    final label = '${key[0].toUpperCase()}${key.substring(1)}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: BurjTypography.caption.copyWith(
                color: BurjColors.textPrimary,
              ),
            ),
          ),
          Text(
            '$count',
            style: BurjTypography.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
