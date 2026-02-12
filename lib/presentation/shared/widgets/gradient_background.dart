import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';

class GradientBackground extends StatelessWidget {
  final Widget child;

  const GradientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: BurjColors.deepNavy,
      child: child,
    );
  }
}
