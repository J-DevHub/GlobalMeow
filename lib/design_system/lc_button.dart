import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'theme.dart';

enum LCButtonVariant { primary, secondary, ghost, danger }

class LCButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final LCButtonVariant variant;
  final bool expanded;
  final bool loading;
  final EdgeInsetsGeometry? padding;
  final double radius;

  const LCButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = LCButtonVariant.primary,
    this.expanded = false,
    this.loading = false,
    this.padding,
    this.radius = GlobalMeowRadii.pill,
  });

  @override
  State<LCButton> createState() => _LCButtonState();
}

class _LCButtonState extends State<LCButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final enabled = widget.onPressed != null && !widget.loading;

    Color bg;
    Color fg;
    BorderSide? border;

    switch (widget.variant) {
      case LCButtonVariant.primary:
        bg = p.primary;
        fg = Colors.white;
        break;
      case LCButtonVariant.secondary:
        bg = p.primarySoft;
        fg = p.primary;
        break;
      case LCButtonVariant.ghost:
        bg = p.surface;
        fg = p.text;
        border = BorderSide(color: p.border, width: 1);
        break;
      case LCButtonVariant.danger:
        bg = p.isDark ? GlobalMeowColors.againSoftDark : GlobalMeowColors.againSoft;
        fg = GlobalMeowColors.again;
        break;
    }

    if (!enabled) {
      bg = p.surfaceAlt;
      fg = p.textMuted;
      border = null;
    }

    final child = AnimatedScale(
      scale: _pressed && enabled ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: Container(
        padding:
            widget.padding ??
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(widget.radius),
          border: border != null ? Border.fromBorderSide(border) : null,
          boxShadow: widget.variant == LCButtonVariant.primary && enabled
              ? [
                  BoxShadow(
                    color: p.primary.withValues(alpha: 0.28),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.loading) ...[
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: fg,
                ),
              ),
              const SizedBox(width: 10),
            ] else if (widget.icon != null) ...[
              Icon(widget.icon, size: 18, color: fg),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: enabled
          ? () {
              HapticFeedback.lightImpact();
              widget.onPressed?.call();
            }
          : null,
      child: widget.expanded ? SizedBox(width: double.infinity, child: child) : child,
    );
  }
}

class LCIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? iconColor;
  final double size;
  final String? tooltip;

  const LCIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.backgroundColor,
    this.iconColor,
    this.size = 42,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final btn = Material(
      color: backgroundColor ?? p.surfaceAlt,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onPressed!();
              },
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: size * 0.5,
            color: iconColor ?? p.text,
          ),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
  }
}

class LCRatingButton extends StatefulWidget {
  final String label;
  final String? intervalText;
  final Color color;
  final Color softColor;
  final VoidCallback onTap;

  const LCRatingButton({
    super.key,
    required this.label,
    this.intervalText,
    required this.color,
    required this.softColor,
    required this.onTap,
  });

  @override
  State<LCRatingButton> createState() => _LCRatingButtonState();
}

class _LCRatingButtonState extends State<LCRatingButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final hasInterval =
        widget.intervalText != null && widget.intervalText!.isNotEmpty;
    return Expanded(
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.mediumImpact();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.94 : 1.0,
          duration: const Duration(milliseconds: 100),
          child: Container(
            padding: EdgeInsets.symmetric(
              vertical: hasInterval ? 12 : 15,
              horizontal: 4,
            ),
            decoration: BoxDecoration(
              color: widget.softColor,
              borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
              border: Border.all(
                color: widget.color.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  style: TextStyle(
                    color: widget.color,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (hasInterval) ...[
                  const SizedBox(height: 3),
                  Text(
                    widget.intervalText!,
                    style: TextStyle(
                      color: widget.color.withValues(alpha: 0.8),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
