import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// LearnLock Progress Dots — simple row of circles for onboarding steps.
/// Active dots are filled accent yellow, inactive are pale line-colored.
class SegmentedProgress extends StatelessWidget {
  const SegmentedProgress({super.key, required this.segments, required this.filled, this.showLabels = false});

  final int segments;
  final int filled;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final line = isDark ? AppColors.lineDark : AppColors.lineStrong;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(segments, (i) {
        final done = i < filled;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          margin: EdgeInsets.only(right: i == segments - 1 ? 0 : 6),
          width: done ? 10 : 8,
          height: done ? 10 : 8,
          decoration: BoxDecoration(
            color: done ? AppColors.accent : line,
            shape: BoxShape.circle,
          ),
        );
      }),
    );
  }
}

/// Minimal dot rail (no numerals) — for tight headers
class DotRail extends StatelessWidget {
  const DotRail({super.key, required this.count, required this.active});
  final int count;
  final int active;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(children: List.generate(count, (i) {
      final on = i <= active;
      return Expanded(
        child: Container(
          margin: EdgeInsets.only(right: i == count - 1 ? 0 : 6),
          height: 4,
          decoration: BoxDecoration(color: on ? AppColors.accent : (isDark ? AppColors.lineDark : AppColors.line), borderRadius: BorderRadius.circular(999)),
        ),
      );
    }));
  }
}
