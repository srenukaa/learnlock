import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// LearnLock SelectChip — clean pill with selection states.
/// Selected: black fill + white text + yellow check icon.
/// Unselected: frosted white + dark text + plus icon.
class SelectChip extends StatefulWidget {
  const SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.showPlus = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool showPlus;

  @override
  State<SelectChip> createState() => _SelectChipState();
}

class _SelectChipState extends State<SelectChip> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  }

  @override
  void didUpdateWidget(covariant SelectChip old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected) {
      if (widget.selected) {
        _c.forward(from: 0);
      } else {
        _c.reverse(from: 1);
      }
      HapticFeedback.selectionClick();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final activeBg = isDark ? AppColors.accent : AppColors.ink;
    final activeFg = isDark ? AppColors.ink : Colors.white;
    final inactiveBg = isDark ? AppColors.paperDark : Colors.white.withValues(alpha: 0.7);
    final inactiveFg = isDark ? AppColors.inkDark : AppColors.ink;
    final inactiveBorder = isDark ? AppColors.lineDark : AppColors.lineStrong;

    final bg = widget.selected ? activeBg : inactiveBg;
    final fg = widget.selected ? activeFg : inactiveFg;
    final border = widget.selected ? activeBg : inactiveBorder;
    // Yellow checkmark for selected state
    final iconColor = widget.selected ? AppColors.accent : inactiveFg;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border, width: 1),
          boxShadow: [
            if (!widget.selected)
              BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.04), blurRadius: 8, offset: const Offset(0, 3)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.showPlus)
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                child: Icon(
                  widget.selected ? Icons.check_rounded : Icons.add_rounded,
                  key: ValueKey(widget.selected),
                  size: 16,
                  color: widget.selected ? iconColor : fg,
                ),
              ),
            if (widget.showPlus) const SizedBox(width: 6),
            Flexible(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: widget.selected ? FontWeight.w800 : FontWeight.w600,
                  color: fg,
                  letterSpacing: 0.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Filter pill — used for topic filters / tabs on dashboard.
class FilterPill extends StatelessWidget {
  const FilterPill({super.key, required this.label, required this.selected, required this.onTap, this.count});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? AppColors.inkDark : AppColors.ink;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : (isDark ? AppColors.paperDark : Colors.white.withValues(alpha: 0.7)),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? AppColors.accent : (isDark ? AppColors.lineDark : AppColors.lineStrong), width: 1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? AppColors.ink : ink)),
          if (count != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: selected ? AppColors.ink : (isDark ? AppColors.paperMutedDark : AppColors.paperMuted), borderRadius: BorderRadius.circular(999)),
              child: Text('$count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: selected ? Colors.white : ink)),
            ),
          ],
        ]),
      ),
    );
  }
}
