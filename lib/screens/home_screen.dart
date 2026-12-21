import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'dictionary_search_screen.dart';
import 'study_screen.dart';
import 'wordbooks_screen.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onOpenWordbooks;

  const HomeScreen({super.key, required this.onOpenWordbooks});

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final summary = state.summary;
    final activeBook = state.activeWordbook;

    final todayNew = summary?.today.newCount ?? 0;
    final todayReview = summary?.today.reviewCount ?? 0;
    final targetTotal = state.dailyNewGoal + (summary?.dueWords ?? 0).clamp(0, state.dailyReviewCap);
    final doneTotal = todayNew + todayReview;
    final progress = targetTotal <= 0 ? 0.0 : (doneTotal / targetTotal).clamp(0.0, 1.0);
    final estMins = ((targetTotal - doneTotal).clamp(0, 999) * 0.4).ceil();

    return Scaffold(
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 860,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
            // Top bar
            Row(
              children: [
                GlobalMeowMascotIcon(
                  size: 42,
                  borderRadius: 13,
                  hasMedal: state.hasStreakMedal,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '歪果喵',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: p.text,
                        ),
                      ),
                      Text(
                        'GlobalMeow · 每天一点点',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.textMuted),
                      ),
                    ],
                  ),
                ),
                LCSelect<String>(
                  title: '选择默认口音',
                  value: state.accentId,
                  compact: true,
                  searchable: true,
                  options: AccentOption.all
                      .map(
                        (a) => LCSelectOption<String>(
                          value: a.id,
                          label: a.label,
                          leadingText: a.flag,
                          subtitle: a.nativeLabel,
                          compactLabel: '',
                        ),
                      )
                      .toList(),
                  onChanged: (id) {
                    state.setAccent(id);
                  },
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Global dictionary search bar
            GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const DictionarySearchScreen(),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                  border: Border.all(color: p.border, width: 1),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 19, color: p.textMuted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '搜索整个词库（英文 / 中文释义）',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: p.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Hero today goal card
            LCCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      LCProgressRing(
                        value: progress,
                        size: 102,
                        strokeWidth: 9,
                        center: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$doneTotal',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: p.text,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '/ $targetTotal',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: p.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                LCBadge(
                                  text: '🔥 连续 ${summary?.streakDays ?? 0} 天',
                                  color: GlobalMeowColors.hard,
                                ),
                                const SizedBox(width: 6),
                                if (estMins > 0)
                                  Text(
                                    '约 $estMins 分钟',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '今日新学 $todayNew / ${state.dailyNewGoal}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.text,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '待复习 ${summary?.dueWords ?? 0} · 今日已复习 $todayReview',
                              style: TextStyle(
                                fontSize: 13,
                                color: p.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (activeBook != null)
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Image.asset(
                                      activeBook.coverAsset,
                                      width: 22,
                                      height: 28,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      activeBook.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: p.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        flex: 1,
                        child: LCButton(
                          label: (doneTotal > 0 && (doneTotal < targetTotal || state.hasPendingSession))
                              ? '继续学习'
                              : '开始学习',
                          icon: Icons.play_arrow_rounded,
                          expanded: true,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => StudyScreen(
                                  wordbookId: state.activeBookId,
                                  wordbookTitle: activeBook?.title ?? '自定义融合词书',
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 1,
                        child: LCButton(
                          label: '随机抽背',
                          icon: Icons.shuffle_rounded,
                          variant: LCButtonVariant.secondary,
                          expanded: true,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const StudyScreen(
                                  wordbookId: 'allmix',
                                  wordbookTitle: '全部随机混合',
                                  shuffle: true,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Quick stats row
            Row(
              children: [
                _MiniStatCard(
                  label: '新学',
                  value: '$todayNew/${state.dailyNewGoal}',
                  color: p.primary,
                ),
                const SizedBox(width: 10),
                _MiniStatCard(
                  label: '复习',
                  value: '$todayReview/${(todayReview + (summary?.dueWords ?? 0)).clamp(0, state.dailyReviewCap)}',
                  color: GlobalMeowColors.hard,
                ),
                const SizedBox(width: 10),
                _MiniStatCard(
                  label: '已掌握',
                  value: '${summary?.masteredWords ?? 0}',
                  color: GlobalMeowColors.good,
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Featured wordbooks carousel with covers
            Row(
              children: [
                Text(
                  '精选词书',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
                const Spacer(),
                Text(
                  '(总词库 ${summary?.totalWords ?? 0} 条)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: p.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onOpenWordbooks,
                  child: Text(
                    '全部 ${state.wordbooks.length} 本',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: state.wordbooks.take(7).length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (ctx, i) {
                  final book = state.wordbooks[i];
                  final isCurrent = book.id == state.activeBookId;
                  return _CoverCarouselCard(
                    book: book,
                    isCurrent: isCurrent,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WordbookDetailScreen(book: book),
                        ),
                      );
                    },
                  );
                },
              ),
            ),

            const SizedBox(height: 22),

            // Current accent showcase card
            LCCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Text(state.activeAccent.flag, style: const TextStyle(fontSize: 28)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '当前发音：${state.activeAccent.label}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: p.text,
                          ),
                        ),
                        Text(
                          state.activeAccent.note.isNotEmpty
                              ? state.activeAccent.note
                              : state.activeAccent.nativeLabel,
                          style: TextStyle(fontSize: 12, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  LCIconButton(
                    icon: Icons.volume_up_rounded,
                    backgroundColor: p.primarySoft,
                    iconColor: p.primary,
                    tooltip: '试听',
                    onPressed: () {
                      state.audio.speak('Welcome to GlobalMeow, enjoy learning English.');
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

class _MiniStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniStatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Expanded(
      child: LCCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        radius: GlobalMeowRadii.lg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 28,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverCarouselCard extends StatelessWidget {
  final Wordbook book;
  final bool isCurrent;
  final VoidCallback onTap;

  const _CoverCarouselCard({
    required this.book,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 148,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(GlobalMeowRadii.xl),
          border: isCurrent
              ? Border.all(color: p.primary, width: 2)
              : Border.all(color: p.border.withValues(alpha: 0.6), width: 1),
          boxShadow: !p.isDark
              ? [
                  BoxShadow(
                    color: const Color(0xFF1A2240).withValues(alpha: 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(GlobalMeowRadii.xl - 1),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(book.coverAsset, fit: BoxFit.cover),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.05),
                      Colors.black.withValues(alpha: 0.2),
                      Colors.black.withValues(alpha: 0.78),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                  ),
                  child: Text(
                    book.levelTag,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${book.wordCount} 词 · 已掌握 ${book.masteredCount}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: book.progress,
                        minHeight: 4,
                        backgroundColor: Colors.white.withValues(alpha: 0.28),
                        color: Colors.white,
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
