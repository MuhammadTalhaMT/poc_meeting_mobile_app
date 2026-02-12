import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';

class TopicDistribution extends StatelessWidget {
  final Map<String, int> topicCounts;

  const TopicDistribution({
    super.key,
    required this.topicCounts,
  });

  @override
  Widget build(BuildContext context) {
    if (topicCounts.isEmpty) return const SizedBox.shrink();

    final sorted = topicCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(4).toList();
    final total = topicCounts.values.fold<int>(0, (s, v) => s + v);
    if (total == 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: BurjColors.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BurjColors.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < top.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            _buildTopicRow(top[i].key, top[i].value, total, i),
          ],
        ],
      ),
    );
  }

  Widget _buildTopicRow(String name, int count, int total, int index) {
    final pct = (count / total * 100).round();
    // Fade opacity for lower-ranked topics
    final opacity = 1.0 - (index * 0.2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              name,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
            Text(
              '$pct%',
              style: TextStyle(
                fontSize: 14,
                color: BurjColors.textHint,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: BurjColors.surfaceBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: (pct / 100).clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: BurjColors.primary.withValues(alpha: opacity),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
