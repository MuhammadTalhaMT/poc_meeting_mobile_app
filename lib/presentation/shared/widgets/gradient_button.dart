import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';

enum GradientButtonMode { filled, outlined }

class GradientButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget? icon;
  final Widget label;
  final GradientButtonMode mode;
  final EdgeInsetsGeometry? padding;

  const GradientButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.mode = GradientButtonMode.filled,
    this.padding,
  });

  const GradientButton.outlined({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.padding,
  }) : mode = GradientButtonMode.outlined;

  @override
  Widget build(BuildContext context) {
    final isDisabled = onPressed == null;

    if (mode == GradientButtonMode.outlined) {
      return _buildOutlined(isDisabled);
    }
    return _buildFilled(isDisabled);
  }

  Widget _buildFilled(bool isDisabled) {
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: isDisabled ? 0.4 : 1.0,
        child: Container(
          padding: padding ??
              const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
          decoration: BoxDecoration(
            color: isDisabled
                ? BurjColors.primary.withValues(alpha: 0.2)
                : BurjColors.primary,
            borderRadius: BorderRadius.circular(BurjRadius.button),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                IconTheme(
                  data: const IconThemeData(color: Colors.white, size: 18),
                  child: icon!,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: DefaultTextStyle(
                  style: BurjTypography.subtitle.copyWith(color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  child: label,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOutlined(bool isDisabled) {
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: isDisabled ? 0.4 : 1.0,
        child: Container(
          padding: padding ??
              const EdgeInsets.symmetric(vertical: 12, horizontal: 24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(BurjRadius.button),
            border: Border.all(
              color: isDisabled
                  ? BurjColors.surfaceBorder
                  : BurjColors.primary.withValues(alpha: 0.5),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                IconTheme(
                  data: IconThemeData(
                    color: isDisabled ? BurjColors.textHint : BurjColors.primary,
                    size: 18,
                  ),
                  child: icon!,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: DefaultTextStyle(
                  style: BurjTypography.subtitle.copyWith(
                    color: isDisabled ? BurjColors.textHint : BurjColors.primary,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  child: label,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
