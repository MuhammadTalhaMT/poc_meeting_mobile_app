import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/glass_card.dart';

/// Live pulse analysis card shown during ML Kit transcription.
/// Displays sentiment, topic, and quality from lightweight Gemini Nano calls.
class PulseCard extends StatelessWidget {
  final String sentiment;
  final String topic;
  final int quality;

  const PulseCard({
    super.key,
    required this.sentiment,
    required this.topic,
    required this.quality,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      borderColor: _sentimentColor.withOpacity(0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              PulsingDot(color: _sentimentColor),
              const SizedBox(width: 10),
              Text(
                'Live Pulse',
                style: BurjTypography.subtitle.copyWith(
                  color: BurjColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Sentiment + Topic row
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              // Sentiment badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _sentimentColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(BurjRadius.chip),
                  border: Border.all(
                    color: _sentimentColor.withOpacity(0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_sentimentIcon, color: _sentimentColor, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      sentiment,
                      style: BurjTypography.caption.copyWith(
                        color: _sentimentColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              // Topic chip
              if (topic.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: BurjColors.glassFillNested,
                    borderRadius: BorderRadius.circular(BurjRadius.chip),
                    border:
                        Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Text(
                    topic,
                    style: BurjTypography.caption.copyWith(
                      color: BurjColors.textSecondary,
                    ),
                  ),
                ),

              // Quality circle
              _QualityCircle(quality: quality),
            ],
          ),
        ],
      ),
    );
  }

  Color get _sentimentColor {
    switch (sentiment.toLowerCase()) {
      case 'positive':
        return BurjColors.success;
      case 'negative':
        return BurjColors.error;
      default:
        return BurjColors.info;
    }
  }

  IconData get _sentimentIcon {
    switch (sentiment.toLowerCase()) {
      case 'positive':
        return Icons.sentiment_satisfied_alt;
      case 'negative':
        return Icons.sentiment_dissatisfied;
      default:
        return Icons.sentiment_neutral;
    }
  }
}

/// Small circular quality indicator (1-10).
class _QualityCircle extends StatelessWidget {
  final int quality;
  const _QualityCircle({required this.quality});

  @override
  Widget build(BuildContext context) {
    final fraction = quality.clamp(1, 10) / 10.0;
    final color = Color.lerp(BurjColors.error, BurjColors.success, fraction)!;

    return SizedBox(
      width: 30,
      height: 30,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: fraction,
            strokeWidth: 2.5,
            backgroundColor: Colors.white.withOpacity(0.08),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
          Text(
            '$quality',
            style: BurjTypography.small.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// A pulsing dot that fades between 0.3 and 1.0 opacity, 1200ms cycle.
class PulsingDot extends StatefulWidget {
  final Color color;
  final double size;

  const PulsingDot({
    super.key,
    required this.color,
    this.size = 8,
  });

  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
