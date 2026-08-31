import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'glass_container.dart';

/// StatCard — LearnLock metric card.
/// Two variants:
/// • Accent (yellow) — bold hero metric.
/// • Paper (frosted glass) — quiet secondary metric.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent,
    this.subtitle,
    this.trend,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? accent;
  final String? subtitle;
  final String? trend;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAccent = accent != null;
    final theme = Theme.of(context);

    if (isAccent) {
      return GlassContainer(
        borderRadius: 24,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        blur: 0,
        color: accent ?? AppColors.accent,
        borderColor: AppColors.accent,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 14, color: Colors.white),
            ),
            const Spacer(),
            if (trend != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(999)),
                child: Text(trend!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
          ]),
          const SizedBox(height: 14),
          Text(value, style: theme.textTheme.displaySmall?.copyWith(fontSize: 28, color: AppColors.ink, height: 1)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: AppColors.inkSoft)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.ink.withValues(alpha: 0.7))),
          ],
        ]),
      );
    }

    // Frosted glass variant
    return GlassContainer(
      borderRadius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 14, color: AppColors.ink),
          ),
          const Spacer(),
          if (trend != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(999)),
              child: Text(trend!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.success)),
            ),
        ]),
        const SizedBox(height: 14),
        Text(value, style: theme.textTheme.displaySmall?.copyWith(fontSize: 28, height: 1)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: isDark ? AppColors.mutedDark : AppColors.muted)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? AppColors.mutedDark : AppColors.muted)),
        ],
      ]),
    );
  }
}

/// Compact inline stat — for bottom sheets / list headers
class InlineStat extends StatelessWidget {
  const InlineStat({super.key, required this.label, required this.value, this.icon});
  final String label;
  final String value;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        if (icon != null) ...[Icon(icon, size: 14, color: theme.colorScheme.onSurface.withValues(alpha: 0.6)), const SizedBox(width: 6)],
        Text(label.toUpperCase(), style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1)),
      ]),
      const SizedBox(height: 2),
      Text(value, style: theme.textTheme.titleLarge?.copyWith(fontSize: 20)),
    ]);
  }
}
