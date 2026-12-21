import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'theme.dart';

class LCChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final Color? activeColor;
  final EdgeInsetsGeometry? padding;

  const LCChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    this.activeColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final accent = activeColor ?? p.primary;
    final bg = selected ? accent.withValues(alpha: p.isDark ? 0.24 : 0.12) : p.surfaceAlt;
    final fg = selected ? accent : p.textSecondary;

    final chip = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
        border: Border.all(
          color: selected ? accent.withValues(alpha: 0.35) : Colors.transparent,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return chip;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap!();
      },
      child: chip,
    );
  }
}

class LCBadge extends StatelessWidget {
  final String text;
  final Color color;
  final Color? bgColor;

  const LCBadge({
    super.key,
    required this.text,
    required this.color,
    this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
