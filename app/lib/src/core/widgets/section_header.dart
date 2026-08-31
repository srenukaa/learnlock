import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// LearnLock SectionHeader — clean title with optional subtitle and trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing, this.subtitle});

  final String title;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? AppColors.inkDark : AppColors.ink;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: ink)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: isDark ? AppColors.mutedDark : AppColors.muted)),
          ],
        ]),
      ),
      if (trailing != null) ...[const SizedBox(width: 12), trailing!],
    ]);
  }
}

/// Simple inset divider with label (for grouped lists)
class LabeledDivider extends StatelessWidget {
  const LabeledDivider({super.key, required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(height: 1, width: 14, color: isDark ? AppColors.lineDark : AppColors.line),
        const SizedBox(width: 8),
        Text(label.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: isDark ? AppColors.mutedDark : AppColors.muted)),
        const SizedBox(width: 8),
        Expanded(child: Container(height: 1, color: isDark ? AppColors.lineDark : AppColors.line)),
      ]),
    );
  }
}
