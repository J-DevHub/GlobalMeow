import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'word_detail_screen.dart';

const int kPhrasesPerGroup = 5;
const int kGroupsPerUnit = 4; // 20 phrases per unit

enum PhraseTrainMode { spelling, dictation, retelling }

extension PhraseTrainModeX on PhraseTrainMode {
  String get key => name;

  String get title {
    switch (this) {
      case PhraseTrainMode.spelling:
        return '拼写模式';
      case PhraseTrainMode.dictation:
        return '听写模式';
      case PhraseTrainMode.retelling:
        return '复述模式';
    }
  }

  String get subtitle {
    switch (this) {
      case PhraseTrainMode.spelling:
        return '看释义拼出短语';
      case PhraseTrainMode.dictation:
        return '听发音写出短语';
      case PhraseTrainMode.retelling:
        return '遮挡提示并复述';
    }
  }

  IconData get icon {
    switch (this) {
      case PhraseTrainMode.spelling:
        return Icons.edit_rounded;
      case PhraseTrainMode.dictation:
        return Icons.hearing_rounded;
      case PhraseTrainMode.retelling:
        return Icons.record_voice_over_rounded;
    }
  }
}

/// Displays a phrasebook divided into Units (4 groups/unit) and Groups (5 phrases/group).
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
    });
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
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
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
        onTap: () async {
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
        },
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
                  doneAll ? '已完成 $mastered/${groupItems.length}' : '$mastered/${groupItems.length}',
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

/// Preview list for a single 5-phrase group, with GO! button and mode picker.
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
                                horizontal: 8,
                                vertical: 14,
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
                                    size: 26,
                                    color: selected == mode ? p.primary : p.textSecondary,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    mode.title,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: p.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    mode.subtitle,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: p.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (mode != PhraseTrainMode.values.last)
                          const SizedBox(width: 10),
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

/// Interactive trainer for a 5-phrase group supporting Spelling, Dictation, and Retelling.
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
  final SpeechToText _stt = SpeechToText();
  int _index = 0;
  int _passedCount = 0;
  bool _showHint = false;
  bool _revealedRetell = false;
  bool? _lastCorrect;
  bool _sttAvailable = false;
  bool _sttInitialized = false;
  bool _isListening = false;
  String _spokenText = '';
  String _sttMessage = '';

  @override
  void initState() {
    super.initState();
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
    _stt.stop();
    _inputCtrl.dispose();
    super.dispose();
  }

  String _normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z0-9'\s]"), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  bool _matchesSpoken(String spoken, String target) {
    final sNorm = _normalize(spoken);
    final tNorm = _normalize(target);
    if (sNorm.isEmpty || tNorm.isEmpty) return false;
    if (sNorm == tNorm || sNorm.contains(tNorm)) return true;
    final targetWords = tNorm.split(' ').where((w) => w.isNotEmpty).toList();
    final spokenWords = sNorm.split(' ').where((w) => w.isNotEmpty).toSet();
    if (targetWords.isEmpty) return false;
    final matched = targetWords.where(spokenWords.contains).length;
    return matched == targetWords.length ||
        (targetWords.length >= 3 && matched >= targetWords.length - 1);
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _stt.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    if (!_sttInitialized) {
      try {
        final ok = await _stt.initialize(
          onStatus: (status) {
            if (!mounted) return;
            if (status == 'done' || status == 'notListening') {
              setState(() => _isListening = false);
            }
          },
          onError: (err) {
            if (!mounted) return;
            setState(() {
              _isListening = false;
              _sttMessage = '语音识别不可用：${err.errorMsg}';
            });
          },
        );
        _sttInitialized = true;
        _sttAvailable = ok;
      } catch (_) {
        _sttInitialized = true;
        _sttAvailable = false;
      }
    }

    if (!_sttAvailable) {
      if (mounted) {
        setState(() {
          _sttMessage = '当前设备未检测到可用的本地语音识别服务，请使用下方自评按钮';
        });
      }
      return;
    }

    if (!mounted) return;
    final state = context.read<AppState>();
    final locale = state.accentId.replaceAll('-', '_');
    setState(() {
      _isListening = true;
      _spokenText = '';
      _sttMessage = '';
      _lastCorrect = null;
    });

    await _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: locale.startsWith('en_') ? locale : 'en_US',
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
      ),
      onResult: (result) {
        if (!mounted || _index >= widget.phrases.length) return;
        final text = result.recognizedWords.trim();
        final item = widget.phrases[_index];
        final matched = _matchesSpoken(text, item.headword);
        setState(() {
          _spokenText = text;
          if (result.finalResult || matched) {
            _lastCorrect = matched;
            _revealedRetell = true;
            if (matched) _isListening = false;
          }
        });
        if (matched) {
          _stt.stop();
        }
      },
    );
  }

  Future<void> _submitResult(bool passed) async {
    if (_isListening) {
      await _stt.stop();
    }
    if (!mounted) return;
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
      _revealedRetell = false;
      _lastCorrect = null;
      _isListening = false;
      _spokenText = '';
      _sttMessage = '';
    });
    if (nextIdx < widget.phrases.length && widget.mode == PhraseTrainMode.dictation) {
      final next = widget.phrases[nextIdx];
      state.audio.speak(next.headword, playbackKey: 'phr_train:${next.id}');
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
                      Icon(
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
    final tokens = item.headword.split(RegExp(r'\s+'));
    final playKey = 'phr_train:${item.id}';
    final progress = widget.phrases.isEmpty
        ? 0.0
        : (_index / widget.phrases.length).clamp(0.0, 1.0);

    return LCConstrainedBody(
      maxWidth: 640,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
        child: Column(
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
            const SizedBox(height: 22),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LCCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.meaningZh,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: p.text,
                              height: 1.45,
                            ),
                          ),
                          if (item.definitionEn.isNotEmpty && _showHint) ...[
                            const SizedBox(height: 10),
                            Text(
                              item.definitionEn,
                              style: TextStyle(
                                fontSize: 13,
                                color: p.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          if (widget.mode == PhraseTrainMode.retelling)
                            GestureDetector(
                              onTap: () => setState(() => _revealedRetell = !_revealedRetell),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final t in tokens)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _revealedRetell
                                            ? p.primarySoft
                                            : GlobalMeowColors.good.withValues(alpha: 0.85),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        _revealedRetell ? t : ' ' * (t.length + 1),
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          color: _revealedRetell
                                              ? p.primary
                                              : Colors.transparent,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            )
                          else ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                for (final t in tokens)
                                  Text(
                                    _showHint
                                        ? '${t[0]}${'_' * (t.length - 1).clamp(1, 10)}'
                                        : '_' * t.length.clamp(3, 10),
                                    style: TextStyle(
                                      fontSize: 20,
                                      letterSpacing: 1.5,
                                      fontWeight: FontWeight.w700,
                                      color: p.primary,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _inputCtrl,
                              autofocus: true,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _checkTypedAnswer(),
                              decoration: InputDecoration(
                                hintText: '请输入完整短语...',
                                hintStyle: TextStyle(color: p.textMuted),
                                filled: true,
                                fillColor: p.surfaceAlt,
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
                          const SizedBox(height: 14),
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
                              if (widget.mode != PhraseTrainMode.retelling)
                                TextButton.icon(
                                  onPressed: () => setState(() => _showHint = true),
                                  icon: Icon(Icons.lightbulb_outline_rounded, size: 16, color: p.primary),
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
                          if (_lastCorrect != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: _lastCorrect!
                                    ? GlobalMeowColors.good.withValues(alpha: 0.12)
                                    : GlobalMeowColors.again.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _lastCorrect!
                                    ? '正确！${item.headword}'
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
                        ],
                      ),
                    ),
                    if (widget.mode == PhraseTrainMode.retelling) ...[
                      const SizedBox(height: 14),
                      if (_spokenText.isNotEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: p.surfaceAlt,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.border),
                          ),
                          child: Text(
                            '识别到：$_spokenText',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      if (_sttMessage.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _sttMessage,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: GlobalMeowColors.hard,
                            ),
                          ),
                        ),
                      Center(
                        child: Text(
                          _isListening
                              ? '正在聆听，请直接读出短语...'
                              : (_revealedRetell ? '点击色块可重新遮挡' : '点击遮挡色块可查看提示，或点下方麦克风复述'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5, color: p.textMuted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.mode == PhraseTrainMode.retelling)
              Column(
                children: [
                  if (_lastCorrect == true)
                    LCButton(
                      label: '下一条',
                      expanded: true,
                      onPressed: () => _submitResult(true),
                    )
                  else ...[
                    LCButton(
                      label: _isListening ? '停止识别' : '点击开口复述（本地 STT）',
                      icon: _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                      expanded: true,
                      onPressed: _toggleListening,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: LCButton(
                            label: '流利复述',
                            variant: LCButtonVariant.secondary,
                            onPressed: () => _submitResult(true),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: LCButton(
                            label: '无法复述',
                            variant: LCButtonVariant.secondary,
                            onPressed: () => _submitResult(false),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              )
            else if (_lastCorrect == null)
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
      ),
    );
  }
}
