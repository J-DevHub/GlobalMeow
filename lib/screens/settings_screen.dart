import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../domain/tts_provider.dart';
import '../services/google_tts_service.dart';
import '../services/updater_service.dart';
import '../state/app_state.dart';
import 'account_screen.dart';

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

              const _SectionLabel('账号与社交'),
              LCCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: _SettingsNavTile(
                  icon: Icons.cloud_sync_rounded,
                  iconColor: p.primary,
                  title: state.cloud.isLoggedIn && state.cloud.user != null
                      ? state.cloud.user!.nickname
                      : '账号与云同步',
                  subtitle: state.cloud.isLoggedIn && state.cloud.user != null
                      ? '自动云同步已开启 · 点击管理资料与会员'
                      : '登录注册 · 头像资料 · 多端自动同步',
                  trailing: state.cloud.isLoggedIn && state.cloud.user != null
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: state.cloud.isVip
                                ? const Color(0xFFD97706).withValues(alpha: 0.14)
                                : p.surfaceAlt,
                            borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                            border: Border.all(
                              color: state.cloud.isVip
                                  ? const Color(0xFFD97706).withValues(alpha: 0.45)
                                  : p.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                state.cloud.isVip
                                    ? Icons.workspace_premium_rounded
                                    : Icons.workspace_premium_outlined,
                                size: 13,
                                color: state.cloud.isVip
                                    ? const Color(0xFFD97706)
                                    : p.textMuted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                state.cloud.isVip ? 'VIP' : '非VIP',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: state.cloud.isVip
                                      ? const Color(0xFFD97706)
                                      : p.textMuted,
                                ),
                              ),
                            ],
                          ),
                        )
                      : null,
                  onTap: () => _push(const AccountScreen()),
                ),
              ),

              const SizedBox(height: 20),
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
                      subtitle: '${state.activeAccent.flag} ${state.activeAccent.label} · ${(state.speechRate * 2).toStringAsFixed(1)}x',
                      onTap: () => _push(const _AudioSettingsPage()),
                    ),
                    const Divider(indent: 58),
                    _SettingsNavTile(
                      icon: Icons.graphic_eq_rounded,
                      iconColor: const Color(0xFF6366F1),
                      title: '语音引擎',
                      subtitle: state.useCloudTts
                          ? '云端语音引擎优先'
                          : state.customTtsProviders.any((e) => e.enabled)
                              ? '自定义 TTS (${state.customTtsProviders.where((e) => e.enabled).length} 个已启用)'
                              : '离线系统语音',
                      onTap: () => _push(const _TtsEngineSettingsPage()),
                    ),
                    const Divider(indent: 58),
                    _SettingsNavTile(
                      icon: Icons.lan_rounded,
                      iconColor: const Color(0xFF0EA5E9),
                      title: '网络代理',
                      subtitle: state.proxyUrl.isNotEmpty ? state.proxyUrl : '未配置（直连 / 系统 VPN）',
                      onTap: () => _push(const _ProxySettingsPage()),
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
                      subtitle: '清理语音缓存 · 重置学习进度',
                      onTap: () => _push(const _DataSettingsPage()),
                    ),
                    const Divider(indent: 58),
                    _SettingsNavTile(
                      icon: Icons.info_rounded,
                      iconColor: const Color(0xFF5B8DEF),
                      title: '关于与更新',
                      subtitle: '歪果喵 v$_appVersion · 检查版本更新',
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
            '拖动滑块后点击右上角「保存」生效，并会同步调整当日学习清单。每日达标（新学与复习总量 ≥ 每日新学目标）后会计入连续打卡，连续达标 14 天即可点亮金色传说歪果喵图标与桌面图标，一旦中断立即恢复普通版。',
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
              Text('发音音色', style: TextStyle(fontSize: 13, color: p.textMuted)),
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

class _TtsEngineSettingsPage extends StatefulWidget {
  const _TtsEngineSettingsPage();

  @override
  State<_TtsEngineSettingsPage> createState() => _TtsEngineSettingsPageState();
}

class _TtsEngineSettingsPageState extends State<_TtsEngineSettingsPage> {
  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  InputDecoration _inputDec(GlobalMeowPalette p, String hint, {Widget? suffix}) {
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
      suffixIcon: suffix,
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
                    'Google Cloud TTS 申请说明',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'WaveNet 模型每月包含 400 万字符免费额度，Neural2 每月 100 万字符免费，搭配本地 MP3 缓存，个人背单词完全够用。',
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
              detail: '在「API 和服务 → 凭据」点击「创建凭据 → API 密钥」，复制生成的密钥粘贴到下方。',
            ),
            const _TutorialStep(
              step: '4',
              title: '配置网络代理（如需要）',
              detail: '如网络环境无法直连 Google，请前往「设置 → 网络代理」填写本地 HTTP 代理或开启系统 VPN。',
            ),
            const SizedBox(height: 14),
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

  Future<void> _showProviderEditor(
    AppState state, {
    TtsProviderEntry? editing,
    int? editIndex,
  }) async {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final keyCtrl = TextEditingController(text: editing?.apiKey ?? '');
    String provider = editing?.provider ?? 'google';
    String model = editing?.model ?? GoogleTtsModelOption.defaultModel;
    bool obscure = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final p = GlobalMeowPalette.of(ctx);
            return AlertDialog(
              backgroundColor: p.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(GlobalMeowRadii.xl),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      editing == null ? '添加自定义 TTS' : '编辑自定义 TTS',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.text),
                    ),
                  ),
                  GestureDetector(
                    onTap: _showGoogleTutorialDialog,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.help_outline_rounded, size: 17, color: p.primary),
                        const SizedBox(width: 3),
                        Text('教程', style: TextStyle(fontSize: 12, color: p.primary, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('服务商', style: TextStyle(fontSize: 12.5, color: p.textMuted)),
                      const SizedBox(height: 6),
                      LCSelect<String>(
                        title: '选择 TTS 服务商',
                        value: provider,
                        options: TtsProviderOption.all
                            .map((o) => LCSelectOption<String>(
                                  value: o.id,
                                  label: o.label,
                                  icon: Icons.graphic_eq_rounded,
                                ))
                            .toList(),
                        onChanged: (v) => setDialogState(() => provider = v),
                      ),
                      const SizedBox(height: 12),
                      Text('名称备注', style: TextStyle(fontSize: 12.5, color: p.textMuted)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: nameCtrl,
                        style: TextStyle(fontSize: 14, color: p.text),
                        decoration: _inputDec(p, '例如 Google Key #1'),
                      ),
                      const SizedBox(height: 12),
                      Text('语音模型', style: TextStyle(fontSize: 12.5, color: p.textMuted)),
                      const SizedBox(height: 6),
                      LCSelect<String>(
                        title: '选择语音模型',
                        value: model,
                        options: GoogleTtsModelOption.all
                            .map((m) => LCSelectOption<String>(
                                  value: m.id,
                                  label: m.label,
                                  subtitle: m.subtitle,
                                  icon: Icons.graphic_eq_rounded,
                                ))
                            .toList(),
                        onChanged: (v) => setDialogState(() => model = v),
                      ),
                      const SizedBox(height: 12),
                      Text('API Key', style: TextStyle(fontSize: 12.5, color: p.textMuted)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: keyCtrl,
                        obscureText: obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: TextStyle(fontSize: 14, color: p.text),
                        decoration: _inputDec(
                          p,
                          '粘贴 API Key（自动加密云同步）',
                          suffix: IconButton(
                            icon: Icon(
                              obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                              size: 20,
                              color: p.textMuted,
                            ),
                            onPressed: () => setDialogState(() => obscure = !obscure),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('取消'),
                ),
                LCButton(
                  label: '保存',
                  icon: Icons.check_rounded,
                  onPressed: () async {
                    final apiKey = keyCtrl.text.trim();
                    if (apiKey.isEmpty) {
                      _toast('请填写 API Key');
                      return;
                    }
                    final list = List<TtsProviderEntry>.of(state.customTtsProviders);
                    final name = nameCtrl.text.trim().isNotEmpty
                        ? nameCtrl.text.trim()
                        : '${TtsProviderOption.labelOf(provider)} #${list.length + 1}';
                    final entry = TtsProviderEntry(
                      id: editing?.id ?? 'tts_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
                      name: name,
                      provider: provider,
                      enabled: editing?.enabled ?? true,
                      apiKey: apiKey,
                      model: model,
                      voice: editing?.voice ?? '',
                      endpoint: editing?.endpoint ?? '',
                    );
                    if (editIndex != null && editIndex >= 0 && editIndex < list.length) {
                      list[editIndex] = entry;
                    } else {
                      list.add(entry);
                    }
                    await state.saveCustomTtsProviders(list);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    _toast(editing == null ? '已添加并同步自定义 TTS' : '已更新并同步自定义 TTS');
                  },
                ),
              ],
            );
          },
        );
      },
    );
    nameCtrl.dispose();
    keyCtrl.dispose();
  }

  Future<void> _moveProvider(AppState state, int idx, int delta) async {
    final target = idx + delta;
    final list = List<TtsProviderEntry>.of(state.customTtsProviders);
    if (target < 0 || target >= list.length) return;
    final item = list.removeAt(idx);
    list.insert(target, item);
    await state.saveCustomTtsProviders(list);
  }

  Future<void> _toggleProvider(AppState state, int idx, bool enabled) async {
    final list = List<TtsProviderEntry>.of(state.customTtsProviders);
    list[idx] = list[idx].copyWith(enabled: enabled);
    await state.saveCustomTtsProviders(list);
  }

  Future<void> _deleteProvider(AppState state, int idx) async {
    final list = List<TtsProviderEntry>.of(state.customTtsProviders);
    final name = list[idx].name;
    list.removeAt(idx);
    await state.saveCustomTtsProviders(list);
    _toast('已删除 $name');
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final isVip = state.cloud.isVip;
    final providers = state.customTtsProviders;

    return _SettingsSubPageScaffold(
      title: '语音引擎',
      children: [
        // 1. Cloud TTS (Diamond VIP toggle, no promotional banner)
        LCCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.cloud_rounded, size: 21, color: Color(0xFF7C3AED)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '云端语音引擎',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                            border: Border.all(
                              color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.diamond_rounded, size: 12, color: Color(0xFF7C3AED)),
                              SizedBox(width: 3),
                              Text(
                                '钻石会员',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF7C3AED),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '开启后优先使用服务端代发语音，无需配置代理',
                      style: TextStyle(fontSize: 11.5, color: p.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              LCSwitch(
                value: isVip && state.useCloudTts,
                onChanged: (v) async {
                  if (!isVip) {
                    _toast('仅钻石会员可用');
                    return;
                  }
                  await state.setUseCloudTts(v);
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. Custom TTS Providers (Add / Reorder Priority / Toggle / Auto Cloud Sync)
        LCCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '自定义 TTS',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '按从上到下顺序优先调用，配置自动加密云同步',
                          style: TextStyle(fontSize: 11.5, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  LCButton(
                    label: '添加',
                    icon: Icons.add_rounded,
                    onPressed: () => _showProviderEditor(state),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (providers.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '暂未添加自定义语音引擎',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textSecondary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '支持添加多个不同 API Key，并自由调整优先级',
                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                      ),
                    ],
                  ),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < providers.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.surfaceAlt,
                          borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                          border: Border.all(color: p.border),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p.surface,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        providers[i].name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: p.text,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${TtsProviderOption.labelOf(providers[i].provider)} · ${providers[i].model}',
                                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                LCSwitch(
                                  value: providers[i].enabled,
                                  onChanged: (v) => _toggleProvider(state, i, v),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: '上移优先级',
                                  onPressed: i == 0 ? null : () => _moveProvider(state, i, -1),
                                  icon: Icon(Icons.arrow_upward_rounded, size: 18, color: i == 0 ? p.border : p.textSecondary),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: '下移优先级',
                                  onPressed: i == providers.length - 1 ? null : () => _moveProvider(state, i, 1),
                                  icon: Icon(Icons.arrow_downward_rounded, size: 18, color: i == providers.length - 1 ? p.border : p.textSecondary),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: '编辑',
                                  onPressed: () => _showProviderEditor(state, editing: providers[i], editIndex: i),
                                  icon: Icon(Icons.edit_outlined, size: 18, color: p.textSecondary),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: '删除',
                                  onPressed: () => _deleteProvider(state, i),
                                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: GlobalMeowColors.again),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. Built-in Offline TTS Fallback explanation
        LCCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.phone_android_rounded, size: 20, color: p.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '离线系统语音（默认兜底）',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.text),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '当云端语音引擎与自定义 TTS 均未启用、或当前无网络连接时，系统会自动使用设备内置的离线 TTS 朗读，无需任何配置。',
                      style: TextStyle(fontSize: 12, color: p.textMuted, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProxySettingsPage extends StatefulWidget {
  const _ProxySettingsPage();

  @override
  State<_ProxySettingsPage> createState() => _ProxySettingsPageState();
}

class _ProxySettingsPageState extends State<_ProxySettingsPage> {
  late final TextEditingController _proxyController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _proxyController = TextEditingController(text: context.read<AppState>().proxyUrl);
  }

  @override
  void dispose() {
    _proxyController.dispose();
    super.dispose();
  }

  Future<void> _save(AppState state) async {
    if (_saving) return;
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

    setState(() => _saving = true);
    await state.setProxyUrl(proxyText);
    if (!mounted) return;
    setState(() => _saving = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(proxyText.isNotEmpty ? '已保存网络代理配置' : '已清空网络代理配置'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();

    return _SettingsSubPageScaffold(
      title: '网络代理',
      children: [
        LCCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'HTTP 代理地址（可选）',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text),
              ),
              const SizedBox(height: 6),
              Text(
                '仅在调用自定义海外 TTS 服务（如 Google Cloud TTS）且未开启系统全局 VPN 时需要填写；使用服务端云端语音引擎时无需代理。',
                style: TextStyle(fontSize: 12, color: p.textMuted, height: 1.45),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _proxyController,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                style: TextStyle(fontSize: 14, color: p.text),
                decoration: InputDecoration(
                  hintText: '留空走系统 VPN，或填 127.0.0.1:10809',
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
                  suffixIcon: _proxyController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear_rounded, size: 18, color: p.textMuted),
                          onPressed: () => setState(() => _proxyController.clear()),
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              LCButton(
                label: _saving ? '保存中...' : '保存代理配置',
                icon: Icons.check_rounded,
                loading: _saving,
                expanded: true,
                onPressed: () => _save(state),
              ),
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
        barrierDismissible: false,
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
              if (UpdaterService.enableSelfUpdate)
                _SettingsNavTile(
                  icon: Icons.system_update_rounded,
                  title: '检查版本更新',
                  subtitle: '当前版本 v${widget.appVersion} · 点击检查最新版本',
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

    return PopScope(
      canPop: !_downloading,
      child: Column(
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
                : '暂无可用更新包，当前版本为 v${r.currentVersion}',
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
              _phase == 'installing' ? '正在调起系统安装器...' : '正在下载更新包... $_progress%（请勿退出，完成后自动安装）',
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
              if (!_downloading)
                Expanded(
                  child: LCButton(
                    label: '关闭',
                    variant: LCButtonVariant.ghost,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              if (r.hasUpdate && apk != null) ...[
                if (!_downloading) const SizedBox(width: 10),
                Expanded(
                  child: LCButton(
                    label: _downloading ? '下载中 $_progress%...' : '立即更新',
                    loading: _downloading,
                    onPressed: _downloading ? null : () => _startUpdate(apk.downloadUrl),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
