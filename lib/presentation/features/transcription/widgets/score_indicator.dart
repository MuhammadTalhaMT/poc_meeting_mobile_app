import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';

/// Small reusable circular score widget with glass effect.
/// Score 0-10, color-coded: green (8-10), amber (5-7), red (1-4).
class ScoreIndicator extends StatelessWidget {
  final double score;
  final double size;

  const ScoreIndicator({
    super.key,
    required this.score,
    this.size = 36,
  });

  Color get _color {
    if (score >= 8) return BurjColors.success;
    if (score >= 5) return BurjColors.warning;
    return BurjColors.error;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: _color.withOpacity(0.25),
            blurRadius: 12,
            spreadRadius: 1,
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _color.withOpacity(0.15),
              border: Border.all(color: _color, width: 2),
            ),
            alignment: Alignment.center,
            child: Text(
              score.toStringAsFixed(1),
              style: TextStyle(
                color: _color,
                fontSize: size * 0.34,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
