import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'phrase_study_screen.dart';
import 'study_screen.dart';
import 'word_detail_screen.dart';

class WordbooksScreen extends StatefulWidget {
  final int initialTab;

  const WordbooksScreen({super.key, this.initialTab = 0});

  @override
  State<WordbooksScreen> createState() => _WordbooksScreenState();
}

class _WordbooksScreenState extends State<WordbooksScreen> {
  late int _deskTab; // 0 = 单词书, 1 = 短语
  String _category = 'all';

  @override
  void initState() {
    super.initState();
    _deskTab = widget.initialTab.clamp(0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();

    final onlyWordbooks = state.wordbooks;
    final phrasebooks = state.phrasebooks;

    final books = _category == 'all'
        ? onlyWordbooks
        : onlyWordbooks.where((b) => b.category == _category || b.isVirtual).toList();

    final cols = LCResponsive.wordbookColumns(context);
    final totalWords = state.summary?.totalWords ?? 0;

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
          '书桌',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: p.text,
          ),
        ),
        actions: [
          if (_deskTab == 0)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Material(
                  color: p.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => showGoalsConfigSheet(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tune_rounded, size: 15, color: p.primary),
                          const SizedBox(width: 4),
                          Text(
                            '任务量',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 1120,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
                child: Row(
                  children: [
                    _DeskTabButton(
                      label: '单词书',
                      selected: _deskTab == 0,
                      onTap: () => setState(() => _deskTab = 0),
                    ),
                    const SizedBox(width: 24),
                    _DeskTabButton(
                      label: '短语',
                      selected: _deskTab == 1,
                      onTap: () => setState(() => _deskTab = 1),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _deskTab == 0
                    ? CustomScrollView(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    totalWords > 0
                                        ? '涵盖口语、俚语、医法、计算机、机械、金融及考纲，共 $totalWords 条词库'
                                        : '涵盖口语、俚语、医法、计算机、机械、金融及考纲精选词库',
                                    style: TextStyle(fontSize: 13, color: p.textMuted),
                                  ),
                                  const SizedBox(height: 12),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        LCChip(
                                          label: '全部',
                                          selected: _category == 'all',
                                          onTap: () => setState(() => _category = 'all'),
                                        ),
                                        const SizedBox(width: 8),
                                        LCChip(
                                          label: '垂直与口语',
                                          selected: _category == 'domain',
                                          onTap: () => setState(() => _category = 'domain'),
                                        ),
                                        const SizedBox(width: 8),
                                        LCChip(
                                          label: '考试必背',
                                          selected: _category == 'exam',
                                          onTap: () => setState(() => _category = 'exam'),
                                        ),
                                        const SizedBox(width: 8),
                                        LCChip(
                                          label: '留学高阶',
                                          selected: _category == 'abroad',
                                          onTap: () => setState(() => _category = 'abroad'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                            sliver: SliverGrid(
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 14,
                                crossAxisSpacing: 14,
                                childAspectRatio: 0.72,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (ctx, i) {
                                  final book = books[i];
                                  final isActive = book.id == state.activeBookId;
                                  return _WordbookGridCard(
                                    book: book,
                                    isActive: isActive,
                                    onEditMix: book.isVirtual
                                        ? () => showMixEditorSheet(context)
                                        : null,
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => WordbookDetailScreen(book: book),
                                        ),
                                      );
                                    },
                                  );
                                },
                                childCount: books.length,
                              ),
                            ),
                          ),
                        ],
                      )
                    : CustomScrollView(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                              child: Text(
                                '独立收录个人短语书、动词短语、地道习语与商务/日常词组（5条/组，4组/单元）',
                                style: TextStyle(fontSize: 13, color: p.textMuted),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                            sliver: SliverGrid(
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 14,
                                crossAxisSpacing: 14,
                                childAspectRatio: 0.72,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (ctx, i) {
                                  final book = phrasebooks[i];
                                  final isActive = book.id == state.activePhraseBookId;
                                  return _WordbookGridCard(
                                    book: book,
                                    isActive: isActive,
                                    onEditMix: book.isVirtual
                                        ? () => showPhraseMixEditorSheet(context)
                                        : null,
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => PhraseUnitsScreen(book: book),
                                        ),
                                      );
                                    },
                                  );
                                },
                                childCount: phrasebooks.length,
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

class _DeskTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DeskTabButton({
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
              fontSize: selected ? 18 : 16,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? p.text : p.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: selected ? 26 : 0,
            height: 4,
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

class _WordbookGridCard extends StatelessWidget {
  final Wordbook book;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onEditMix;

  const _WordbookGridCard({
    required this.book,
    required this.isActive,
    required this.onTap,
    this.onEditMix,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(GlobalMeowRadii.xl),
          border: isActive
              ? Border.all(color: p.primary, width: 2.2)
              : Border.all(color: p.border.withValues(alpha: 0.65), width: 1),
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
                      Colors.black.withValues(alpha: 0.06),
                      Colors.black.withValues(alpha: 0.22),
                      Colors.black.withValues(alpha: 0.82),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Row(
                  children: [
                    Container(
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
                    const Spacer(),
                    if (onEditMix != null)
                      GestureDetector(
                        onTap: onEditMix,
                        child: Container(
                          margin: EdgeInsets.only(right: isActive ? 6 : 0),
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.42),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.tune_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                        ),
                      ),
                    if (isActive)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: p.primary,
                          borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                        ),
                        child: const Text(
                          '当前',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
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
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      book.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '${book.wordCount} 词',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${(book.progress * 100).round()}%',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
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

class WordbookDetailScreen extends StatefulWidget {
  final Wordbook book;

  const WordbookDetailScreen({super.key, required this.book});

  @override
  State<WordbookDetailScreen> createState() => _WordbookDetailScreenState();
}

class _WordbookDetailScreenState extends State<WordbookDetailScreen> {
  String _query = '';
  List<WordEntry> _words = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final items = await state.database.getWordsByBook(
      widget.book.id,
      query: _query,
      mixBookIds: state.mixBookIds,
    );
    if (!mounted) return;
    setState(() {
      _words = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final book = state.wordbooks.firstWhere(
      (b) => b.id == widget.book.id,
      orElse: () => widget.book,
    );
    final isCurrent = state.activeBookId == book.id;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 240,
            pinned: true,
            backgroundColor: p.bg,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(book.coverAsset, fit: BoxFit.cover),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.25),
                          Colors.black.withValues(alpha: 0.72),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                          ),
                          child: Text(
                            '${book.levelTag} · ${book.wordCount} 词',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          book.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          book.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: LCButton(
                          label: '开始学习',
                          icon: Icons.play_arrow_rounded,
                          expanded: true,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          onPressed: () {
                            state.setActiveBook(book.id);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => StudyScreen(
                                  wordbookId: book.id,
                                  wordbookTitle: book.title,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (book.isVirtual)
                        LCButton(
                          label: '配置融合',
                          icon: Icons.tune_rounded,
                          variant: LCButtonVariant.secondary,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          onPressed: () async {
                            final saved = await showMixEditorSheet(context);
                            if (saved == true && mounted) {
                              _load();
                            }
                          },
                        )
                      else
                        LCButton(
                          label: isCurrent ? '已设当前' : '设为当前',
                          variant: LCButtonVariant.secondary,
                          onPressed: isCurrent
                              ? null
                              : () {
                                  state.setActiveBook(book.id);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('已将「${book.title}」设为当前词书')),
                                  );
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    onChanged: (v) {
                      _query = v;
                      _load();
                    },
                    decoration: InputDecoration(
                      hintText: '搜索单词或释义...',
                      hintStyle: TextStyle(color: p.textMuted, fontSize: 14),
                      prefixIcon: Icon(Icons.search_rounded, color: p.textMuted),
                      filled: true,
                      fillColor: p.surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                        borderSide: BorderSide(color: p.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
              sliver: SliverList.separated(
                itemCount: _words.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final w = _words[i];
                  return LCCard(
                    padding: const EdgeInsets.all(14),
                    radius: GlobalMeowRadii.lg,
                    elevated: false,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WordDetailScreen(word: w),
                        ),
                      );
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    w.headword,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: p.text,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    w.phoneticUk,
                                    style: TextStyle(fontSize: 12, color: p.textMuted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${w.partOfSpeech} ${w.meaningZh}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: p.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        if (w.card?.isMastered ?? false)
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: LCBadge(text: '已掌握', color: GlobalMeowColors.good),
                          ),
                        LCIconButton(
                          icon: Icons.volume_up_rounded,
                          size: 36,
                          onPressed: () => state.audio.speak(w.headword),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

Future<bool?> showMixEditorSheet(BuildContext context) {
  return showLCBottomSheet<bool>(
    context: context,
    builder: (_) => const _MixEditorSheet(),
  );
}

class _MixEditorSheet extends StatefulWidget {
  const _MixEditorSheet();

  @override
  State<_MixEditorSheet> createState() => _MixEditorSheetState();
}

class _MixEditorSheetState extends State<_MixEditorSheet> {
  late Set<String> _selected;
  late List<Wordbook> _books;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _books = state.wordbooks.where((b) => !b.isVirtual).toList();
    if (state.mixBookIds.isEmpty) {
      _selected = _books.map((b) => b.id).toSet();
    } else {
      _selected = state.mixBookIds.where((id) => _books.any((b) => b.id == id)).toSet();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final allSelected = _books.isNotEmpty && _selected.length == _books.length;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.80,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '编辑个人词书',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '勾选要融合随机抽取的词书，会自动跨书去重',
                        style: TextStyle(fontSize: 12, color: p.textMuted),
                      ),
                    ],
                  ),
                ),
                LCBadge(
                  text: allSelected ? '全选 (${_books.length})' : '${_selected.length}/${_books.length} 本',
                  color: p.primary,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Row(
              children: [
                LCChip(
                  label: '全选',
                  selected: allSelected,
                  onTap: () => setState(() => _selected = _books.map((b) => b.id).toSet()),
                ),
                const SizedBox(width: 8),
                LCChip(
                  label: '仅垂直与口语',
                  onTap: () => setState(
                    () => _selected = _books
                        .where((b) => b.category == 'domain')
                        .map((b) => b.id)
                        .toSet(),
                  ),
                ),
                const SizedBox(width: 8),
                LCChip(
                  label: '清空',
                  onTap: () => setState(() => _selected.clear()),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              itemCount: _books.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final b = _books[i];
                final checked = _selected.contains(b.id);
                return Material(
                  color: checked ? p.primarySoft : p.surfaceAlt.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                    onTap: () {
                      setState(() {
                        if (checked) {
                          _selected.remove(b.id);
                        } else {
                          _selected.add(b.id);
                        }
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              b.coverAsset,
                              width: 38,
                              height: 48,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  b.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: checked ? p.primary : p.text,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${b.levelTag} · ${b.wordCount} 词',
                                  style: TextStyle(fontSize: 12, color: p.textMuted),
                                ),
                              ],
                            ),
                          ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: checked ? p.primary : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: checked ? p.primary : p.textMuted.withValues(alpha: 0.5),
                                width: 2,
                              ),
                            ),
                            child: checked
                                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
            child: LCButton(
              label: _selected.isEmpty
                  ? '请至少选择 1 本词书'
                  : allSelected
                      ? '保存（全部随机混合）'
                      : '保存（融合 ${_selected.length} 本词书）',
              expanded: true,
              onPressed: _selected.isEmpty
                  ? null
                  : () async {
                      final navigator = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);
                      final state = context.read<AppState>();
                      await state.setMixBookIds(_selected.toList());
                      navigator.pop(true);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            allSelected
                                ? '已设置为全部 ${_books.length} 本词书随机混合'
                                : '已保存融合方案（${_selected.length} 本词书）',
                          ),
                        ),
                      );
                    },
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showGoalsConfigSheet(BuildContext context) {
  return showLCBottomSheet<void>(
    context: context,
    builder: (_) => const _GoalsConfigSheet(),
  );
}

class _GoalsConfigSheet extends StatefulWidget {
  const _GoalsConfigSheet();

  @override
  State<_GoalsConfigSheet> createState() => _GoalsConfigSheetState();
}

class _GoalsConfigSheetState extends State<_GoalsConfigSheet> {
  late int _dailyNew;
  late int _reviewCap;
  int _remainingWords = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _dailyNew = state.dailyNewGoal;
    _reviewCap = state.dailyReviewCap;
    _loadRemaining();
  }

  Future<void> _loadRemaining() async {
    final state = context.read<AppState>();
    final cnt = await state.database.getUnlearnedWordCount(
      state.activeBookId,
      mixBookIds: state.mixBookIds,
    );
    if (!mounted) return;
    setState(() {
      _remainingWords = cnt;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final activeBook = state.activeWordbook;
    final estDays = _remainingWords <= 0
        ? 0
        : (_remainingWords / (_dailyNew <= 0 ? 1 : _dailyNew)).ceil();

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '单词任务量配置',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.text),
          ),
          const SizedBox(height: 4),
          Text(
            '当前词书：${activeBook?.title ?? '个人词书'} · 共 ${activeBook?.wordCount ?? 0} 词',
            style: TextStyle(fontSize: 12.5, color: p.textMuted),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
            ),
            child: Row(
              children: [
                Icon(Icons.calendar_today_rounded, size: 18, color: p.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: _loading
                      ? Text(
                          '正在计算预计完成天数...',
                          style: TextStyle(fontSize: 13, color: p.textSecondary),
                        )
                      : Text(
                          _remainingWords <= 0
                              ? '当前词书新词已全部学完'
                              : '剩余未学 $_remainingWords 词 · 预计约 $estDays 天完成',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: p.primary,
                          ),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                '每日新学词量',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text),
              ),
              const Spacer(),
              Text(
                '$_dailyNew 词 / 天',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.primary),
              ),
            ],
          ),
          Slider(
            value: _dailyNew.toDouble(),
            min: 5,
            max: 150,
            divisions: 29,
            onChanged: (v) => setState(() => _dailyNew = v.round()),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '每日复习上限',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text),
              ),
              const Spacer(),
              Text(
                '$_reviewCap 词 / 天',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: GlobalMeowColors.hard,
                ),
              ),
            ],
          ),
          Slider(
            value: _reviewCap.toDouble(),
            min: 10,
            max: 300,
            divisions: 29,
            onChanged: (v) => setState(() => _reviewCap = v.round()),
          ),
          const SizedBox(height: 14),
          LCButton(
            label: '保存任务量',
            expanded: true,
            onPressed: () async {
              final nav = Navigator.of(context);
              await state.setGoals(dailyNew: _dailyNew, dailyReviewCap: _reviewCap);
              nav.pop();
            },
          ),
        ],
      ),
    );
  }
}

Future<bool?> showPhraseMixEditorSheet(BuildContext context) {
  return showLCBottomSheet<bool>(
    context: context,
    builder: (_) => const _PhraseMixEditorSheet(),
  );
}

class _PhraseMixEditorSheet extends StatefulWidget {
  const _PhraseMixEditorSheet();

  @override
  State<_PhraseMixEditorSheet> createState() => _PhraseMixEditorSheetState();
}

class _PhraseMixEditorSheetState extends State<_PhraseMixEditorSheet> {
  late Set<String> _selected;
  late List<Wordbook> _books;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _books = state.phrasebooks.where((b) => !b.isVirtual).toList();
    if (state.phraseMixBookIds.isEmpty) {
      _selected = _books.map((b) => b.id).toSet();
    } else {
      _selected =
          state.phraseMixBookIds.where((id) => _books.any((b) => b.id == id)).toSet();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final allSelected = _books.isNotEmpty && _selected.length == _books.length;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '编辑个人短语书',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '勾选要融合练习的短语书，自动去重',
                        style: TextStyle(fontSize: 12, color: p.textMuted),
                      ),
                    ],
                  ),
                ),
                LCBadge(
                  text: allSelected
                      ? '全选 (${_books.length})'
                      : '${_selected.length}/${_books.length} 本',
                  color: p.primary,
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              itemCount: _books.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final b = _books[i];
                final checked = _selected.contains(b.id);
                return Material(
                  color: checked ? p.primarySoft : p.surfaceAlt.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                    onTap: () {
                      setState(() {
                        if (checked) {
                          _selected.remove(b.id);
                        } else {
                          _selected.add(b.id);
                        }
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              b.coverAsset,
                              width: 38,
                              height: 48,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  b.title,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: p.text,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${b.wordCount} 条短语',
                                  style: TextStyle(fontSize: 12, color: p.textMuted),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: checked ? p.primary : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: checked ? p.primary : p.border,
                                width: 1.8,
                              ),
                            ),
                            child: checked
                                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
            child: LCButton(
              label: _selected.isEmpty
                  ? '请至少选择 1 本短语书'
                  : allSelected
                      ? '保存（全部短语书融合）'
                      : '保存（融合 ${_selected.length} 本短语书）',
              expanded: true,
              onPressed: _selected.isEmpty
                  ? null
                  : () async {
                      final nav = Navigator.of(context);
                      await context.read<AppState>().setPhraseMixBookIds(_selected.toList());
                      nav.pop(true);
                    },
            ),
          ),
        ],
      ),
    );
  }
}

