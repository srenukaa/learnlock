import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// LearnLock Frosted Glass Card — semi-transparent white with blur backdrop.
/// Default: frosted glass (blur=12, white 70% fill, 1px crisp border).
/// Pass `blur: 0` for flat paper mode (non-blurred solid card).
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.padding,
    this.color,
    this.borderColor,
    this.blur = 12,
    this.showShadow = true,
    this.hardShadow = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final double blur;
  final bool showShadow;
  final bool hardShadow;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Frosted glass mode (default)
    if (blur > 0) {
      final frostFill = color ?? (isDark ? AppColors.glassFillDark : AppColors.glassFill);
      final border = borderColor ?? (isDark ? AppColors.glassBorderDark : AppColors.glassBorder);

      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          boxShadow: showShadow
              ? [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.06), blurRadius: 20, offset: const Offset(0, 8))]
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                color: frostFill,
                borderRadius: BorderRadius.circular(borderRadius),
                border: Border.all(color: border, width: 1),
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    // Flat paper mode (blur=0)
    final surface = color ?? (isDark ? AppColors.paperDark : AppColors.paper);
    final border = borderColor ?? (isDark ? AppColors.lineDark : AppColors.lineStrong);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: showShadow
            ? [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.06), blurRadius: 18, offset: const Offset(0, 8))]
            : null,
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: border, width: 1),
        ),
        child: child,
      ),
    );
  }
}

/// Shorthand for a frosted glass card with preset padding.
class AtelierCard extends StatelessWidget {
  const AtelierCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color, this.borderRadius = 24});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double borderRadius;
  @override
  Widget build(BuildContext context) => GlassContainer(borderRadius: borderRadius, padding: padding, color: color, child: child);
}

/// Accent card — golden yellow fill
class AccentCard extends StatelessWidget {
  const AccentCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.borderRadius = 24});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      borderRadius: borderRadius,
      padding: padding,
      blur: 0,
      color: AppColors.accent,
      borderColor: AppColors.accent,
      showShadow: true,
      child: DefaultTextStyle.merge(style: const TextStyle(color: AppColors.ink), child: IconTheme.merge(data: const IconThemeData(color: AppColors.ink), child: child)),
    );
  }
}
