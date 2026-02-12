import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';

class CriterionAverages extends StatelessWidget {
  final Map<String, double> averages;

  const CriterionAverages({super.key, required this.averages});

  @override
  Widget build(BuildContext context) {
    if (averages.isEmpty) return const SizedBox.shrink();

    // Sort descending by score (strongest first)
    final sorted = averages.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text('Criterion Averages', style: BurjTypography.title),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: (sorted.length * 44.0).clamp(88, 320),
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: 10,
                minY: 0,
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) =>
                        BurjColors.deepNavy.withOpacity(0.9),
                    tooltipBorder: BorderSide(
                      color: BurjColors.accentCyan.withOpacity(0.3),
                    ),
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final name = sorted[group.x].key;
                      return BarTooltipItem(
                        '$name\n${rod.toY.toStringAsFixed(1)}',
                        TextStyle(
                          color: BurjColors.accentCyan,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawHorizontalLine: true,
                  drawVerticalLine: false,
                  horizontalInterval: 2,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: Colors.white.withOpacity(0.06),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 2,
                      getTitlesWidget: (value, meta) {
                        if (value % 2 != 0 || value < 0 || value > 10) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Text(
                            value.toInt().toString(),
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.35),
                              fontSize: 10,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= sorted.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _truncate(sorted[idx].key, 10),
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 9,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: List.generate(sorted.length, (i) {
                  final score = sorted[i].value;
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: score.clamp(0, 10),
                        width: sorted.length <= 4 ? 28 : 18,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                        color: _barColor(score),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: 10,
                          color: Colors.white.withOpacity(0.04),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          // Legend row
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legendDot(BurjColors.success, 'Great (8+)'),
              const SizedBox(width: 16),
              _legendDot(BurjColors.warning, 'OK (5-7)'),
              const SizedBox(width: 16),
              _legendDot(BurjColors.error, 'Low (<5)'),
            ],
          ),
        ],
      ),
    );
  }

  Color _barColor(double score) {
    if (score >= 8) return BurjColors.success;
    if (score >= 5) return BurjColors.warning;
    return BurjColors.error;
  }

  String _truncate(String s, int max) {
    if (s.length <= max) return s;
    return '${s.substring(0, max - 1)}...';
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: BurjTypography.small.copyWith(
            color: BurjColors.textHint,
          ),
        ),
      ],
    );
  }
}
