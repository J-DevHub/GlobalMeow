import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../state/app_state.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final summary = state.summary;
    final recent = summary?.recent7Days ?? const [];
    final maxBar = recent.isEmpty
        ? 10
        : math.max(10, recent.map((e) => e.totalCount).reduce(math.max));

    return Scaffold(
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 760,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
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
            const SizedBox(height: 4),
            Text(
              '基于 FSRS 遗忘曲线记录你的记忆节奏与掌握进度',
              style: TextStyle(fontSize: 13, color: p.textMuted),
            ),
            const SizedBox(height: 18),

            // 2x2 metric grid
            Row(
              children: [
                _StatTile(
                  label: '连续打卡',
                  value: '${summary?.streakDays ?? 0} 天',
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

            // 7-day activity chart
            LCCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '近 7 天学习量',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 136,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: recent.map((d) {
                        final ratio = d.totalCount / maxBar;
                        final label = d.date.length >= 10 ? d.date.substring(5) : d.date;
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
                                  borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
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
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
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
                                      style: TextStyle(fontSize: 12, color: p.textMuted),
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
