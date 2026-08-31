import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Atelier StepBadge — mono pill with marker dot.
class StepBadge extends StatelessWidget {
  const StepBadge({super.key, required this.label, this.dot = true});

  final String label;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? AppColors.paperDark : AppColors.paper,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: isDark ? AppColors.lineDark : AppColors.lineStrong, width: 1.2),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle, border: Border.fromBorderSide(BorderSide(color: AppColors.ink, width: 1))),
          ),
          const SizedBox(width: 7),
        ],
        Flexible(
          child: Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1, color: isDark ? AppColors.inkDark : AppColors.inkSoft),
          ),
        ),
      ]),
    );
  }
}

/// Difficulty pill for lock screen / topic chips
class DifficultyPill extends StatelessWidget {
  const DifficultyPill({super.key, required this.difficulty});
  final String difficulty;
  @override
  Widget build(BuildContext context) {
    final label = difficulty.toUpperCase();
    final color = switch (difficulty) {
      'advanced' => AppColors.danger,
      'intermediate' => AppColors.violet,
      _ => AppColors.teal,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.ink, width: 1.2)),
      child: Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.8, color: Colors.white)),
    );
  }
}
