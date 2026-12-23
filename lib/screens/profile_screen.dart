import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../state/app_state.dart';
import 'account_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color _diamondColor = Color(0xFF0EA5E9);
  bool _uploadingAvatar = false;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickAndUploadAvatar(AppState state) async {
    if (_uploadingAvatar) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (file == null) return;
    setState(() => _uploadingAvatar = true);
    try {
      final bytes = await file.readAsBytes();
      await state.cloud.uploadAvatar(bytes, file.name);
      state.notifyCloudChanged();
      _toast('头像已更新');
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  String _formatExpireDate(int? expiresAtMs, String planCode, bool isDiamond) {
    if (!isDiamond) return '未开通钻石会员';
    if (planCode == 'lifetime' || expiresAtMs == null) return '永久有效';
    final dt = DateTime.fromMillisecondsSinceEpoch(expiresAtMs).toLocal();
    return '有效期至 ${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _formatLastSync(int ms) {
    if (ms <= 0) return '云同步已开启';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '自动同步正常 · $hh:$mm';
  }

  Future<void> _showDiamondRedeemDialog(AppState state) async {
    final keyCtrl = TextEditingController();
    bool dialogBusy = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final p = GlobalMeowPalette.of(ctx);
            final user = state.cloud.user;
            final isDiamond = state.cloud.isVip;
            final expireText = user != null
                ? _formatExpireDate(
                    user.subscription.expiresAtMs,
                    user.subscription.planCode,
                    isDiamond,
                  )
                : '未开通钻石会员';

            return AlertDialog(
              backgroundColor: p.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(GlobalMeowRadii.xl),
              ),
              title: Row(
                children: [
                  Icon(
                    isDiamond ? Icons.diamond_rounded : Icons.diamond_outlined,
                    color: isDiamond ? _diamondColor : p.textMuted,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isDiamond ? '钻石会员与续期' : '兑换钻石会员',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: p.text,
                      ),
                    ),
                  ),
                  if (user != null)
                    LCBadge(
                      text: user.subscription.displayLabel,
                      color: isDiamond ? _diamondColor : p.textMuted,
                    ),
                ],
              ),
              content: SizedBox(
                width: 380,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isDiamond
                          ? '$expireText · 输入新卡密可自动叠加天数'
                          : '当前为普通用户，输入卡密兑换钻石会员即可解锁云端语音引擎与全部尊享权益。',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: p.textMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: keyCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.characters,
                      style: TextStyle(
                        fontSize: 14,
                        color: p.text,
                        letterSpacing: 0.6,
                      ),
                      decoration: InputDecoration(
                        hintText: '输入钻石会员卡密（例如 GM-XXXX-XXXX-XXXX）',
                        hintStyle: TextStyle(fontSize: 13, color: p.textMuted),
                        filled: true,
                        fillColor: p.surfaceAlt,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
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
                      ),
                    ),
                    if (dialogError != null && dialogError!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        dialogError!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: GlobalMeowColors.again,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              actions: [
                TextButton(
                  onPressed: dialogBusy
                      ? null
                      : () async {
                          setDialogState(() {
                            dialogBusy = true;
                            dialogError = null;
                          });
                          try {
                            await state.cloud.fetchMe();
                            state.notifyCloudChanged();
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            _toast(
                              state.cloud.isVip
                                  ? '钻石会员状态已生效！'
                                  : '当前账号暂未开通钻石会员',
                            );
                          } catch (e) {
                            setDialogState(() => dialogError = '$e');
                          } finally {
                            if (ctx.mounted) {
                              setDialogState(() => dialogBusy = false);
                            }
                          }
                        },
                  child: const Text('刷新状态'),
                ),
                TextButton(
                  onPressed: dialogBusy ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('取消'),
                ),
                LCButton(
                  label: '立即兑换',
                  icon: Icons.diamond_rounded,
                  loading: dialogBusy,
                  onPressed: dialogBusy
                      ? null
                      : () async {
                          final code = keyCtrl.text.trim();
                          if (code.isEmpty) {
                            setDialogState(() => dialogError = '请输入钻石会员兑换卡密');
                            return;
                          }
                          setDialogState(() {
                            dialogBusy = true;
                            dialogError = null;
                          });
                          try {
                            await state.cloud.redeemVipKey(code);
                            state.notifyCloudChanged();
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            _toast('钻石会员兑换成功！');
                          } catch (e) {
                            setDialogState(() => dialogError = '$e');
                          } finally {
                            if (ctx.mounted) {
                              setDialogState(() => dialogBusy = false);
                            }
                          }
                        },
                ),
              ],
            );
          },
        );
      },
    );
    keyCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final user = state.cloud.user;
    final isDiamond = state.cloud.isVip;
    final summary = state.summary;
    final activeBook = state.activeWordbook;

    final learned = summary?.learnedWords ?? 0;
    final mastered = summary?.masteredWords ?? 0;
    final learning = (learned - mastered).clamp(0, 999999);
    final streak = summary?.streakDays ?? 0;
    final todayDone = (summary?.today.newCount ?? 0) + (summary?.today.reviewCount ?? 0);
    final totalWords = summary?.totalWords ?? 0;
    final masteryRatio = totalWords <= 0 ? 0.0 : (mastered / totalWords).clamp(0.0, 1.0);

    final avatarUrl = (user != null && user.avatarUrl.isNotEmpty)
        ? state.cloud.fullAvatarUrl(user.avatarUrl)
        : '';

    return Scaffold(
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            children: [
              // Top social-style header
              Row(
                children: [
                  Text(
                    '个人中心',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: p.text,
                    ),
                  ),
                  const Spacer(),
                  if (state.hasStreakMedal)
                    LCBadge(
                      text: '🏆 传说连续 $streak 天',
                      color: GlobalMeowColors.hard,
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Social profile hero card
              LCCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: () => _pickAndUploadAvatar(state),
                          child: Stack(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: isDiamond
                                      ? const LinearGradient(
                                          colors: [
                                            Color(0xFF38BDF8),
                                            Color(0xFF6366F1),
                                          ],
                                        )
                                      : null,
                                  border: isDiamond
                                      ? null
                                      : Border.all(color: p.border, width: 1.5),
                                ),
                                child: CircleAvatar(
                                  radius: 36,
                                  backgroundColor: p.primarySoft,
                                  backgroundImage: avatarUrl.isNotEmpty
                                      ? NetworkImage(avatarUrl)
                                      : null,
                                  child: _uploadingAvatar
                                      ? SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: p.primary,
                                          ),
                                        )
                                      : avatarUrl.isEmpty
                                          ? Text(
                                              (user?.nickname.isNotEmpty ?? false)
                                                  ? user!.nickname.characters.first
                                                  : '喵',
                                              style: TextStyle(
                                                fontSize: 24,
                                                fontWeight: FontWeight.w800,
                                                color: p.primary,
                                              ),
                                            )
                                          : null,
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: p.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: p.surface, width: 2),
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt_rounded,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      user?.nickname.isNotEmpty == true
                                          ? user!.nickname
                                          : '歪果喵学员',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: p.text,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => _showDiamondRedeemDialog(state),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDiamond
                                            ? _diamondColor.withValues(alpha: 0.14)
                                            : p.surfaceAlt,
                                        borderRadius: BorderRadius.circular(
                                          GlobalMeowRadii.pill,
                                        ),
                                        border: Border.all(
                                          color: isDiamond
                                              ? _diamondColor.withValues(alpha: 0.5)
                                              : p.border,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isDiamond
                                                ? Icons.diamond_rounded
                                                : Icons.diamond_outlined,
                                            size: 13,
                                            color: isDiamond
                                                ? _diamondColor
                                                : p.textMuted,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            isDiamond
                                                ? (user?.subscription.planCode ==
                                                        'lifetime'
                                                    ? '永久钻石'
                                                    : '钻石会员')
                                                : '普通用户',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: isDiamond
                                                  ? _diamondColor
                                                  : p.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                (user?.bio.trim().isNotEmpty == true)
                                    ? user!.bio.trim()
                                    : '每天一点点，把英语变成自然习惯',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: p.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                              if (user != null) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.cloud_done_rounded,
                                      size: 13,
                                      color: state.isSyncing
                                          ? p.primary
                                          : GlobalMeowColors.good,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        state.isSyncing
                                            ? '正在同步...'
                                            : _formatLastSync(
                                                state.cloud.lastSyncAtMs,
                                              ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: p.textMuted,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    GestureDetector(
                                      onTap: () {
                                        Clipboard.setData(
                                          ClipboardData(text: user.id),
                                        );
                                        _toast('已复制用户 ID');
                                      },
                                      child: Text(
                                        '复制 ID',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: p.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: LCButton(
                            label: '编辑资料',
                            icon: Icons.edit_rounded,
                            variant: LCButtonVariant.secondary,
                            expanded: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const AccountScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: LCButton(
                            label: isDiamond ? '续期钻石会员' : '兑换钻石会员',
                            icon: Icons.diamond_rounded,
                            expanded: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            onPressed: () => _showDiamondRedeemDialog(state),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Diamond Membership status card
              LCCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _diamondColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                      ),
                      child: Icon(
                        isDiamond
                            ? Icons.diamond_rounded
                            : Icons.diamond_outlined,
                        color: _diamondColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isDiamond
                                ? (user?.subscription.displayLabel ?? '钻石会员')
                                : '歪果喵钻石会员',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: p.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user != null
                                ? _formatExpireDate(
                                    user.subscription.expiresAtMs,
                                    user.subscription.planCode,
                                    isDiamond,
                                  )
                                : '未开通钻石会员',
                            style: TextStyle(fontSize: 12, color: p.textMuted),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _showDiamondRedeemDialog(state),
                      child: Text(
                        isDiamond ? '续期' : '去兑换',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _diamondColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // My vocabulary mastery card
              LCCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '我的单词掌握情况',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: p.text,
                          ),
                        ),
                        const Spacer(),
                        if (activeBook != null)
                          Text(
                            activeBook.title,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.primary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _ProfileMetric(
                          value: '$mastered',
                          label: '已掌握',
                          color: GlobalMeowColors.good,
                        ),
                        _ProfileMetric(
                          value: '$learning',
                          label: '学习中',
                          color: p.primary,
                        ),
                        _ProfileMetric(
                          value: '$streak天',
                          label: '连续打卡',
                          color: GlobalMeowColors.hard,
                        ),
                        _ProfileMetric(
                          value: '$todayDone',
                          label: '今日完成',
                          color: _diamondColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          '总词库掌握进度',
                          style: TextStyle(fontSize: 12, color: p.textMuted),
                        ),
                        const Spacer(),
                        Text(
                          '$mastered / $totalWords',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LCProgressBar(value: masteryRatio, height: 7),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Prominent Settings button below profile
              LCCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: p.primarySoft,
                            borderRadius: BorderRadius.circular(
                              GlobalMeowRadii.md,
                            ),
                          ),
                          child: Icon(
                            Icons.settings_rounded,
                            size: 20,
                            color: p.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '设置',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: p.text,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '学习目标 · 语音与口音 · 语音引擎 · 外观与数据',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: p.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileMetric extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _ProfileMetric({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: p.textMuted),
          ),
        ],
      ),
    );
  }
}
