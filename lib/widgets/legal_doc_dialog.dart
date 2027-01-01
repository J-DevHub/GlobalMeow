import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../services/cloud_service.dart';
import '../state/app_state.dart';

/// 从服务端动态获取并弹窗展示《隐私政策》或《账号删除说明》。
Future<void> showLegalDocDialog(
  BuildContext context, {
  required String title,
  required bool isDeletion,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LegalDocDialog(title: title, isDeletion: isDeletion),
  );
}

class _LegalDocDialog extends StatefulWidget {
  final String title;
  final bool isDeletion;

  const _LegalDocDialog({
    required this.title,
    required this.isDeletion,
  });

  @override
  State<_LegalDocDialog> createState() => _LegalDocDialogState();
}

class _LegalDocDialogState extends State<_LegalDocDialog> {
  Future<CloudLegalDocs>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final cloud = context.read<AppState>().cloud;
    setState(() {
      _future = cloud.fetchLegalDocs();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final maxH = MediaQuery.of(context).size.height * 0.62;

    return AlertDialog(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GlobalMeowRadii.xl),
      ),
      title: Row(
        children: [
          Icon(
            widget.isDeletion ? Icons.warning_amber_rounded : Icons.privacy_tip_rounded,
            color: widget.isDeletion ? GlobalMeowColors.again : p.primary,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: p.text,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH, minHeight: 140),
          child: FutureBuilder<CloudLegalDocs>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(strokeWidth: 2.5, color: p.primary),
                      const SizedBox(height: 12),
                      Text(
                        '正在从服务端获取最新说明...',
                        style: TextStyle(fontSize: 12.5, color: p.textMuted),
                      ),
                    ],
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cloud_off_rounded, size: 32, color: p.textMuted),
                      const SizedBox(height: 8),
                      Text(
                        '获取说明失败，请检查网络连接',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${snap.error ?? ''}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                      ),
                      const SizedBox(height: 12),
                      LCButton(
                        label: '重试',
                        variant: LCButtonVariant.secondary,
                        onPressed: _load,
                      ),
                    ],
                  ),
                );
              }
              final docs = snap.data!;
              final body = widget.isDeletion ? docs.accountDeletion : docs.privacyPolicy;
              return Scrollbar(
                thumbVisibility: true,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(right: 6),
                  child: SelectionArea(
                    child: Text(
                      body.isNotEmpty ? body : '暂无内容',
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.65,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
      actions: [
        LCButton(
          label: '我已知晓',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
