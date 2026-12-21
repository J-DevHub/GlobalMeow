import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../services/google_tts_service.dart';
import '../services/updater_service.dart';
import '../state/app_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _appVersion = '0.0.5';

  @override
  void initState() {
    super.initState();
    UpdaterService.getCurrentVersion().then((v) {
      if (mounted) setState(() => _appVersion = v);
    });
  }

  String _themeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return '浅色模式';
      case ThemeMode.dark:
        return '深色模式';
      case ThemeMode.system:
        return '跟随系统';
    }
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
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
              const SizedBox(height: 18),

              const _SectionLabel('学习与语音'),
              LCCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: Column(
                  children: [
                    _SettingsNavTile(
                      icon: Icons.flag_rounded,
                      iconColor: p.primary,
                      title: '学习目标',
                      subtitle: '每日新学 ${state.dailyNewGoal} 词 · 复习上限 ${state.dailyReviewCap} 词',
                      onTap: () => _push(const _GoalSettingsPage()),
                    ),
                    const Divider(indent: 58),
                    _SettingsNavTile(
                      icon: Icons.record_voice_over_rounded,
                      iconColor: const Color(0xFF2E9C94),
                      title: '语音与口音',
                      subtitle: !state.preferOfflineTts && !state.hasGoogleKey
                          ? '${state.activeAccent.flag} ${state.activeAccent.label} · 未配置 Google TTS Key'
                          : '${state.activeAccent.flag} ${state.activeAccent.label} · ${(state.speechRate * 2).toStringAsFixed(1)}x',
                      onTap: () => _push(const _AudioSettingsPage()),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),
              const _SectionLabel('个性化'),
              LCCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: _SettingsNavTile(
                  icon: Icons.palette_rounded,
                  iconColor: const Color(0xFF7B61FF),
                  title: '外观与主题',
                  subtitle: _themeLabel(state.themeMode),
                  onTap: () => _push(const _AppearanceSettingsPage()),
                ),
              ),

              const SizedBox(height: 20),
              const _SectionLabel('数据与关于'),
              LCCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: Column(
                  children: [
                    _SettingsNavTile(
                      icon: Icons.storage_rounded,
                      iconColor: GlobalMeowColors.hard,
                      title: '数据管理',
                      subtitle: '导出 JSON 备份 · 重置学习进度',
                      onTap: () => _push(const _DataSettingsPage()),
                    ),
                    const Divider(indent: 58),
                    _SettingsNavTile(
                      icon: Icons.info_rounded,
                      iconColor: const Color(0xFF5B8DEF),
                      title: '关于与更新',
                      subtitle: '歪果喵 v$_appVersion · GitHub Releases',
                      onTap: () => _push(_AboutSettingsPage(appVersion: _appVersion)),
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

class _SettingsSubPageScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  const _SettingsSubPageScaffold({
    required this.title,
    required this.children,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Center(
            child: LCIconButton(
              icon: Icons.arrow_back_rounded,
              size: 38,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        title: Text(
          title,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
        ),
        actions: actions,
      ),
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
            children: children,
          ),
        ),
      ),
    );
  }
}

class _GoalSettingsPage extends StatefulWidget {
  const _GoalSettingsPage();

  @override
  State<_GoalSettingsPage> createState() => _GoalSettingsPageState();
}

class _GoalSettingsPageState extends State<_GoalSettingsPage> {
  late int _dailyNew;
  late int _dailyReviewCap;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _dailyNew = state.dailyNewGoal;
    _dailyReviewCap = state.dailyReviewCap;
  }

  Future<void> _save(AppState state) async {
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    await state.setGoals(
      dailyNew: _dailyNew,
      dailyReviewCap: _dailyReviewCap,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    messenger.showSnackBar(
      const SnackBar(content: Text('已保存学习目标，当日学习清单已同步')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final hasChanges =
        _dailyNew != state.dailyNewGoal || _dailyReviewCap != state.dailyReviewCap;

    return _SettingsSubPageScaffold(
      title: '学习目标',
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 14),
          child: Center(
            child: TextButton(
              onPressed: (!hasChanges || _saving) ? null : () => _save(state),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: hasChanges ? p.primary : p.surfaceAlt,
                disabledForegroundColor: p.textMuted,
                disabledBackgroundColor: p.surfaceAlt,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                minimumSize: const Size(56, 34),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                ),
              ),
              child: Text(
                _saving ? '保存中' : '保存',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
      children: [
        LCCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '每日新学单词',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text),
                  ),
                  const Spacer(),
                  LCBadge(text: '$_dailyNew 词', color: p.primary),
                ],
              ),
              Slider(
                value: _dailyNew.toDouble(),
                min: 5,
                max: 100,
                divisions: 19,
                activeColor: p.primary,
                onChanged: (v) => setState(() => _dailyNew = v.round()),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '每日复习上限',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text),
                  ),
                  const Spacer(),
                  LCBadge(text: '$_dailyReviewCap 词', color: GlobalMeowColors.hard),
                ],
              ),
              Slider(
                value: _dailyReviewCap.toDouble(),
                min: 10,
                max: 200,
                divisions: 19,
                activeColor: GlobalMeowColors.hard,
                onChanged: (v) => setState(() => _dailyReviewCap = v.round()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            '拖动滑块后点击右上角「保存」生效，并会同步调整当日学习清单。每日达标（新学与复习总量 ≥ 每日新学目标）后会计入连续打卡，连续达标 21 天即可点亮金色传说歪果喵图标与桌面图标，一旦中断立即恢复普通版。',
            style: TextStyle(fontSize: 12, color: p.textMuted, height: 1.5),
          ),
        ),
      ],
    );
  }
}

class _AudioSettingsPage extends StatefulWidget {
  const _AudioSettingsPage();

  @override
  State<_AudioSettingsPage> createState() => _AudioSettingsPageState();
}

class _AudioSettingsPageState extends State<_AudioSettingsPage> {
  String _status = '';
  bool _playing = false;
  bool _obscureKey = true;
  bool _savingConfig = false;
  late final TextEditingController _keyController;
  late final TextEditingController _proxyController;
  late String _modelId;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _keyController = TextEditingController(text: state.googleKey);
    _proxyController = TextEditingController(text: state.proxyUrl);
    _modelId = state.googleModel;
  }

  @override
  void dispose() {
    _keyController.dispose();
    _proxyController.dispose();
    super.dispose();
  }

  Future<void> _saveGoogleConfig(AppState state) async {
    if (_savingConfig) return;
    final messenger = ScaffoldMessenger.of(context);
    final proxyText = _proxyController.text.trim();
    final check = GoogleTtsService.validateProxy(proxyText);
    if (check == 'UNSUPPORTED_NODE_URI') {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('请先在 v2rayNG/NekoBox 启动该节点，此处填本地 HTTP 代理（如 127.0.0.1:10809）或留空走系统 VPN'),
        ),
      );
      return;
    }
    if (check == 'UNSUPPORTED_SOCKS') {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('请填写 HTTP 代理端口（如 127.0.0.1:10809 或 7890），或留空走系统 VPN'),
        ),
      );
      return;
    }
    if (check == 'INVALID_PROXY') {
      messenger.showSnackBar(
        const SnackBar(content: Text('代理地址格式无效，示例：127.0.0.1:10809')),
      );
      return;
    }

    setState(() => _savingConfig = true);
    await state.setGoogleConfig(
      key: _keyController.text,
      modelId: _modelId,
      proxyUrl: proxyText,
    );
    if (!mounted) return;
    setState(() => _savingConfig = false);
    final configured = _keyController.text.trim().isNotEmpty;
    messenger.showSnackBar(
      SnackBar(
        content: Text(configured ? '已保存 Google Cloud TTS 配置' : '已清空 Google Cloud TTS Key'),
      ),
    );
  }

  void _showGoogleTutorialDialog() {
    final p = GlobalMeowPalette.of(context);
    showLCDialog<void>(
      context: context,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.menu_book_rounded, color: p.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Google Cloud TTS 申请与代理说明',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: p.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'WaveNet 模型每月包含 400 万字符免费额度，Neural2 每月 100 万字符免费，搭配本地 MP3 缓存，个人背单词完全用不完。',
              style: TextStyle(fontSize: 13, color: p.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 14),
            const _TutorialStep(
              step: '1',
              title: '打开 Google Cloud 控制台',
              detail: '访问 console.cloud.google.com，创建一个项目并关联结算账户（免费额度内不会扣费）。',
            ),
            const _TutorialStep(
              step: '2',
              title: '启用 Text-to-Speech API',
              detail: '在「API 和服务 → 库」中搜索 Cloud Text-to-Speech API，点击「启用」。',
            ),
            const _TutorialStep(
              step: '3',
              title: '创建 API 密钥',
              detail: '在「API 和服务 → 凭据」点击「创建凭据 → API 密钥」，复制生成的密钥粘贴到下方（建议限制仅允许调用 Text-to-Speech API）。',
            ),
            const _TutorialStep(
              step: '4',
              title: '代理配置（国内网络必看）',
              detail: '如果你已开启 v2rayNG / NekoBox / Clash 的 VPN 模式，代理地址可留空直接连通；若只开启局部代理，请填写本地 HTTP 代理地址（如 http://127.0.0.1:10809 或 127.0.0.1:7890）。',
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(GlobalMeowRadii.sm),
              ),
              child: Text(
                '提示：API Key 与代理地址仅保存在你的本地设备中，不会上传到任何第三方服务器。',
                style: TextStyle(fontSize: 11.5, color: p.textMuted, height: 1.4),
              ),
            ),
            const SizedBox(height: 16),
            LCButton(
              label: '我知道了',
              expanded: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _preview(AppState state) async {
    if (_playing) return;
    setState(() {
      _playing = true;
      _status = '正在准备音频...';
    });
    final src = await state.audio.speak('Consistent daily practice builds lasting fluency.');
    if (!mounted) return;
    setState(() {
      _playing = false;
      _status = src.isEmpty ? '' : '播放来源：$src';
    });
  }

  InputDecoration _inputDecoration(
    GlobalMeowPalette p, {
    required String hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 13, color: p.textMuted),
      filled: true,
      fillColor: p.surfaceAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
        borderSide: BorderSide(color: p.primary, width: 1.5),
      ),
      suffixIcon: suffixIcon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();

    return _SettingsSubPageScaffold(
      title: '语音与口音',
      children: [
        LCCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Google Cloud TTS 配置',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text),
                  ),
                  const SizedBox(width: 8),
                  LCBadge(
                    text: state.hasGoogleKey ? '已配置' : '未配置',
                    color: state.hasGoogleKey ? GlobalMeowColors.good : GlobalMeowColors.hard,
                  ),
                  const Spacer(),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showGoogleTutorialDialog,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.help_outline_rounded, size: 19, color: p.primary),
                          const SizedBox(width: 3),
                          Text(
                            '申请教程',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('API Key', style: TextStyle(fontSize: 13, color: p.textMuted)),
              const SizedBox(height: 6),
              TextField(
                controller: _keyController,
                obscureText: _obscureKey,
                autocorrect: false,
                enableSuggestions: false,
                style: TextStyle(fontSize: 14, color: p.text),
                decoration: _inputDecoration(
                  p,
                  hint: '粘贴你的 Google Cloud API Key',
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureKey ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                      size: 20,
                      color: p.textMuted,
                    ),
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text('语音模型', style: TextStyle(fontSize: 13, color: p.textMuted)),
              const SizedBox(height: 6),
              LCSelect<String>(
                title: '选择 Google 语音模型',
                value: _modelId,
                options: GoogleTtsModelOption.all
                    .map(
                      (m) => LCSelectOption<String>(
                        value: m.id,
                        label: m.label,
                        subtitle: m.subtitle,
                        icon: Icons.graphic_eq_rounded,
                      ),
                    )
                    .toList(),
                onChanged: (id) => setState(() => _modelId = id),
              ),
              const SizedBox(height: 14),
              Text('HTTP 代理（可选）', style: TextStyle(fontSize: 13, color: p.textMuted)),
              const SizedBox(height: 6),
              TextField(
                controller: _proxyController,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                style: TextStyle(fontSize: 14, color: p.text),
                decoration: _inputDecoration(
                  p,
                  hint: '留空走系统 VPN，或填 127.0.0.1:10809',
                  suffixIcon: _proxyController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear_rounded, size: 18, color: p.textMuted),
                          onPressed: () => setState(() => _proxyController.clear()),
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              LCButton(
                label: _savingConfig ? '保存中...' : '保存配置',
                icon: Icons.check_rounded,
                loading: _savingConfig,
                expanded: true,
                onPressed: () => _saveGoogleConfig(state),
              ),
              const SizedBox(height: 8),
              Text(
                '使用 v2rayNG / NekoBox 开启 VLESS+Reality 节点后，直接留空（VPN 模式）或填入其本地 HTTP 代理端口即可。',
                style: TextStyle(fontSize: 11.5, color: p.textMuted, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LCCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('发音地区', style: TextStyle(fontSize: 13, color: p.textMuted)),
              const SizedBox(height: 8),
              LCSelect<String>(
                title: '选择发音地区',
                value: state.accentId,
                searchable: true,
                options: AccentOption.all
                    .map(
                      (a) => LCSelectOption<String>(
                        value: a.id,
                        label: a.label,
                        subtitle: a.note.isNotEmpty
                            ? '${a.nativeLabel} · ${a.note}'
                            : a.nativeLabel,
                        leadingText: a.flag,
                      ),
                    )
                    .toList(),
                onChanged: (id) async {
                  await state.setAccent(id);
                  final defaultVoice = GoogleTtsService.defaultVoiceForAccent(
                    id,
                    state.googleModel,
                  );
                  await state.setGoogleVoice(defaultVoice);
                },
              ),
              const SizedBox(height: 16),
              Text('发音音色（免费层级）', style: TextStyle(fontSize: 13, color: p.textMuted)),
              const SizedBox(height: 8),
              LCSelect<String>(
                title: '选择发音音色',
                value: GoogleTtsService.resolveVoice(
                  state.accentId,
                  state.googleModel,
                  state.googleVoice,
                ),
                options: GoogleTtsService.voicesFor(
                  state.accentId,
                  state.googleModel,
                )
                    .map(
                      (v) => LCSelectOption<String>(
                        value: v.id,
                        label: v.label,
                        subtitle: '${v.gender}声 · ${v.id}',
                        icon: Icons.record_voice_over_rounded,
                      ),
                    )
                    .toList(),
                onChanged: (voiceId) => state.setGoogleVoice(voiceId),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Text(
                    '语速调节',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text),
                  ),
                  const Spacer(),
                  LCBadge(
                    text: '${(state.speechRate * 2).toStringAsFixed(1)}x',
                    color: p.primary,
                  ),
                ],
              ),
              Slider(
                value: state.speechRate,
                min: 0.32,
                max: 0.68,
                activeColor: p.primary,
                onChanged: (v) => state.setSpeechRate(v),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '自动朗读',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.text),
                    ),
                  ),
                  LCSwitch(
                    value: state.autoPlayAudio,
                    onChanged: state.setAutoPlayAudio,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '仅使用离线系统语音',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: p.text),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '关闭时使用 Google Cloud TTS 并自动缓存本地',
                          style: TextStyle(fontSize: 11, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  LCSwitch(
                    value: state.preferOfflineTts,
                    onChanged: state.setPreferOfflineTts,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LCButton(
                label: _playing ? '播放中...' : '试听',
                icon: Icons.volume_up_rounded,
                variant: LCButtonVariant.secondary,
                loading: _playing,
                expanded: true,
                onPressed: () => _preview(state),
              ),
              if (_status.isNotEmpty) ...[
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    _status,
                    style: TextStyle(fontSize: 12, color: p.textMuted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TutorialStep extends StatelessWidget {
  final String step;
  final String title;
  final String detail;

  const _TutorialStep({
    required this.step,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Text(
              step,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: p.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AppearanceSettingsPage extends StatelessWidget {
  const _AppearanceSettingsPage();

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();

    return _SettingsSubPageScaffold(
      title: '外观与主题',
      children: [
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
                  LCSelectOption(
                    value: ThemeMode.system,
                    label: '跟随系统',
                    icon: Icons.brightness_auto_rounded,
                  ),
                  LCSelectOption(
                    value: ThemeMode.light,
                    label: '浅色模式',
                    icon: Icons.light_mode_rounded,
                  ),
                  LCSelectOption(
                    value: ThemeMode.dark,
                    label: '深色模式',
                    icon: Icons.dark_mode_rounded,
                  ),
                ],
                onChanged: state.setThemeMode,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DataSettingsPage extends StatelessWidget {
  const _DataSettingsPage();

  Future<void> _exportJson(BuildContext context, AppState state) async {
    final jsonText = await state.database.exportProgressJson();
    if (!context.mounted) return;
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
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    await Clipboard.setData(ClipboardData(text: jsonText));
                    navigator.pop();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('已复制 JSON 备份到剪贴板')),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmReset(BuildContext context, AppState state) {
    final p = GlobalMeowPalette.of(context);
    showLCDialog<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '确认重置？',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
          ),
          const SizedBox(height: 8),
          Text(
            '这将清空所有 FSRS 复习进度与每日统计，操作不可撤销。',
            style: TextStyle(fontSize: 14, color: p.textSecondary),
          ),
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
                    navigator.pop();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('已重置所有学习进度')),
                    );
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
    final state = context.watch<AppState>();
    return _SettingsSubPageScaffold(
      title: '数据管理',
      children: [
        LCCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
          child: Column(
            children: [
              _SettingsNavTile(
                icon: Icons.download_rounded,
                title: '导出学习进度',
                subtitle: '生成本地 JSON 备份并复制',
                onTap: () => _exportJson(context, state),
              ),
              const Divider(indent: 58),
              const _AudioCacheTile(),
              const Divider(indent: 58),
              _SettingsNavTile(
                icon: Icons.restart_alt_rounded,
                title: '重置学习进度',
                subtitle: '清空复习历史并重新开始',
                iconColor: GlobalMeowColors.again,
                onTap: () => _confirmReset(context, state),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AudioCacheTile extends StatefulWidget {
  const _AudioCacheTile();

  @override
  State<_AudioCacheTile> createState() => _AudioCacheTileState();
}

class _AudioCacheTileState extends State<_AudioCacheTile> {
  String _subtitle = '查看占用大小并管理语音缓存';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final stats = await context.read<AppState>().audio.getCacheStats();
    if (!mounted) return;
    setState(() {
      _subtitle = stats.fileCount == 0
          ? '0 B · 暂无语音缓存'
          : '${stats.formattedSize} · 已缓存 ${stats.fileCount} 条';
    });
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsNavTile(
      icon: Icons.cleaning_services_rounded,
      iconColor: const Color(0xFF2E9C94),
      title: '清理缓存',
      subtitle: _subtitle,
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const _CacheSettingsPage()),
        );
        if (mounted) _refresh();
      },
    );
  }
}

class _CacheSettingsPage extends StatefulWidget {
  const _CacheSettingsPage();

  @override
  State<_CacheSettingsPage> createState() => _CacheSettingsPageState();
}

class _CacheSettingsPageState extends State<_CacheSettingsPage> {
  String _sizeText = '0 B';
  int _fileCount = 0;
  bool _loading = true;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final stats = await context.read<AppState>().audio.getCacheStats();
    if (!mounted) return;
    setState(() {
      _sizeText = stats.formattedSize;
      _fileCount = stats.fileCount;
      _loading = false;
    });
  }

  Future<void> _clear() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    final messenger = ScaffoldMessenger.of(context);
    await context.read<AppState>().audio.clearCache();
    await _refresh();
    if (!mounted) return;
    setState(() => _clearing = false);
    messenger.showSnackBar(const SnackBar(content: Text('已清理全部语音缓存')));
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return _SettingsSubPageScaffold(
      title: '清理缓存',
      children: [
        LCCard(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFF2E9C94).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cleaning_services_rounded,
                  size: 28,
                  color: Color(0xFF2E9C94),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _loading ? '...' : _sizeText,
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _loading ? '正在统计缓存...' : '已缓存 $_fileCount 条本地语音 MP3',
                style: TextStyle(fontSize: 13, color: p.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LCButton(
          label: _clearing
              ? '正在清理...'
              : _fileCount == 0
                  ? '暂无可清理缓存'
                  : '清理缓存',
          icon: Icons.delete_sweep_rounded,
          variant: _fileCount == 0 ? LCButtonVariant.secondary : LCButtonVariant.danger,
          loading: _clearing,
          expanded: true,
          onPressed: _fileCount == 0 || _clearing ? null : _clear,
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            '清理仅移除本地缓存的语音 MP3 文件，不会影响你的词库与任何 FSRS 学习进度。',
            style: TextStyle(fontSize: 12, color: p.textMuted, height: 1.5),
          ),
        ),
      ],
    );
  }
}

class _AboutSettingsPage extends StatefulWidget {
  final String appVersion;
  const _AboutSettingsPage({required this.appVersion});

  @override
  State<_AboutSettingsPage> createState() => _AboutSettingsPageState();
}

class _AboutSettingsPageState extends State<_AboutSettingsPage> {
  bool _checkingUpdate = false;

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      final result = await UpdaterService.checkLatestRelease();
      if (!mounted) return;
      showLCDialog<void>(
        context: context,
        child: _UpdateDialogContent(result: result),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final hasMedal = context.select<AppState, bool>((s) => s.hasStreakMedal);

    return _SettingsSubPageScaffold(
      title: '关于与更新',
      children: [
        LCCard(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
          child: Column(
            children: [
              GlobalMeowMascotIcon(
                size: 72,
                borderRadius: 20,
                hasMedal: hasMedal,
              ),
              const SizedBox(height: 12),
              Text(
                '歪果喵 GlobalMeow',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.text),
              ),
              const SizedBox(height: 4),
              Text(
                'v${widget.appVersion} · 一起学外语 ✨🐾',
                style: TextStyle(fontSize: 13, color: p.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LCCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
          child: Column(
            children: [
              if (UpdaterService.enableSelfUpdate) ...[
                _SettingsNavTile(
                  icon: Icons.system_update_rounded,
                  title: '检查版本更新',
                  subtitle: '当前版本 v${widget.appVersion} · GitHub Releases',
                  trailing: _checkingUpdate
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _checkForUpdates,
                ),
                const Divider(indent: 58),
              ],
              _SettingsNavTile(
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

class _SettingsNavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color? iconColor;
  final Widget? trailing;
  final VoidCallback onTap;

  const _SettingsNavTile({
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (iconColor ?? p.primary).withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: iconColor ?? p.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textMuted),
                    ),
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
