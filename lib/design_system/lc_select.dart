import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'theme.dart';

Future<T?> showLCBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  final p = GlobalMeowPalette.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: p.surface,
    barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.35),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(GlobalMeowRadii.xxl)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(child: builder(ctx)),
          ],
        ),
      ),
    ),
  );
}

Future<T?> showLCDialog<T>({
  required BuildContext context,
  required Widget child,
  bool barrierDismissible = true,
}) {
  final p = GlobalMeowPalette.of(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.35),
    builder: (ctx) => Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GlobalMeowRadii.xxl),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: child,
      ),
    ),
  );
}

class LCSelectOption<T> {
  final T value;
  final String label;
  final String? compactLabel;
  final String? subtitle;
  final String? leadingText;
  final IconData? icon;

  const LCSelectOption({
    required this.value,
    required this.label,
    this.compactLabel,
    this.subtitle,
    this.leadingText,
    this.icon,
  });
}

/// Unified rounded dropdown/selector component for the entire app.
/// Replaces ugly native Android Spinner/DropdownButton widgets.
class LCSelect<T> extends StatelessWidget {
  final String title;
  final T value;
  final List<LCSelectOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool compact;
  final bool searchable;

  const LCSelect({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
    this.compact = false,
    this.searchable = false,
  });

  LCSelectOption<T>? get _selectedOption {
    for (final o in options) {
      if (o.value == value) return o;
    }
    return options.isNotEmpty ? options.first : null;
  }

  void _openPicker(BuildContext context) {
    HapticFeedback.selectionClick();
    showLCBottomSheet<void>(
      context: context,
      builder: (ctx) => _LCSelectSheet<T>(
        title: title,
        selected: value,
        options: options,
        searchable: searchable,
        onSelected: (v) {
          Navigator.of(ctx).pop();
          onChanged(v);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final selected = _selectedOption;

    return GestureDetector(
      onTap: () => _openPicker(context),
      child: Container(
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 7)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: compact ? p.surfaceAlt : p.surface,
          borderRadius: BorderRadius.circular(
            compact ? GlobalMeowRadii.pill : GlobalMeowRadii.md,
          ),
          border: Border.all(color: p.border, width: 1),
        ),
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          children: [
            if (selected?.leadingText != null) ...[
              Text(selected!.leadingText!, style: TextStyle(fontSize: compact ? 18 : 15)),
              if (!compact || (selected.compactLabel ?? selected.label).isNotEmpty)
                const SizedBox(width: 6),
            ] else if (selected?.icon != null) ...[
              Icon(selected!.icon, size: compact ? 15 : 18, color: p.primary),
              if (!compact || (selected.compactLabel ?? selected.label).isNotEmpty)
                const SizedBox(width: 8),
            ],
            if (compact) ...[
              if ((selected?.compactLabel ?? selected?.label ?? '').isNotEmpty)
                Flexible(
                  child: Text(
                    selected?.compactLabel ?? selected?.label ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ] else
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      selected?.label ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (selected?.subtitle != null)
                      Text(
                        selected!.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: compact ? 18 : 20,
              color: p.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _LCSelectSheet<T> extends StatefulWidget {
  final String title;
  final T selected;
  final List<LCSelectOption<T>> options;
  final bool searchable;
  final ValueChanged<T> onSelected;

  const _LCSelectSheet({
    required this.title,
    required this.selected,
    required this.options,
    required this.searchable,
    required this.onSelected,
  });

  @override
  State<_LCSelectSheet<T>> createState() => _LCSelectSheetState<T>();
}

class _LCSelectSheetState<T> extends State<_LCSelectSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final filtered = _query.trim().isEmpty
        ? widget.options
        : widget.options.where((o) {
            final q = _query.toLowerCase();
            return o.label.toLowerCase().contains(q) ||
                (o.subtitle?.toLowerCase().contains(q) ?? false);
          }).toList();

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.72,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 12),
            child: Row(
              children: [
                Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
              ],
            ),
          ),
          if (widget.searchable)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: '搜索选项...',
                  hintStyle: TextStyle(color: p.textMuted, fontSize: 14),
                  prefixIcon: Icon(Icons.search_rounded, color: p.textMuted, size: 20),
                  filled: true,
                  fillColor: p.surfaceAlt,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (ctx, i) {
                final opt = filtered[i];
                final isSelected = opt.value == widget.selected;
                return Material(
                  color: isSelected ? p.primarySoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSelected(opt.value);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          if (opt.leadingText != null) ...[
                            Text(opt.leadingText!, style: const TextStyle(fontSize: 20)),
                            const SizedBox(width: 12),
                          ] else if (opt.icon != null) ...[
                            Icon(
                              opt.icon,
                              size: 20,
                              color: isSelected ? p.primary : p.textSecondary,
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  opt.label,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                    color: isSelected ? p.primary : p.text,
                                  ),
                                ),
                                if (opt.subtitle != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    opt.subtitle!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.textMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (isSelected)
                            Icon(Icons.check_rounded, color: p.primary, size: 22),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
