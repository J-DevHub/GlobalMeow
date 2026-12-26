import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'word_detail_screen.dart';

const int kPhrasesPerGroup = 5;
const int kGroupsPerUnit = 4; // 20 phrases per unit

enum PhraseTrainMode { spelling, dictation }

extension PhraseTrainModeX on PhraseTrainMode {
  String get key => name;

  String get title {
    switch (this) {
      case PhraseTrainMode.spelling:
        return '拼写模式';
      case PhraseTrainMode.dictation:
        return '听写模式';
    }
  }

  String get subtitle {
    switch (this) {
      case PhraseTrainMode.spelling:
        return '看释义/例句拼出短语';
      case PhraseTrainMode.dictation:
        return '听发音写出短语';
    }
  }

  IconData get icon {
    switch (this) {
      case PhraseTrainMode.spelling:
        return Icons.edit_rounded;
      case PhraseTrainMode.dictation:
        return Icons.hearing_rounded;
    }
  }
}

/// Displays a phrasebook divided into Units (4 groups/unit) and Groups (5 phrases/group),
/// with a sticky bottom button that automatically continues from the user's progress.
class PhraseUnitsScreen extends StatefulWidget {
  final Wordbook book;

  const PhraseUnitsScreen({super.key, required this.book});

  @override
  State<PhraseUnitsScreen> createState() => _PhraseUnitsScreenState();
}

class _PhraseUnitsScreenState extends State<PhraseUnitsScreen> {
  List<WordEntry> _phrases = const [];
  Map<String, String> _progress = const {};
  bool _loading = true;
  int _expandedUnit = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  ({int unitIndex, int groupIndex, List<WordEntry> phrases})? _findNextGroup() {
    if (_phrases.isEmpty) return null;
    const perUnit = kPhrasesPerGroup * kGroupsPerUnit;
    final unitCount = (_phrases.length / perUnit).ceil();
    for (var u = 0; u < unitCount; u++) {
      final uStart = u * perUnit;
      final uEnd = (uStart + perUnit).clamp(0, _phrases.length);
      final unitItems = _phrases.sublist(uStart, uEnd);
      final gCount = (unitItems.length / kPhrasesPerGroup).ceil();
      for (var g = 0; g < gCount; g++) {
        final gStart = g * kPhrasesPerGroup;
        final gEnd = (gStart + kPhrasesPerGroup).clamp(0, unitItems.length);
        final groupItems = unitItems.sublist(gStart, gEnd);
        final doneAll = groupItems.every((w) => _progress[w.id] == 'mastered');
        if (!doneAll) {
          return (unitIndex: u, groupIndex: g, phrases: groupItems);
        }
      }
    }
    // All mastered: loop back to first group for review
    final firstEnd = kPhrasesPerGroup.clamp(0, _phrases.length);
    return (unitIndex: 0, groupIndex: 0, phrases: _phrases.sublist(0, firstEnd));
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final items = await state.database.getPhrasesByBook(
      widget.book.id,
      mixBookIds: state.phraseMixBookIds,
      limit: 3000,
    );
    final map = await state.database.getPhraseProgressMap(items.map((e) => e.id));
    if (!mounted) return;
    setState(() {
      _phrases = items;
      _progress = map;
      _loading = false;
      final next = _findNextGroup();
      if (next != null) {
        _expandedUnit = next.unitIndex;
      }
    });
  }

  Future<void> _openGroup(int unitIdx, int groupIdx, List<WordEntry> groupItems) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhraseGroupPreviewScreen(
          book: widget.book,
          unitIndex: unitIdx,
          groupIndex: groupIdx,
          phrases: groupItems,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final isCurrent = state.activePhraseBookId == widget.book.id;
    final masteredCount =
        _phrases.where((w) => _progress[w.id] == 'mastered').length;
    const perUnit = kPhrasesPerGroup * kGroupsPerUnit;
    final unitCount = (_phrases.length / perUnit).ceil();
    final nextGroup = _findNextGroup();
    final hasAnyProgress = _progress.isNotEmpty;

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
          widget.book.title,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.text),
        ),
        actions: [
          if (!isCurrent)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: GestureDetector(
                  onTap: () async {
                    await state.setActivePhraseBook(widget.book.id);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('已将「${widget.book.title}」设为当前短语书'),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(milliseconds: 1400),
                        ),
                      );
                  },
                  child: Text(
                    '设为当前',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.primary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : LCConstrainedBody(
                maxWidth: 760,
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                        children: [
                          LCCard(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.asset(
                                    widget.book.coverAsset,
                                    width: 58,
                                    height: 76,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.book.title,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: p.text,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '$unitCount 单元 · 共 ${_phrases.length} 条短语（$kGroupsPerUnit 组/单元，$kPhrasesPerGroup 条/组）',
                                        style: TextStyle(fontSize: 12, color: p.textMuted),
                                      ),
                                      const SizedBox(height: 10),
                                      LCProgressBar(
                                        value: _phrases.isEmpty
                                            ? 0
                                            : (masteredCount / _phrases.length).clamp(0.0, 1.0),
                                        height: 6,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '已掌握 $masteredCount / ${_phrases.length}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: p.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          for (var u = 0; u < unitCount; u++) ...[
                            _buildUnitCard(p, u, perUnit),
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    ),
                    if (nextGroup != null)
                      Container(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
                        decoration: BoxDecoration(
                          color: p.bg,
                          border: Border(
                            top: BorderSide(color: p.border.withValues(alpha: 0.6)),
                          ),
                        ),
                        child: LCButton(
                          label: hasAnyProgress
                              ? '继续学习（第 ${nextGroup.unitIndex + 1} 单元 · 第 ${nextGroup.groupIndex + 1} 组）'
                              : '开始学习',
                          icon: Icons.play_arrow_rounded,
                          expanded: true,
                          onPressed: () => _openGroup(
                            nextGroup.unitIndex,
                            nextGroup.groupIndex,
                            nextGroup.phrases,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildUnitCard(GlobalMeowPalette p, int unitIdx, int perUnit) {
    final start = unitIdx * perUnit;
    final end = (start + perUnit).clamp(0, _phrases.length);
    final unitItems = _phrases.sublist(start, end);
    final groupCount = (unitItems.length / kPhrasesPerGroup).ceil();
    final masteredInUnit =
        unitItems.where((w) => _progress[w.id] == 'mastered').length;
    final isExpanded = _expandedUnit == unitIdx;

    return LCCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(GlobalMeowRadii.xl),
            onTap: () => setState(() => _expandedUnit = isExpanded ? -1 : unitIdx),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: masteredInUnit == unitItems.length && unitItems.isNotEmpty
                          ? GlobalMeowColors.good.withValues(alpha: 0.14)
                          : p.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${unitIdx + 1}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: masteredInUnit == unitItems.length && unitItems.isNotEmpty
                            ? GlobalMeowColors.good
                            : p.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '第 ${unitIdx + 1} 单元',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: p.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$groupCount 组 · 已掌握 $masteredInUnit / ${unitItems.length}',
                          style: TextStyle(fontSize: 12, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: p.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                children: [
                  for (var g = 0; g < groupCount; g++) ...[
                    const SizedBox(height: 8),
                    _buildGroupTile(p, unitIdx, g, unitItems),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGroupTile(
    GlobalMeowPalette p,
    int unitIdx,
    int groupIdx,
    List<WordEntry> unitItems,
  ) {
    final gStart = groupIdx * kPhrasesPerGroup;
    final gEnd = (gStart + kPhrasesPerGroup).clamp(0, unitItems.length);
    final groupItems = unitItems.sublist(gStart, gEnd);
    final mastered = groupItems.where((w) => _progress[w.id] == 'mastered').length;
    final doneAll = mastered == groupItems.length && groupItems.isNotEmpty;

    return Material(
      color: p.surfaceAlt,
      borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
        onTap: () => _openGroup(unitIdx, groupIdx, groupItems),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '第 ${groupIdx + 1} 组',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      groupItems.map((e) => e.headword).take(3).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: p.textMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: doneAll
                      ? GlobalMeowColors.good.withValues(alpha: 0.14)
                      : p.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  doneAll
                      ? '已完成 $mastered/${groupItems.length}'
                      : '$mastered/${groupItems.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: doneAll ? GlobalMeowColors.good : p.primary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 18, color: p.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Preview list for a single 5-phrase group, with GO! button and 2-mode picker.
class PhraseGroupPreviewScreen extends StatelessWidget {
  final Wordbook book;
  final int unitIndex;
  final int groupIndex;
  final List<WordEntry> phrases;

  const PhraseGroupPreviewScreen({
    super.key,
    required this.book,
    required this.unitIndex,
    required this.groupIndex,
    required this.phrases,
  });

  Future<void> _pickModeAndStart(BuildContext context) async {
    PhraseTrainMode selected = PhraseTrainMode.dictation;
    final chosen = await showLCBottomSheet<PhraseTrainMode>(
      context: context,
      builder: (ctx) {
        final p = GlobalMeowPalette.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '选择训练模式',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: p.text,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      for (final mode in PhraseTrainMode.values) ...[
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setModalState(() => selected = mode),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 16,
                              ),
                              decoration: BoxDecoration(
                                color: selected == mode
                                    ? p.primarySoft
                                    : p.surfaceAlt,
                                borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                                border: Border.all(
                                  color: selected == mode ? p.primary : p.border,
                                  width: selected == mode ? 1.8 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    mode.icon,
                                    size: 28,
                                    color: selected == mode ? p.primary : p.textSecondary,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    mode.title,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: p.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    mode.subtitle,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: p.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (mode != PhraseTrainMode.values.last)
                          const SizedBox(width: 12),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  LCButton(
                    label: '开始训练',
                    expanded: true,
                    onPressed: () => Navigator.of(ctx).pop(selected),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (chosen == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhraseTrainerScreen(
          title: '第 ${unitIndex + 1} 单元 · 第 ${groupIndex + 1} 组',
          phrases: phrases,
          mode: chosen,
        ),
      ),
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
          '第 ${unitIndex + 1} 单元 · 第 ${groupIndex + 1} 组',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.text),
        ),
      ),
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 720,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '预习一下本组的 ${phrases.length} 条短语，然后开始训练巩固记忆吧！',
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                  itemCount: phrases.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final item = phrases[i];
                    final key = 'phr_preview:${item.id}';
                    return LCCard(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => WordDetailScreen(word: item),
                          ),
                        );
                      },
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.headword,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: p.text,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  item.meaningZh,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: p.textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          LCAudioIconButton(
                            audio: state.audio,
                            playbackKey: key,
                            size: 38,
                            backgroundColor: p.primarySoft,
                            iconColor: p.primary,
                            onPressed: () => state.audio.speak(
                              item.headword,
                              playbackKey: key,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: LCButton(
                  label: 'GO!',
                  expanded: true,
                  onPressed: () => _pickModeAndStart(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive trainer for a 5-phrase group supporting Spelling and Dictation,
/// filling typed words directly into the inline blanks above and showing feedback at the top.
class PhraseTrainerScreen extends StatefulWidget {
  final String title;
  final List<WordEntry> phrases;
  final PhraseTrainMode mode;

  const PhraseTrainerScreen({
    super.key,
    required this.title,
    required this.phrases,
    required this.mode,
  });

  @override
  State<PhraseTrainerScreen> createState() => _PhraseTrainerScreenState();
}

class _PhraseTrainerScreenState extends State<PhraseTrainerScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  int _index = 0;
  int _passedCount = 0;
  bool _showHint = false;
  bool? _lastCorrect;

  @override
  void initState() {
    super.initState();
    _inputCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.mode == PhraseTrainMode.dictation && widget.phrases.isNotEmpty) {
        context.read<AppState>().audio.speak(
              widget.phrases.first.headword,
              playbackKey: 'phr_train:${widget.phrases.first.id}',
            );
      }
    });
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z0-9'\s]"), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  ({String prefix, String suffix, String promptZh, bool hasSentence}) _splitPrompt(
    WordEntry item,
  ) {
    final lowerHead = item.headword.trim().toLowerCase();
    for (final ex in item.examples) {
      final idx = ex.sentence.toLowerCase().indexOf(lowerHead);
      if (idx >= 0) {
        return (
          prefix: ex.sentence.substring(0, idx),
          suffix: ex.sentence.substring(idx + lowerHead.length),
          promptZh: ex.translationZh.isNotEmpty ? ex.translationZh : item.meaningZh,
          hasSentence: true,
        );
      }
    }
    return (prefix: '', suffix: '', promptZh: item.meaningZh, hasSentence: false);
  }

  Future<void> _submitResult(bool passed) async {
    final state = context.read<AppState>();
    final item = widget.phrases[_index];
    await state.recordPhraseResult(
      phraseId: item.id,
      mode: widget.mode.key,
      passed: passed,
    );
    if (!mounted) return;
    if (passed) _passedCount++;
    final nextIdx = _index + 1;
    setState(() {
      _index = nextIdx;
      _inputCtrl.clear();
      _showHint = false;
      _lastCorrect = null;
    });
    if (nextIdx < widget.phrases.length) {
      _focusNode.requestFocus();
      if (widget.mode == PhraseTrainMode.dictation) {
        final next = widget.phrases[nextIdx];
        state.audio.speak(next.headword, playbackKey: 'phr_train:${next.id}');
      }
    }
  }

  void _checkTypedAnswer() {
    final item = widget.phrases[_index];
    final ok = _normalize(_inputCtrl.text) == _normalize(item.headword);
    setState(() {
      _lastCorrect = ok;
      if (!ok) _showHint = true;
    });
    if (ok) {
      context.read<AppState>().audio.speak(
            item.headword,
            playbackKey: 'phr_train:${item.id}',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final isDone = _index >= widget.phrases.length;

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
          widget.mode.title,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.text),
        ),
      ),
      body: SafeArea(
        child: isDone
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_rounded,
                        size: 64,
                        color: GlobalMeowColors.good,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '本组训练完成！',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${widget.title} · 已掌握 $_passedCount / ${widget.phrases.length}',
                        style: TextStyle(fontSize: 14, color: p.textSecondary),
                      ),
                      const SizedBox(height: 24),
                      LCButton(
                        label: '返回短语列表',
                        expanded: true,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              )
            : _buildActiveCard(p, state, widget.phrases[_index]),
      ),
    );
  }

  Widget _buildActiveCard(
    GlobalMeowPalette p,
    AppState state,
    WordEntry item,
  ) {
    final targetTokens = item.headword.trim().split(RegExp(r'\s+'));
    final typedTokens = _inputCtrl.text.trim().isEmpty
        ? const <String>[]
        : _inputCtrl.text.trimLeft().split(RegExp(r'\s+'));
    final prompt = _splitPrompt(item);
    final playKey = 'phr_train:${item.id}';
    final progress = widget.phrases.isEmpty
        ? 0.0
        : (_index / widget.phrases.length).clamp(0.0, 1.0);

    return LCConstrainedBody(
      maxWidth: 640,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
        children: [
          Row(
            children: [
              Expanded(child: LCProgressBar(value: progress, height: 6)),
              const SizedBox(width: 12),
              Text(
                '$_index / ${widget.phrases.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
          // Feedback banner placed at the TOP so the soft keyboard never covers it.
          if (_lastCorrect != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: _lastCorrect!
                    ? GlobalMeowColors.good.withValues(alpha: 0.14)
                    : GlobalMeowColors.again.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _lastCorrect!
                      ? GlobalMeowColors.good.withValues(alpha: 0.4)
                      : GlobalMeowColors.again.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _lastCorrect!
                        ? Icons.check_circle_rounded
                        : Icons.error_rounded,
                    size: 20,
                    color: _lastCorrect!
                        ? GlobalMeowColors.good
                        : GlobalMeowColors.again,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastCorrect!
                          ? '回答正确！${item.headword}'
                          : '正确答案：${item.headword}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _lastCorrect!
                            ? GlobalMeowColors.good
                            : GlobalMeowColors.again,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () => _focusNode.requestFocus(),
            child: LCCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    prompt.promptZh,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                      height: 1.45,
                    ),
                  ),
                  if (item.definitionEn.isNotEmpty && _showHint) ...[
                    const SizedBox(height: 8),
                    Text(
                      item.definitionEn,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: p.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  // Sentence + inline blanks filled live as the user types!
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 6,
                    runSpacing: 10,
                    children: [
                      if (prompt.hasSentence && prompt.prefix.trim().isNotEmpty)
                        Text(
                          prompt.prefix.trim(),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                            height: 1.4,
                          ),
                        ),
                      for (var i = 0; i < targetTokens.length; i++)
                        _buildBlankSlot(
                          p: p,
                          targetWord: targetTokens[i],
                          typedWord: i < typedTokens.length ? typedTokens[i] : '',
                          isActiveSlot: _lastCorrect == null &&
                              i == (typedTokens.isEmpty ? 0 : (typedTokens.length - 1).clamp(0, targetTokens.length - 1)),
                        ),
                      if (prompt.hasSentence && prompt.suffix.trim().isNotEmpty)
                        Text(
                          prompt.suffix.trim(),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                            height: 1.4,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      LCAudioChip(
                        audio: state.audio,
                        playbackKey: playKey,
                        label: '播放发音',
                        onTap: () => state.audio.speak(
                          item.headword,
                          playbackKey: playKey,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => setState(() => _showHint = true),
                        icon: Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 16,
                          color: p.primary,
                        ),
                        label: Text(
                          '提示',
                          style: TextStyle(
                            color: p.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Single live input synced directly into the blanks above
                  TextField(
                    controller: _inputCtrl,
                    focusNode: _focusNode,
                    autofocus: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      if (_lastCorrect == null) {
                        _checkTypedAnswer();
                      } else {
                        _submitResult(_lastCorrect!);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: targetTokens.length > 1
                          ? '输入 ${targetTokens.length} 个词（空格分隔），实时填入上方横线'
                          : '输入短语，实时填入上方横线',
                      hintStyle: TextStyle(color: p.textMuted, fontSize: 13),
                      filled: true,
                      fillColor: p.surfaceAlt,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                        borderSide: BorderSide(color: p.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
                        borderSide: BorderSide(color: p.primary, width: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_lastCorrect == null)
            LCButton(
              label: '检查答案',
              expanded: true,
              onPressed: _checkTypedAnswer,
            )
          else
            LCButton(
              label: '下一条',
              expanded: true,
              onPressed: () => _submitResult(_lastCorrect!),
            ),
        ],
      ),
    );
  }

  Widget _buildBlankSlot({
    required GlobalMeowPalette p,
    required String targetWord,
    required String typedWord,
    required bool isActiveSlot,
  }) {
    final minWidth = (targetWord.length * 11.5).clamp(48.0, 140.0);
    final wordOk = _lastCorrect == null
        ? null
        : _normalize(typedWord) == _normalize(targetWord);

    final Color lineColor = wordOk == true
        ? GlobalMeowColors.good
        : wordOk == false
            ? GlobalMeowColors.again
            : isActiveSlot
                ? p.primary
                : p.textMuted;

    final String display;
    final Color textColor;
    if (typedWord.isNotEmpty) {
      display = typedWord;
      textColor = wordOk == true
          ? GlobalMeowColors.good
          : wordOk == false
              ? GlobalMeowColors.again
              : p.text;
    } else if (_showHint && targetWord.isNotEmpty) {
      display = targetWord[0];
      textColor = p.primary.withValues(alpha: 0.7);
    } else {
      display = '';
      textColor = p.text;
    }

    return Container(
      constraints: BoxConstraints(minWidth: minWidth),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: lineColor,
            width: isActiveSlot || wordOk != null ? 2.2 : 1.5,
          ),
        ),
      ),
      child: Text(
        display,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: textColor,
        ),
      ),
    );
  }
}
