import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:burj/presentation/shared/app_theme.dart';

class GlassNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<GlassNavBarItem> items;

  const GlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    // items[0] = left, items[1] = center (mic), items[2] = right
    return SizedBox(
      height: 90 + MediaQuery.of(context).padding.bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Bar background
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipRRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(
                    sigmaX: BurjBlur.navBar, sigmaY: BurjBlur.navBar),
                child: Container(
                  decoration: BoxDecoration(
                    color: BurjColors.surface.withValues(alpha: 0.8),
                    border: Border(
                      top: BorderSide(
                        color: BurjColors.surfaceBorder,
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      height: 60,
                      child: Row(
                        children: [
                          // Left item
                          Expanded(
                            child: _buildNavItem(items[0], currentIndex == 0, 0),
                          ),
                          // Center spacer for floating button
                          const SizedBox(width: 72),
                          // Right item
                          Expanded(
                            child: _buildNavItem(
                                items[2], currentIndex == 2, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Floating center button
          Positioned(
            bottom: MediaQuery.of(context).padding.bottom + 24,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: () => onTap(1),
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: BurjColors.primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: BurjColors.primary.withValues(alpha: 0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                    border: Border.all(
                      color: BurjColors.deepNavy,
                      width: 4,
                    ),
                  ),
                  child: const Icon(Icons.mic, color: Colors.white, size: 28),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(GlassNavBarItem item, bool isSelected, int index) {
    return GestureDetector(
      onTap: () => onTap(index),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            item.icon,
            size: 24,
            color: isSelected ? BurjColors.primary : BurjColors.textHint,
          ),
          const SizedBox(height: 4),
          Text(
            item.label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? BurjColors.primary : BurjColors.textHint,
            ),
          ),
        ],
      ),
    );
  }
}

class GlassNavBarItem {
  final IconData icon;
  final String label;

  const GlassNavBarItem({required this.icon, required this.label});
}
