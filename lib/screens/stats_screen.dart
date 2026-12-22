import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'social_screen.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  DateTime _visibleMonth = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, DailyStats> _monthStats = const {};
  String? _selectedDateKey;
  int _lastStatsKey = -1;

  @override
  void initState() {
    super.initState();
    _selectedDateKey = _formatDate(DateTime.now());
    _loadMonth();
  }

  String _formatDate(DateTime dt) {
    return '${dt.year.toString().padLeft(4, '0')}-'
        '${dt.month.toString().padLeft(2, '0')}-'
        '${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadMonth() async {
    final state = context.read<AppState>();
    final data = await state.database.getMonthStats(
      _visibleMonth.year,
      _visibleMonth.month,
    );
    if (!mounted) return;
    setState(() => _monthStats = data);
  }

  void _changeMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
    _loadMonth();
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final summary = state.summary;
    final recent = summary?.recent7Days ?? const [];
    final maxBar = recent.isEmpty
        ? 10
        : math.max(10, recent.map((e) => e.totalCount).reduce(math.max));

    // Refresh calendar month automatically whenever today's count changes
    final todayTotal = summary?.today.totalCount ?? 0;
    if (_lastStatsKey != todayTotal) {
      _lastStatsKey = todayTotal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadMonth();
      });
    }

    final streak = summary?.streakDays ?? 0;
    final target = AppState.medalTargetDays;
    final hasMedal = state.hasStreakMedal;
    final medalProgress = target <= 0 ? 0.0 : (streak / target).clamp(0.0, 1.0);
    final remainingDays = math.max(0, target - streak);

    return Scaffold(
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 760,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            children: [
              Row(
                children: [
                  Text(
                    '学习统计',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: p.text,
                    ),
                  ),
                  const Spacer(),
                  LCChip(
                    label: '好友与排行',
                    icon: Icons.emoji_events_rounded,
                    selected: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SocialScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '基于 FSRS 遗忘曲线记录你的记忆节奏与连续打卡勋章',
                style: TextStyle(fontSize: 13, color: p.textMuted),
              ),
              const SizedBox(height: 18),

              // Streak Gold Medal Incentive Card
              LCCard(
                padding: const EdgeInsets.all(18),
                color: hasMedal
                    ? (p.isDark
                        ? const Color(0xFF2B2416)
                        : const Color(0xFFFFFBF0))
                    : p.surface,
                border: hasMedal
                    ? Border.all(
                        color: const Color(0xFFF5B935).withValues(alpha: 0.65),
                        width: 1.4,
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GlobalMeowMascotIcon(
                          size: 56,
                          borderRadius: 16,
                          hasMedal: hasMedal,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    hasMedal ? '金色歪果喵勋章已点亮' : '连续达标勋章',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: hasMedal
                                          ? const Color(0xFFD48806)
                                          : p.text,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  LCBadge(
                                    text: '$streak / $target 天',
                                    color: hasMedal
                                        ? const Color(0xFFD48806)
                                        : p.primary,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                hasMedal
                                    ? '太棒了！歪果喵图标已切换为金色。只要中断一天，勋章就会熄灭。'
                                    : '每日达成目标（${state.dailyNewGoal} 词），再坚持 $remainingDays 天即可点亮金色图标勋章。',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    LCProgressBar(
                      value: medalProgress,
                      height: 8,
                      color: hasMedal ? const Color(0xFFF5B935) : p.primary,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 2x2 metric grid
              Row(
                children: [
                  _StatTile(
                    label: '连续达标',
                    value: '$streak 天',
                    icon: Icons.local_fire_department_rounded,
                    color: GlobalMeowColors.hard,
                  ),
                  const SizedBox(width: 12),
                  _StatTile(
                    label: '累计已学',
                    value: '${summary?.learnedWords ?? 0}',
                    icon: Icons.menu_book_rounded,
                    color: p.primary,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _StatTile(
                    label: '稳固掌握',
                    value: '${summary?.masteredWords ?? 0}',
                    icon: Icons.verified_rounded,
                    color: GlobalMeowColors.good,
                  ),
                  const SizedBox(width: 12),
                  _StatTile(
                    label: '今日正确率',
                    value: '${((summary?.today.accuracy ?? 0) * 100).round()}%',
                    icon: Icons.insights_rounded,
                    color: GlobalMeowColors.easy,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Monthly Calendar Check-in Card
              _CalendarCheckInCard(
                month: _visibleMonth,
                dailyGoal: state.dailyNewGoal,
                statsByDate: _monthStats,
                selectedDateKey: _selectedDateKey,
                onPrevMonth: () => _changeMonth(-1),
                onNextMonth: () => _changeMonth(1),
                onSelectDate: (key) => setState(() => _selectedDateKey = key),
              ),

              const SizedBox(height: 20),

              // 7-day activity chart
              LCCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '近 7 天学习量',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 136,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: recent.map((d) {
                          final ratio = d.totalCount / maxBar;
                          final label =
                              d.date.length >= 10 ? d.date.substring(5) : d.date;
                          return Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  '${d.totalCount}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: d.totalCount > 0 ? p.primary : p.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 400),
                                  width: 20,
                                  height: math.max(8, 86 * ratio),
                                  decoration: BoxDecoration(
                                    color: d.totalCount > 0 ? p.primary : p.surfaceAlt,
                                    borderRadius:
                                        BorderRadius.circular(GlobalMeowRadii.pill),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  label,
                                  style: TextStyle(fontSize: 10, color: p.textMuted),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Wordbook mastery progress
              LCCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '各词书掌握度',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ...state.wordbooks.where((b) => !b.isVirtual).map(
                          (b) => Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.asset(
                                    b.coverAsset,
                                    width: 34,
                                    height: 44,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              b.title,
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: p.text,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${b.masteredCount}/${b.wordCount}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      LCProgressBar(value: b.progress, height: 6),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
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

class _CalendarCheckInCard extends StatelessWidget {
  final DateTime month;
  final int dailyGoal;
  final Map<String, DailyStats> statsByDate;
  final String? selectedDateKey;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<String> onSelectDate;

  const _CalendarCheckInCard({
    required this.month,
    required this.dailyGoal,
    required this.statsByDate,
    required this.selectedDateKey,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onSelectDate,
  });

  String _key(int y, int m, int d) {
    return '${y.toString().padLeft(4, '0')}-'
        '${m.toString().padLeft(2, '0')}-'
        '${d.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final now = DateTime.now();
    final todayKey = _key(now.year, now.month, now.day);
    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1; // Mon=0 .. Sun=6
    final goal = dailyGoal < 1 ? 1 : dailyGoal;

    final completedDays = statsByDate.values.where((s) => s.totalCount >= goal).length;
    final totalCells = leadingBlanks + daysInMonth;
    final rows = (totalCells / 7).ceil();

    final selectedStats = selectedDateKey != null ? statsByDate[selectedDateKey!] : null;
    final selectedPct = selectedStats == null
        ? 0
        : ((selectedStats.totalCount / goal) * 100).round();

    return LCCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '日历打卡',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
              ),
              const SizedBox(width: 8),
              LCBadge(
                text: '达标 $completedDays 天',
                color: GlobalMeowColors.good,
              ),
              const Spacer(),
              LCIconButton(icon: Icons.chevron_left_rounded, size: 32, onPressed: onPrevMonth),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '${month.year}年${month.month}月',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text),
                ),
              ),
              LCIconButton(icon: Icons.chevron_right_rounded, size: 32, onPressed: onNextMonth),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: const ['一', '二', '三', '四', '五', '六', '日']
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF9AA1B2),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          ...List.generate(rows, (r) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: List.generate(7, (c) {
                  final cellIdx = r * 7 + c;
                  final day = cellIdx - leadingBlanks + 1;
                  if (day < 1 || day > daysInMonth) {
                    return const Expanded(child: SizedBox(height: 44));
                  }
                  final k = _key(month.year, month.month, day);
                  final st = statsByDate[k];
                  final total = st?.totalCount ?? 0;
                  final pct = ((total / goal) * 100).round();
                  final done = total >= goal;
                  final isToday = k == todayKey;
                  final isSelected = k == selectedDateKey;

                  Color bg;
                  if (done) {
                    bg = p.isDark
                        ? GlobalMeowColors.goodSoftDark
                        : GlobalMeowColors.goodSoft;
                  } else if (total > 0) {
                    bg = p.primarySoft;
                  } else {
                    bg = p.surfaceAlt.withValues(alpha: 0.5);
                  }

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => onSelectDate(k),
                      child: Container(
                        height: 44,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(12),
                          border: isSelected
                              ? Border.all(color: p.primary, width: 1.8)
                              : isToday
                                  ? Border.all(
                                      color: p.primary.withValues(alpha: 0.5),
                                      width: 1.2,
                                    )
                                  : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$day',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isToday || done
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: done
                                    ? GlobalMeowColors.good
                                    : total > 0
                                        ? p.primary
                                        : p.textSecondary,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 2),
                            if (done)
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 12,
                                color: GlobalMeowColors.good,
                              )
                            else if (total > 0)
                              Text(
                                '${pct.clamp(1, 99)}%',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: p.primary,
                                  height: 1.0,
                                ),
                              )
                            else
                              const SizedBox(height: 10),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            );
          }),
          if (selectedDateKey != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
              ),
              child: Row(
                children: [
                  Icon(
                    selectedPct >= 100
                        ? Icons.verified_rounded
                        : Icons.calendar_today_rounded,
                    size: 16,
                    color: selectedPct >= 100 ? GlobalMeowColors.good : p.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      selectedStats == null || selectedStats.totalCount == 0
                          ? '$selectedDateKey · 当日暂无学习记录'
                          : '$selectedDateKey · 新学 ${selectedStats.newCount} · 复习 ${selectedStats.reviewCount} · 完成 $selectedPct% · 正确率 ${(selectedStats.accuracy * 100).round()}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Expanded(
      child: LCCard(
        padding: const EdgeInsets.all(16),
        radius: GlobalMeowRadii.xl,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: p.text,
                    ),
                  ),
                  Text(
                    label,
                    style: TextStyle(fontSize: 12, color: p.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
