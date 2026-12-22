import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../services/cloud_service.dart';
import '../state/app_state.dart';
import 'account_screen.dart';

class SocialScreen extends StatefulWidget {
  const SocialScreen({super.key});

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen> {
  int _tab = 0; // 0 = leaderboard, 1 = friends
  String _scope = 'all'; // all | friends
  String _period = 'daily'; // daily | weekly | streak
  bool _loading = false;

  List<LeaderboardEntry> _board = const [];
  List<FriendshipItem> _friends = const [];
  List<FriendshipItem> _incoming = const [];
  List<SocialUser> _searchResults = const [];
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _refresh() async {
    final state = context.read<AppState>();
    if (!state.cloud.isLoggedIn) return;
    setState(() => _loading = true);
    try {
      if (_tab == 0) {
        final items = await state.cloud.fetchLeaderboard(scope: _scope, period: _period);
        if (mounted) setState(() => _board = items);
      } else {
        final res = await state.cloud.listFriends();
        if (mounted) {
          setState(() {
            _friends = res.friends;
            _incoming = res.incoming;
          });
        }
      }
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _search(AppState state) async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() => _loading = true);
    try {
      final list = await state.cloud.searchUsers(q);
      if (mounted) setState(() => _searchResults = list);
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _avatar(GlobalMeowPalette p, AppState state, String url, String name, {double radius = 20}) {
    final full = state.cloud.fullAvatarUrl(url);
    return CircleAvatar(
      radius: radius,
      backgroundColor: p.primarySoft,
      backgroundImage: full.isNotEmpty ? NetworkImage(full) : null,
      child: full.isEmpty
          ? Text(
              name.isNotEmpty ? name.characters.first : '喵',
              style: TextStyle(fontSize: radius * 0.75, fontWeight: FontWeight.w700, color: p.primary),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();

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
          '好友与排行榜',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(
              child: LCIconButton(
                icon: Icons.refresh_rounded,
                size: 36,
                onPressed: _refresh,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 720,
          child: !state.cloud.isLoggedIn
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: LCCard(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.groups_rounded, size: 48, color: p.primary),
                          const SizedBox(height: 12),
                          Text('登录后解锁好友与排行榜', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text)),
                          const SizedBox(height: 8),
                          Text('先在账号页连接同步服务器并登录，即可与好友一起比拼打卡进度。', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.textMuted)),
                          const SizedBox(height: 16),
                          LCButton(
                            label: '前往登录',
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const AccountScreen()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                  children: [
                    Row(
                      children: [
                        LCChip(
                          label: '排行榜',
                          icon: Icons.emoji_events_rounded,
                          selected: _tab == 0,
                          onTap: () {
                            setState(() => _tab = 0);
                            _refresh();
                          },
                        ),
                        const SizedBox(width: 8),
                        LCChip(
                          label: _incoming.isEmpty ? '好友' : '好友 (${_incoming.length})',
                          icon: Icons.people_rounded,
                          selected: _tab == 1,
                          onTap: () {
                            setState(() => _tab = 1);
                            _refresh();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (_tab == 0) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          LCChip(label: '全站', selected: _scope == 'all', onTap: () { setState(() => _scope = 'all'); _refresh(); }),
                          LCChip(label: '仅好友', selected: _scope == 'friends', onTap: () { setState(() => _scope = 'friends'); _refresh(); }),
                          LCChip(label: '今日', selected: _period == 'daily', onTap: () { setState(() => _period = 'daily'); _refresh(); }),
                          LCChip(label: '本周', selected: _period == 'weekly', onTap: () { setState(() => _period = 'weekly'); _refresh(); }),
                          LCChip(label: '连续打卡', selected: _period == 'streak', onTap: () { setState(() => _period = 'streak'); _refresh(); }),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_loading)
                        const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                      else if (_board.isEmpty)
                        LCCard(
                          padding: const EdgeInsets.all(24),
                          child: Center(child: Text('暂无排行数据，快去同步学习记录吧', style: TextStyle(color: p.textMuted))),
                        )
                      else
                        LCCard(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                          child: Column(
                            children: _board.map((e) {
                              final scoreLabel = _period == 'streak' ? '${e.score} 天' : '${e.score} 词';
                              return ListTile(
                                leading: SizedBox(
                                  width: 72,
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        child: Text(
                                          '#${e.rank}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: e.rank <= 3 ? const Color(0xFFD97706) : p.textMuted,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      _avatar(p, state, e.avatarUrl, e.nickname, radius: 18),
                                    ],
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        e.isMe ? '${e.nickname}（我）' : e.nickname,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontWeight: FontWeight.w700, color: p.text),
                                      ),
                                    ),
                                    if (e.isVip) ...[
                                      const SizedBox(width: 6),
                                      const LCBadge(text: 'VIP', color: Color(0xFFD97706)),
                                    ],
                                  ],
                                ),
                                trailing: Text(
                                  scoreLabel,
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.primary),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ] else ...[
                      // Add friend search
                      LCCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                style: TextStyle(fontSize: 14, color: p.text),
                                decoration: InputDecoration(
                                  hintText: '搜索昵称 / 邮箱 / 用户 ID',
                                  hintStyle: TextStyle(fontSize: 13, color: p.textMuted),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                                onSubmitted: (_) => _search(state),
                              ),
                            ),
                            LCButton(label: '搜索', onPressed: () => _search(state)),
                          ],
                        ),
                      ),
                      if (_searchResults.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        LCCard(
                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                          child: Column(
                            children: _searchResults.map((u) => ListTile(
                              leading: _avatar(p, state, u.avatarUrl, u.nickname),
                              title: Text(u.nickname, style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
                              subtitle: Text(u.bio.isNotEmpty ? u.bio : u.id, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.textMuted)),
                              trailing: LCButton(
                                label: '加好友',
                                variant: LCButtonVariant.secondary,
                                onPressed: () async {
                                  try {
                                    await state.cloud.sendFriendRequest(u.id);
                                    _toast('已发送好友申请');
                                  } catch (e) {
                                    _toast('$e');
                                  }
                                },
                              ),
                            )).toList(),
                          ),
                        ),
                      ],
                      if (_incoming.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text('好友申请', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
                        const SizedBox(height: 8),
                        LCCard(
                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                          child: Column(
                            children: _incoming.map((f) => ListTile(
                              leading: _avatar(p, state, f.user.avatarUrl, f.user.nickname),
                              title: Text(f.user.nickname, style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  LCIconButton(
                                    icon: Icons.check_rounded,
                                    iconColor: GlobalMeowColors.good,
                                    onPressed: () async {
                                      await state.cloud.respondFriendRequest(f.friendshipId, accept: true);
                                      _refresh();
                                    },
                                  ),
                                  const SizedBox(width: 4),
                                  LCIconButton(
                                    icon: Icons.close_rounded,
                                    iconColor: GlobalMeowColors.again,
                                    onPressed: () async {
                                      await state.cloud.respondFriendRequest(f.friendshipId, accept: false);
                                      _refresh();
                                    },
                                  ),
                                ],
                              ),
                            )).toList(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Text('我的好友 (${_friends.length})', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
                      const SizedBox(height: 8),
                      if (_friends.isEmpty)
                        LCCard(
                          padding: const EdgeInsets.all(20),
                          child: Center(child: Text('还没有好友，搜索昵称或 ID 添加吧', style: TextStyle(color: p.textMuted))),
                        )
                      else
                        LCCard(
                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                          child: Column(
                            children: _friends.map((f) => ListTile(
                              leading: _avatar(p, state, f.user.avatarUrl, f.user.nickname),
                              title: Text(f.user.nickname, style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
                              subtitle: Text(f.user.bio.isNotEmpty ? f.user.bio : '一起坚持背单词', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.textMuted)),
                              trailing: LCIconButton(
                                icon: Icons.person_remove_rounded,
                                iconColor: GlobalMeowColors.again,
                                onPressed: () async {
                                  await state.cloud.deleteFriend(f.friendshipId);
                                  _refresh();
                                },
                              ),
                            )).toList(),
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
