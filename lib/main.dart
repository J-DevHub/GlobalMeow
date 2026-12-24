import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'design_system/design_system.dart';
import 'screens/account_screen.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/wordbooks_screen.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent),
  );
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: const GlobalMeowApp(),
    ),
  );
}

final GlobalKey<ScaffoldMessengerState> _messengerKey =
    GlobalKey<ScaffoldMessengerState>();

class GlobalMeowApp extends StatelessWidget {
  const GlobalMeowApp({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.read<AppState>();
    appState.audio.onNotice = (message) {
      final messenger = _messengerKey.currentState;
      if (messenger == null) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    };
    final themeMode = context.select<AppState, ThemeMode>((s) => s.themeMode);
    return MaterialApp(
      title: '歪果喵',
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: GlobalMeowTheme.light(),
      darkTheme: GlobalMeowTheme.dark(),
      home: const _AppShell(),
    );
  }
}

class _AppShell extends StatefulWidget {
  const _AppShell();

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final appState = context.read<AppState>();
      appState.refreshAccountStatus();
      appState.triggerSync(immediate: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = context.select<AppState, bool>((s) => s.ready);
    final isLoggedIn = context.select<AppState, bool>((s) => s.cloud.isLoggedIn);
    final avatarUrl = context.select<AppState, String>((s) {
      final raw = s.cloud.user?.avatarUrl ?? '';
      return raw.isNotEmpty ? s.cloud.fullAvatarUrl(raw) : '';
    });
    final p = GlobalMeowPalette.of(context);

    if (!ready) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset(
                  'assets/images/globalmeow_icon.png',
                  width: 82,
                  height: 82,
                ),
              ),
              const SizedBox(height: 18),
              const CircularProgressIndicator(strokeWidth: 2.5),
            ],
          ),
        ),
      );
    }

    if (!isLoggedIn) {
      return const AccountScreen(isGate: true);
    }

    final pages = [
      HomeScreen(onOpenWordbooks: () => setState(() => _tab = 1)),
      const WordbooksScreen(),
      const StatsScreen(),
      const ProfileScreen(),
    ];

    final isTablet = LCResponsive.isTablet(context);

    if (isTablet) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              Container(
                width: 88,
                margin: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(GlobalMeowRadii.xxl),
                  border: Border.all(color: p.border.withValues(alpha: 0.85), width: 1),
                  boxShadow: !p.isDark
                      ? [
                          BoxShadow(
                            color: const Color(0xFF1A2240).withValues(alpha: 0.06),
                            blurRadius: 20,
                            offset: const Offset(0, 6),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  children: [
                    GlobalMeowMascotIcon(
                      size: 44,
                      borderRadius: 14,
                      hasMedal: context.select<AppState, bool>((s) => s.hasStreakMedal),
                    ),
                    const SizedBox(height: 24),
                    _RailItem(icon: Icons.home_rounded, label: '首页', selected: _tab == 0, onTap: () => setState(() => _tab = 0)),
                    const SizedBox(height: 10),
                    _RailItem(icon: Icons.collections_bookmark_rounded, label: '词书', selected: _tab == 1, onTap: () => setState(() => _tab = 1)),
                    const SizedBox(height: 10),
                    _RailItem(icon: Icons.bar_chart_rounded, label: '统计', selected: _tab == 2, onTap: () => setState(() => _tab = 2)),
                    const SizedBox(height: 10),
                    _RailItem(
                      icon: Icons.person_rounded,
                      avatarUrl: avatarUrl,
                      label: '我的',
                      selected: _tab == 3,
                      onTap: () => setState(() => _tab = 3),
                    ),
                  ],
                ),
              ),
              Expanded(child: IndexedStack(index: _tab, children: pages)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
            border: Border.all(color: p.border.withValues(alpha: 0.85), width: 1),
            boxShadow: !p.isDark
                ? [
                    BoxShadow(
                      color: const Color(0xFF1A2240).withValues(alpha: 0.08),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(
                icon: Icons.home_rounded,
                label: '首页',
                selected: _tab == 0,
                onTap: () => setState(() => _tab = 0),
              ),
              _NavItem(
                icon: Icons.collections_bookmark_rounded,
                label: '词书',
                selected: _tab == 1,
                onTap: () => setState(() => _tab = 1),
              ),
              _NavItem(
                icon: Icons.bar_chart_rounded,
                label: '统计',
                selected: _tab == 2,
                onTap: () => setState(() => _tab = 2),
              ),
              _NavItem(
                icon: Icons.person_rounded,
                avatarUrl: avatarUrl,
                label: '我的',
                selected: _tab == 3,
                onTap: () => setState(() => _tab = 3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String? avatarUrl;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    this.avatarUrl,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final hasAvatar = avatarUrl != null && avatarUrl!.isNotEmpty;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: EdgeInsets.symmetric(
          horizontal: selected ? 16 : 12,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          color: selected ? p.primarySoft : Colors.transparent,
          borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasAvatar)
              Container(
                padding: const EdgeInsets.all(1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? p.primary : p.border,
                    width: 1.5,
                  ),
                ),
                child: CircleAvatar(
                  radius: 10,
                  backgroundColor: p.primarySoft,
                  backgroundImage: NetworkImage(avatarUrl!),
                ),
              )
            else
              Icon(
                icon,
                size: 21,
                color: selected ? p.primary : p.textMuted,
              ),
            if (selected) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: p.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  final IconData icon;
  final String? avatarUrl;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RailItem({
    required this.icon,
    this.avatarUrl,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final hasAvatar = avatarUrl != null && avatarUrl!.isNotEmpty;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        width: 64,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? p.primarySoft : Colors.transparent,
          borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasAvatar)
              Container(
                padding: const EdgeInsets.all(1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? p.primary : p.border,
                    width: 1.5,
                  ),
                ),
                child: CircleAvatar(
                  radius: 11,
                  backgroundColor: p.primarySoft,
                  backgroundImage: NetworkImage(avatarUrl!),
                ),
              )
            else
              Icon(icon, size: 22, color: selected ? p.primary : p.textMuted),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: selected ? p.primary : p.textMuted,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
