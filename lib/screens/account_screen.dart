import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../state/app_state.dart';
import '../widgets/legal_doc_dialog.dart';

class AccountScreen extends StatefulWidget {
  /// When true, renders as the full-screen VIP access gate (no back button).
  final bool isGate;

  const AccountScreen({super.key, this.isGate = false});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  // 0 = login, 1 = register, 2 = reset password
  int _mode = 0;
  bool _busy = false;
  bool _obscurePass = true;
  bool _agreedPrivacy = false;
  int _cooldown = 0;
  Timer? _timer;

  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  bool _lbVisible = true;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _syncProfileControllers(state);
  }

  void _syncProfileControllers(AppState state) {
    final u = state.cloud.user;
    if (u != null) {
      _nickCtrl.text = u.nickname;
      _bioCtrl.text = u.bio;
      _lbVisible = u.leaderboardVisible;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _codeCtrl.dispose();
    _nickCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldown <= 1) {
        t.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown -= 1);
      }
    });
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _sendCode(AppState state) async {
    if (_cooldown > 0 || _busy) return;
    setState(() => _busy = true);
    try {
      final msg = await state.cloud.sendEmailCode(
        _emailCtrl.text,
        purpose: _mode == 2 ? 'reset_password' : 'register',
      );
      _startCooldown();
      _toast(msg);
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitAuth(AppState state) async {
    if (_busy) return;
    if ((_mode == 0 || _mode == 1) && !_agreedPrivacy) {
      _toast('请先阅读并勾选同意《隐私政策》');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_mode == 0) {
        await state.cloud.login(email: _emailCtrl.text, password: _passCtrl.text);
        _syncProfileControllers(state);
        state.onAuthChanged();
        _toast('登录成功');
      } else if (_mode == 1) {
        await state.cloud.register(
          email: _emailCtrl.text,
          password: _passCtrl.text,
          code: _codeCtrl.text,
          nickname: _nickCtrl.text,
        );
        _syncProfileControllers(state);
        state.onAuthChanged();
        _toast('注册并登录成功');
      } else {
        await state.cloud.resetPassword(
          email: _emailCtrl.text,
          code: _codeCtrl.text,
          newPassword: _passCtrl.text,
        );
        _toast('密码已重置，请使用新密码登录');
        if (mounted) setState(() => _mode = 0);
      }
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndUploadAvatar(AppState state) async {
    if (_busy) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await file.readAsBytes();
      await state.cloud.uploadAvatar(bytes, file.name);
      state.notifyCloudChanged();
      _toast('头像已更新');
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveProfile(AppState state) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await state.cloud.updateProfile(
        nickname: _nickCtrl.text,
        bio: _bioCtrl.text,
        leaderboardVisible: _lbVisible,
      );
      state.notifyCloudChanged();
      _toast('个人资料已保存');
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatExpireDate(int? expiresAtMs, String planCode, bool isVip) {
    if (!isVip) return '未开通钻石会员';
    if (planCode == 'lifetime' || expiresAtMs == null) return '永久有效';
    final dt = DateTime.fromMillisecondsSinceEpoch(expiresAtMs).toLocal();
    return '有效期至 ${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _formatLastSync(int ms) {
    if (ms <= 0) return '已开启自动同步';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '自动同步正常 · 最近同步 $hh:$mm:$ss';
  }

  InputDecoration _dec(GlobalMeowPalette p, String hint, {Widget? suffix}) {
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

  Widget _buildVipStatusChip(GlobalMeowPalette p, AppState state, bool isVip) {
    final user = state.cloud.user!;
    const diamondColor = Color(0xFF0EA5E9);
    final label = isVip
        ? (user.subscription.planCode == 'lifetime' ? '永久钻石' : '钻石会员')
        : '普通用户';
    return GestureDetector(
      onTap: () => _showVipRedeemDialog(state),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isVip
              ? diamondColor.withValues(alpha: 0.14)
              : p.surfaceAlt,
          borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
          border: Border.all(
            color: isVip
                ? diamondColor.withValues(alpha: 0.5)
                : p.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isVip
                  ? Icons.diamond_rounded
                  : Icons.diamond_outlined,
              size: 14,
              color: isVip ? diamondColor : p.textMuted,
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isVip ? diamondColor : p.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showVipRedeemDialog(AppState state) async {
    final keyCtrl = TextEditingController();
    bool dialogBusy = false;
    String? dialogError;
    const diamondColor = Color(0xFF0EA5E9);

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final p = GlobalMeowPalette.of(ctx);
            final user = state.cloud.user;
            final isVip = state.cloud.isVip;
            final expireText = user != null
                ? _formatExpireDate(
                    user.subscription.expiresAtMs,
                    user.subscription.planCode,
                    isVip,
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
                    isVip
                        ? Icons.diamond_rounded
                        : Icons.diamond_outlined,
                    color: isVip ? diamondColor : p.textMuted,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isVip ? '钻石会员与续期' : '兑换钻石会员',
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
                      color: isVip ? diamondColor : p.textMuted,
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
                      isVip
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
                      decoration: _dec(p, '输入钻石会员卡密（例如 GM-XXXX-XXXX-XXXX）'),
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
                            _syncProfileControllers(state);
                            state.notifyCloudChanged();
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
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
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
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

  Future<void> _showDeleteAccountDialog(AppState state) async {
    bool deleting = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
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
                  const Icon(Icons.warning_amber_rounded, color: GlobalMeowColors.again, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '确认永久删除账号？',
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
                width: 390,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: GlobalMeowColors.again.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                        border: Border.all(
                          color: GlobalMeowColors.again.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        '删除账号后，服务端将立即且永久清除您的全部信息，包括账号资料、云端同步进度以及已开通的会员权益信息，均不可恢复。请您谨慎确认！',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.55,
                          fontWeight: FontWeight.w600,
                          color: p.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text.rich(
                      TextSpan(
                        style: TextStyle(fontSize: 12.5, color: p.textMuted, height: 1.5),
                        children: [
                          const TextSpan(text: '了解详细清除范围与规则，请点击查看 '),
                          TextSpan(
                            text: '《账号删除说明》',
                            style: TextStyle(
                              color: p.primary,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                              decorationColor: p.primary,
                            ),
                            recognizer: TapGestureRecognizer()
                              ..onTap = () {
                                showLegalDocDialog(
                                  ctx,
                                  title: '《账号删除说明》',
                                  isDeletion: true,
                                );
                              },
                          ),
                        ],
                      ),
                    ),
                    if (dialogError != null && dialogError!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        dialogError!,
                        style: const TextStyle(fontSize: 12, color: GlobalMeowColors.again),
                      ),
                    ],
                  ],
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              actions: [
                TextButton(
                  onPressed: deleting ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('取消'),
                ),
                LCButton(
                  label: deleting ? '正在清除...' : '确认永久删除',
                  variant: LCButtonVariant.danger,
                  loading: deleting,
                  onPressed: deleting
                      ? null
                      : () async {
                          setDialogState(() {
                            deleting = true;
                            dialogError = null;
                          });
                          try {
                            await state.cloud.deleteAccount();
                            state.onAuthChanged();
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
                            _toast('账号及云端所有数据已永久清除');
                            if (mounted && !widget.isGate && Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() {
                                deleting = false;
                                dialogError = '$e';
                              });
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
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final user = state.cloud.user;
    final loggedIn = state.cloud.isLoggedIn && user != null;
    final isVip = state.cloud.isVip;

    return Scaffold(
      appBar: widget.isGate
          ? null
          : AppBar(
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
                '个人资料',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
              ),
            ),
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 30),
            children: [
              if (widget.isGate) ...[
                const SizedBox(height: 12),
                Center(
                  child: GlobalMeowMascotIcon(
                    size: 74,
                    borderRadius: 22,
                    hasMedal: isVip,
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    '欢迎来到歪果喵',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: p.text,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    '请先登录或注册账号，即可开始背单词与多端同步',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: p.textMuted),
                  ),
                ),
                const SizedBox(height: 20),
              ],

              if (!loggedIn) ...[
                LCCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        children: [
                          LCChip(label: '登录', selected: _mode == 0, onTap: () => setState(() => _mode = 0)),
                          LCChip(label: '注册账号', selected: _mode == 1, onTap: () => setState(() => _mode = 1)),
                          LCChip(label: '忘记密码', selected: _mode == 2, onTap: () => setState(() => _mode = 2)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        style: TextStyle(fontSize: 14, color: p.text),
                        decoration: _dec(p, '邮箱地址'),
                      ),
                      if (_mode == 1) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _nickCtrl,
                          style: TextStyle(fontSize: 14, color: p.text),
                          decoration: _dec(p, '昵称（可选）'),
                        ),
                      ],
                      if (_mode != 0) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _codeCtrl,
                                keyboardType: TextInputType.number,
                                style: TextStyle(fontSize: 14, color: p.text),
                                decoration: _dec(p, '6 位邮箱验证码'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            LCButton(
                              label: _cooldown > 0 ? '${_cooldown}s' : '发验证码',
                              variant: LCButtonVariant.secondary,
                              onPressed: (_cooldown > 0 || _busy) ? null : () => _sendCode(state),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passCtrl,
                        obscureText: _obscurePass,
                        style: TextStyle(fontSize: 14, color: p.text),
                        decoration: _dec(
                          p,
                          _mode == 2 ? '输入新密码（至少 6 位）' : '密码（至少 6 位）',
                          suffix: IconButton(
                            icon: Icon(
                              _obscurePass ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                              size: 20,
                              color: p.textMuted,
                            ),
                            onPressed: () => setState(() => _obscurePass = !_obscurePass),
                          ),
                        ),
                      ),
                      if (_mode == 0 || _mode == 1) ...[
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                value: _agreedPrivacy,
                                activeColor: p.primary,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                onChanged: _busy
                                    ? null
                                    : (v) => setState(() => _agreedPrivacy = v ?? false),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: TextStyle(fontSize: 12.5, color: p.textMuted, height: 1.4),
                                  children: [
                                    TextSpan(
                                      text: '我已阅读并同意 ',
                                      recognizer: TapGestureRecognizer()
                                        ..onTap = _busy
                                            ? null
                                            : () => setState(() => _agreedPrivacy = !_agreedPrivacy),
                                    ),
                                    TextSpan(
                                      text: '《隐私政策》',
                                      style: TextStyle(
                                        color: p.primary,
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.underline,
                                        decorationColor: p.primary,
                                      ),
                                      recognizer: TapGestureRecognizer()
                                        ..onTap = () {
                                          showLegalDocDialog(
                                            context,
                                            title: '《隐私政策》',
                                            isDeletion: false,
                                          );
                                        },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      LCButton(
                        label: _mode == 0 ? '登录' : (_mode == 1 ? '注册并登录' : '重置密码'),
                        loading: _busy,
                        expanded: true,
                        onPressed: _busy ? null : () => _submitAuth(state),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // Profile card (with clickable VIP badge next to nickname)
                LCCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => _pickAndUploadAvatar(state),
                            child: Stack(
                              children: [
                                CircleAvatar(
                                  radius: 34,
                                  backgroundColor: p.primarySoft,
                                  backgroundImage: user.avatarUrl.isNotEmpty
                                      ? NetworkImage(state.cloud.fullAvatarUrl(user.avatarUrl))
                                      : null,
                                  child: user.avatarUrl.isEmpty
                                      ? Text(
                                          user.nickname.isNotEmpty ? user.nickname.characters.first : '喵',
                                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.primary),
                                        )
                                      : null,
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                                    child: const Icon(Icons.camera_alt_rounded, size: 13, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        user.nickname,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.text),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildVipStatusChip(p, state, isVip),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(user.email, style: TextStyle(fontSize: 12.5, color: p.textMuted)),
                                const SizedBox(height: 4),
                                GestureDetector(
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(text: user.displayId));
                                    _toast('已复制用户 ID（可用于好友添加）');
                                  },
                                  child: Text(
                                    'ID: ${user.displayId} · 点击复制',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, color: p.primary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (widget.isGate && !isVip) ...[
                        const SizedBox(height: 16),
                        LCButton(
                          label: '输入卡密兑换钻石会员',
                          icon: Icons.diamond_rounded,
                          expanded: true,
                          onPressed: () => _showVipRedeemDialog(state),
                        ),
                      ],
                      if (!widget.isGate) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: p.surfaceAlt,
                            borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.cloud_done_rounded,
                                size: 15,
                                color: state.isSyncing ? p.primary : GlobalMeowColors.good,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  state.isSyncing
                                      ? '正在后台同步学习记录与词书配置...'
                                      : _formatLastSync(state.cloud.lastSyncAtMs),
                                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('昵称', style: TextStyle(fontSize: 13, color: p.textMuted)),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _nickCtrl,
                          style: TextStyle(fontSize: 14, color: p.text),
                          decoration: _dec(p, '输入昵称'),
                        ),
                        const SizedBox(height: 12),
                        Text('个人简介', style: TextStyle(fontSize: 13, color: p.textMuted)),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _bioCtrl,
                          maxLines: 2,
                          style: TextStyle(fontSize: 14, color: p.text),
                          decoration: _dec(p, '写一句学习宣言吧...'),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text('允许出现在排行榜中', style: TextStyle(fontSize: 14.5, color: p.text)),
                            ),
                            LCSwitch(value: _lbVisible, onChanged: (v) => setState(() => _lbVisible = v)),
                          ],
                        ),
                        const SizedBox(height: 14),
                        LCButton(
                          label: '保存资料',
                          icon: Icons.check_rounded,
                          loading: _busy,
                          expanded: true,
                          onPressed: _busy ? null : () => _saveProfile(state),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),
                LCButton(
                  label: '退出登录',
                  variant: LCButtonVariant.secondary,
                  expanded: true,
                  onPressed: () async {
                    await state.cloud.logout();
                    state.onAuthChanged();
                    _toast('已退出登录');
                  },
                ),

                const SizedBox(height: 20),
                LCCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.delete_forever_rounded, size: 18, color: GlobalMeowColors.again),
                          const SizedBox(width: 6),
                          Text(
                            '注销与删除账号',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: p.text,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: 12, color: p.textMuted, height: 1.5),
                          children: [
                            const TextSpan(
                              text: '删除账号将永久清除您的账号资料、云端学习进度及会员权益且无法恢复。操作前请查阅 ',
                            ),
                            TextSpan(
                              text: '《账号删除说明》',
                              style: TextStyle(
                                color: p.primary,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                                decorationColor: p.primary,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () {
                                  showLegalDocDialog(
                                    context,
                                    title: '《账号删除说明》',
                                    isDeletion: true,
                                  );
                                },
                            ),
                            const TextSpan(text: '。'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      LCButton(
                        label: '永久删除账号',
                        variant: LCButtonVariant.danger,
                        expanded: true,
                        onPressed: _busy ? null : () => _showDeleteAccountDialog(state),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
