import 'package:flutter/material.dart';

class GradientProgressBar extends StatelessWidget {
  final double value;
  final double height;
  final double borderRadius;

  const GradientProgressBar({
    super.key,
    required this.value,
    this.height = 6,
    this.borderRadius = 6,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            // Track
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
              ),
            ),
            // Filled portion
            FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              child: Container(
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
