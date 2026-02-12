import 'package:flutter/material.dart';
import 'package:burj/presentation/features/dashboard/screens/dashboard_screen.dart';
import 'package:burj/presentation/shared/app_theme.dart';

class ScoreTrendChart extends StatelessWidget {
  final List<ScoreDataPoint> dataPoints;

  const ScoreTrendChart({super.key, required this.dataPoints});

  @override
  Widget build(BuildContext context) {
    final points = dataPoints.length > 7
        ? dataPoints.sublist(dataPoints.length - 7)
        : dataPoints;
    if (points.isEmpty) return const SizedBox.shrink();

    const maxScore = 10.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Text(
              'Score Trend',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: BurjColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Last ${points.length} Sessions',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: BurjColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          height: 160,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: BurjColors.surface.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: BurjColors.surfaceBorder),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (int i = 0; i < points.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: _buildBar(points[i].score, maxScore),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBar(double score, double maxScore) {
    final fraction = (score / maxScore).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final barHeight =
            (constraints.maxHeight * fraction).clamp(4.0, constraints.maxHeight);

        return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              height: barHeight,
              decoration: BoxDecoration(
                color: BurjColors.primary.withValues(alpha: 0.2),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(3)),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: BurjColors.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
