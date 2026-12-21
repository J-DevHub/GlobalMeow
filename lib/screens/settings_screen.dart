import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../services/updater_service.dart';
import '../state/app_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _appVersion = '0.0.1';
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    UpdaterService.getCurrentVersion().then((v) {
      if (mounted) setState(() => _appVersion = v);
    });
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      final result = await UpdaterService.checkLatestRelease();
      if (!mounted) return;
      _showUpdateDialog(result);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  void _showUpdateDialog(UpdateCheckResult result) {
    showLCDialog<void>(
      context: context,
      child: _UpdateDialogContent(result: result),
    );
  }

  Future<void> _exportJson(AppState state) async {
    final jsonText = await state.database.exportProgressJson();
    if (!mounted) return;
    final p = GlobalMeowPalette.of(context);
    showLCDialog<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '导出学习记录 (JSON)',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
          ),
          const SizedBox(height: 10),
          Container(
            height: 180,
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
            ),
            child: SingleChildScrollView(
              child: Text(
                jsonText,
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: p.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: LCButton(
                  label: '关闭',
                  variant: LCButtonVariant.ghost,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LCButton(
                  label: '复制备份',
                  icon: Icons.copy_rounded,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: jsonText));
                    if (mounted) {
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已复制 JSON 备份到剪贴板')),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();

    return Scaffold(
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            children: [
            Text(
              '设置',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: p.text,
              ),
            ),
            const SizedBox(height: 16),

            _SectionLabel('学习目标'),
            LCCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('每日新学单词', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                      const Spacer(),
                      LCBadge(text: '${state.dailyNewGoal} 词', color: p.primary),
                    ],
                  ),
                  Slider(
                    value: state.dailyNewGoal.toDouble(),
                    min: 5,
                    max: 100,
                    divisions: 19,
                    activeColor: p.primary,
                    onChanged: (v) => state.setGoals(
                      dailyNew: v.round(),
                      dailyReviewCap: state.dailyReviewCap,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text('每日复习上限', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                      const Spacer(),
                      LCBadge(text: '${state.dailyReviewCap} 词', color: GlobalMeowColors.hard),
                    ],
                  ),
                  Slider(
                    value: state.dailyReviewCap.toDouble(),
                    min: 10,
                    max: 200,
                    divisions: 19,
                    activeColor: GlobalMeowColors.hard,
                    onChanged: (v) => state.setGoals(
                      dailyNew: state.dailyNewGoal,
                      dailyReviewCap: v.round(),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            _SectionLabel('语音与口音'),
            LCCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('默认发音口音', style: TextStyle(fontSize: 13, color: p.textMuted)),
                  const SizedBox(height: 8),
                  LCSelect<String>(
                    title: '选择默认发音口音',
                    value: state.accentId,
                    searchable: true,
                    options: AccentOption.all
                        .map(
                          (a) => LCSelectOption<String>(
                            value: a.id,
                            label: a.label,
                            subtitle: a.note.isNotEmpty ? '${a.nativeLabel} · ${a.note}' : a.nativeLabel,
                            leadingText: a.flag,
                          ),
                        )
                        .toList(),
                    onChanged: (id) => state.setAccent(id),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('语速调节', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
                      const Spacer(),
                      Text('${(state.speechRate * 2).toStringAsFixed(1)}x', style: TextStyle(fontSize: 12, color: p.textMuted)),
                    ],
                  ),
                  Slider(
                    value: state.speechRate,
                    min: 0.32,
                    max: 0.68,
                    activeColor: p.primary,
                    onChanged: (v) => state.setSpeechRate(v),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text('切卡自动播放发音', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.text)),
                      ),
                      LCSwitch(
                        value: state.autoPlayAudio,
                        onChanged: state.setAutoPlayAudio,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LCButton(
                    label: '试听当前口音',
                    icon: Icons.volume_up_rounded,
                    variant: LCButtonVariant.secondary,
                    expanded: true,
                    onPressed: () => state.audio.speak('Consistent daily practice builds lasting fluency.'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            _SectionLabel('外观与偏好'),
            LCCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('主题模式', style: TextStyle(fontSize: 13, color: p.textMuted)),
                  const SizedBox(height: 8),
                  LCSelect<ThemeMode>(
                    title: '选择主题模式',
                    value: state.themeMode,
                    options: const [
                      LCSelectOption(value: ThemeMode.system, label: '跟随系统', icon: Icons.brightness_auto_rounded),
                      LCSelectOption(value: ThemeMode.light, label: '浅色模式', icon: Icons.light_mode_rounded),
                      LCSelectOption(value: ThemeMode.dark, label: '深色模式', icon: Icons.dark_mode_rounded),
                    ],
                    onChanged: state.setThemeMode,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            _SectionLabel('数据与更新'),
            LCCard(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
              child: Column(
                children: [
                  _SettingsTile(
                    icon: Icons.download_rounded,
                    title: '导出学习进度',
                    subtitle: '生成本地 JSON 备份',
                    onTap: () => _exportJson(state),
                  ),
                  const Divider(indent: 54),
                  _SettingsTile(
                    icon: Icons.restart_alt_rounded,
                    title: '重置学习进度',
                    subtitle: '清空复习历史并重新开始',
                    iconColor: GlobalMeowColors.again,
                    onTap: () {
                      showLCDialog<void>(
                        context: context,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('确认重置？', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text)),
                            const SizedBox(height: 8),
                            Text('这将清空所有 FSRS 复习进度与每日统计，操作不可撤销。', style: TextStyle(fontSize: 14, color: p.textSecondary)),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Expanded(
                                  child: LCButton(
                                    label: '取消',
                                    variant: LCButtonVariant.ghost,
                                    onPressed: () => Navigator.of(context).pop(),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: LCButton(
                                    label: '确认重置',
                                    variant: LCButtonVariant.danger,
                                    onPressed: () async {
                                      final navigator = Navigator.of(context);
                                      final messenger = ScaffoldMessenger.of(context);
                                      await state.resetAllProgress();
                                      if (mounted) {
                                        navigator.pop();
                                        messenger.showSnackBar(
                                          const SnackBar(content: Text('已重置所有学习进度')),
                                        );
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (UpdaterService.enableSelfUpdate) ...[
                    const Divider(indent: 54),
                    _SettingsTile(
                      icon: Icons.system_update_rounded,
                      title: '检查版本更新',
                      subtitle: '当前版本 v$_appVersion · GitHub Releases',
                      trailing: _checkingUpdate
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : null,
                      onTap: _checkForUpdates,
                    ),
                  ],
                  const Divider(indent: 54),
                  _SettingsTile(
                    icon: Icons.code_rounded,
                    title: '开源仓库',
                    subtitle: 'github.com/${UpdaterService.githubRepo}',
                    onTap: () {
                      launchUrl(
                        Uri.parse('https://github.com/${UpdaterService.githubRepo}'),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: p.textSecondary,
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color? iconColor;
  final Widget? trailing;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.iconColor,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: (iconColor ?? p.primary).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 19, color: iconColor ?? p.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: p.textMuted)),
                  ],
                ),
              ),
              trailing ?? Icon(Icons.chevron_right_rounded, color: p.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdateDialogContent extends StatefulWidget {
  final UpdateCheckResult result;
  const _UpdateDialogContent({required this.result});

  @override
  State<_UpdateDialogContent> createState() => _UpdateDialogContentState();
}

class _UpdateDialogContentState extends State<_UpdateDialogContent> {
  bool _downloading = false;
  int _progress = 0;
  String _phase = '';
  String? _error;

  Future<void> _startUpdate(String apkUrl) async {
    setState(() {
      _downloading = true;
      _progress = 0;
      _phase = 'downloading';
      _error = null;
    });
    try {
      await UpdaterService.downloadAndInstallApk(
        apkUrl,
        onProgress: (pct, phase) {
          if (!mounted) return;
          setState(() {
            _progress = pct;
            _phase = phase;
          });
        },
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final r = widget.result;
    final apk = r.preferredApk;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              r.hasUpdate ? Icons.new_releases_rounded : Icons.check_circle_rounded,
              color: r.hasUpdate ? p.primary : GlobalMeowColors.good,
              size: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                r.hasUpdate ? '发现新版本 ${r.tagName}' : '已是最新版本',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          r.hasRelease
              ? '当前版本 v${r.currentVersion} · 最新版本 v${r.latestVersion}'
              : '仓库尚未发布 Release，当前版本为 v${r.currentVersion}',
          style: TextStyle(fontSize: 13, color: p.textMuted),
        ),
        if (r.hasUpdate && r.notes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            constraints: const BoxConstraints(maxHeight: 140),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
            ),
            child: SingleChildScrollView(
              child: Text(r.notes, style: TextStyle(fontSize: 12, color: p.textSecondary)),
            ),
          ),
        ],
        if (_downloading) ...[
          const SizedBox(height: 16),
          LCProgressBar(value: _progress / 100.0, height: 8),
          const SizedBox(height: 6),
          Text(
            _phase == 'installing' ? '正在调起系统安装器...' : '正在下载更新包... $_progress%',
            style: TextStyle(fontSize: 12, color: p.textSecondary),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(fontSize: 12, color: GlobalMeowColors.again)),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: LCButton(
                label: '关闭',
                variant: LCButtonVariant.ghost,
                onPressed: _downloading ? null : () => Navigator.of(context).pop(),
              ),
            ),
            if (r.hasUpdate && apk != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: LCButton(
                  label: _downloading ? '下载中...' : '立即更新',
                  loading: _downloading,
                  onPressed: _downloading ? null : () => _startUpdate(apk.downloadUrl),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
