import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'dictionary_search_screen.dart';
import 'mastered_words_screen.dart';
import 'phrase_study_screen.dart';
import 'study_screen.dart';
import 'wordbooks_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenWordbooks;

  const HomeScreen({super.key, required this.onOpenWordbooks});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _subTab = 0; // 0 = 单词, 1 = 短语

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final summary = state.summary;
    final activeBook = state.activeWordbook;

    final todayNew = summary?.today.newCount ?? 0;
    final todayReview = summary?.today.reviewCount ?? 0;
    final reviewTarget =
        (todayReview + (summary?.dueWords ?? 0)).clamp(0, state.dailyReviewCap);
    final targetTotal = state.dailyNewGoal + reviewTarget;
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
            // Top bar with 单词 | 短语 sub-tabs on the left
            Row(
              children: [
                GlobalMeowMascotIcon(
                  size: 38,
                  borderRadius: 12,
                  hasMedal: state.hasStreakMedal,
                ),
                const SizedBox(width: 14),
                _HomeSubTab(
                  label: '单词',
                  selected: _subTab == 0,
                  onTap: () => setState(() => _subTab = 0),
                ),
                const SizedBox(width: 20),
                _HomeSubTab(
                  label: '短语',
                  selected: _subTab == 1,
                  onTap: () => setState(() => _subTab = 1),
                ),
                const Spacer(),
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
                const SizedBox(width: 6),
                LCAudioIconButton(
                  audio: state.audio,
                  playbackKey: 'home_accent_preview',
                  size: 36,
                  backgroundColor: p.primarySoft,
                  iconColor: p.primary,
                  tooltip: '试听当前发音',
                  onPressed: () {
                    state.audio.speak(
                      'Welcome to GlobalMeow, enjoy learning English.',
                      playbackKey: 'home_accent_preview',
                    );
                  },
                ),
              ],
            ),

            const SizedBox(height: 14),

            if (_subTab == 1) ..._buildPhraseSection(context, p, state) else ...[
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
                                  wordbookTitle: activeBook?.title ?? '个人词书',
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
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const MasteredWordsScreen(),
                      ),
                    );
                  },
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
                  onTap: widget.onOpenWordbooks,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '我的书桌',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.primary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: p.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 214,
              child: () {
                final featuredBooks = state.wordbooks
                    .where((b) => b.category != 'phrase')
                    .take(7)
                    .toList();
                return ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: featuredBooks.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (ctx, i) {
                    final book = featuredBooks[i];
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
              );
              }(),
            ),
            ],
          ],
        ),
        ),
      ),
    );
  }

  List<Widget> _buildPhraseSection(
    BuildContext context,
    GlobalMeowPalette p,
    AppState state,
  ) {
    final activePhraseBook = state.activePhraseBook;
    final phraseSummary = state.phraseSummary;
    final total = phraseSummary['total'] ?? 0;
    final learned = phraseSummary['learned'] ?? 0;
    final mastered = phraseSummary['mastered'] ?? 0;
    final progress = total <= 0 ? 0.0 : (mastered / total).clamp(0.0, 1.0);
    const perUnit = kPhrasesPerGroup * kGroupsPerUnit;
    final unitCount = (total / perUnit).ceil();
    final remaining = (total - mastered).clamp(0, total);
    final phrasebooks = state.phrasebooks;

    return [
      LCCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 98,
                  height: 98,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 94,
                        height: 94,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 9,
                          backgroundColor: p.surfaceAlt,
                          color: const Color(0xFF0D9488),
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$mastered',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: p.text,
                            ),
                          ),
                          Text(
                            '/ $total',
                            style: TextStyle(fontSize: 11, color: p.textMuted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LCBadge(
                        text: '共 $unitCount 单元 · $kGroupsPerUnit 组/单元',
                        color: const Color(0xFF0D9488),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '已掌握 $mastered / $total 条',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '已学 $learned · 待掌握 $remaining',
                        style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                      ),
                      if (activePhraseBook != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.asset(
                                activePhraseBook.coverAsset,
                                width: 20,
                                height: 24,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                activePhraseBook.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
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
            const SizedBox(height: 18),
            LCButton(
              label: learned > 0 ? '继续学习短语' : '开始学习短语',
              icon: Icons.play_arrow_rounded,
              expanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              onPressed: activePhraseBook == null
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PhraseUnitsScreen(book: activePhraseBook),
                        ),
                      );
                    },
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          _MiniStatCard(
            label: '已学短语',
            value: '$learned',
            color: p.primary,
          ),
          const SizedBox(width: 10),
          _MiniStatCard(
            label: '待掌握',
            value: '$remaining',
            color: GlobalMeowColors.hard,
          ),
          const SizedBox(width: 10),
          _MiniStatCard(
            label: '已掌握',
            value: '$mastered',
            color: GlobalMeowColors.good,
          ),
        ],
      ),
      const SizedBox(height: 24),
      Row(
        children: [
          Text(
            '精选短语书',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: p.text,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const WordbooksScreen(initialTab: 1),
                ),
              );
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '我的书桌',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.primary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 16, color: p.primary),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 214,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: phrasebooks.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (ctx, i) {
            final book = phrasebooks[i];
            final isCurrent = book.id == state.activePhraseBookId;
            return _CoverCarouselCard(
              book: book,
              isCurrent: isCurrent,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PhraseUnitsScreen(book: book),
                  ),
                );
              },
            );
          },
        ),
      ),
    ];
  }
}

class _HomeSubTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _HomeSubTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: selected ? 20 : 17,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? p.text : p.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: selected ? 22 : 0,
            height: 3.5,
            decoration: BoxDecoration(
              color: p.primary,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const _MiniStatCard({
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return Expanded(
      child: LCCard(
        onTap: onTap,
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
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: p.textSecondary,
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: p.textMuted,
                  ),
                ],
              ],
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
