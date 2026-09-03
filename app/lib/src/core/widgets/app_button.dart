import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

enum AppButtonType { primary, secondary, pale, accent }

/// LearnLock Pill Button — clean stadium shape, no hard shadows.
/// Primary: solid black, white text. Accent: golden yellow, black text.
/// Supports trailing arrow icon for "Continue →" style CTAs.
class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.type = AppButtonType.primary,
    this.icon,
    this.expand = true,
    this.loading = false,
    this.trailingArrow = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonType type;
  final IconData? icon;
  final bool expand;
  final bool loading;
  final bool trailingArrow;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 120), lowerBound: 0, upperBound: 1);
  bool _down = false;

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _setDown(bool v) {
    if (_down == v) return;
    setState(() => _down = v);
    if (v) {
      _press.forward();
    } else {
      _press.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = widget.onPressed != null && !widget.loading;

    // Colors per type
    late Color bg, fg;
    switch (widget.type) {
      case AppButtonType.primary:
        bg = isDark ? AppColors.accent : AppColors.ink;
        fg = isDark ? AppColors.ink : Colors.white;
        break;
      case AppButtonType.accent:
        bg = AppColors.accent;
        fg = AppColors.ink;
        break;
      case AppButtonType.secondary:
        bg = isDark ? AppColors.paperDark : AppColors.paper;
        fg = isDark ? AppColors.inkDark : AppColors.ink;
        break;
      case AppButtonType.pale:
        bg = AppColors.accentSoft;
        fg = AppColors.ink;
        break;
    }
    if (!enabled) {
      bg = bg.withValues(alpha: 0.45);
      fg = fg.withValues(alpha: 0.55);
    }

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading) ...[
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
          const SizedBox(width: 8),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 18, color: fg),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.2, color: fg)),
          ),
        ),
        if (widget.trailingArrow) ...[
          const SizedBox(width: 6),
          Icon(Icons.arrow_forward_rounded, size: 16, color: fg),
        ],
      ],
    );

    final btn = AnimatedBuilder(
      animation: _press,
      builder: (context, child) {
        final t = _press.value;
        final scale = 1 - t * 0.02;
        return Transform.scale(
          scale: scale,
          child: Material(
            color: bg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            elevation: 0,
            child: InkWell(
              onTap: enabled
                  ? () {
                      HapticFeedback.lightImpact();
                      widget.onPressed!.call();
                    }
                  : null,
              onTapDown: enabled ? (_) => _setDown(true) : null,
              onTapUp: enabled ? (_) => _setDown(false) : null,
              onTapCancel: enabled ? () => _setDown(false) : null,
              borderRadius: BorderRadius.circular(999),
              splashColor: fg.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Center(child: content),
              ),
            ),
          ),
        );
      },
    );

    return SizedBox(width: widget.expand ? double.infinity : null, child: btn);
  }
}

/// Tiny ghost button for inline actions
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.onPressed, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return TextButton.icon(
      onPressed: onPressed == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onPressed!.call();
            },
      icon: icon != null ? Icon(icon, size: 16) : const SizedBox.shrink(),
      label: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
    );
  }
}
