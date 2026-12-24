import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/fsrs.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'dictionary_search_screen.dart';
import 'word_detail_screen.dart';

class StudyScreen extends StatefulWidget {
  final String wordbookId;
  final String wordbookTitle;
  final bool shuffle;

  const StudyScreen({
    super.key,
    required this.wordbookId,
    required this.wordbookTitle,
    this.shuffle = false,
  });

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  List<WordEntry> _queue = const [];
  int _index = 0;
  int _initialTotal = 0;
  final Set<String> _completedWordIds = <String>{};
  final Map<String, int> _lapseCount = <String, int>{};
  final Map<String, int> _verifyPassed = <String, int>{};
  final Random _rng = Random();
  final Map<String, WordEntry?> _baseWordCache = {};
  bool _isFlipped = false;
  bool _loading = true;
  bool _persistingSession = true;

  @override
  void initState() {
    super.initState();
    _loadQueue();
  }

  void _prefetchBaseWord(WordEntry word) {
    if (_baseWordCache.containsKey(word.id)) return;
    _baseWordCache[word.id] = null;
    final state = context.read<AppState>();
    state.database.findBaseWord(word).then((base) {
      if (!mounted || base == null) return;
      setState(() {
        _baseWordCache[word.id] = base;
      });
    });
  }

  Future<void> _loadQueue({bool ignoreDailyLimit = false}) async {
    setState(() => _loading = true);
    final state = context.read<AppState>();
    _persistingSession = !widget.shuffle && !ignoreDailyLimit;
    final items = await state.buildOrResumeQueue(
      bookId: widget.wordbookId,
      shuffle: widget.shuffle,
      ignoreDailyLimit: ignoreDailyLimit,
      extraBatchSize: 10,
    );
    if (!mounted) return;
    final uniqueIds = items.map((w) => w.id).toSet();
    setState(() {
      _queue = items;
      _index = 0;
      _initialTotal = uniqueIds.length;
      _completedWordIds.clear();
      _lapseCount.clear();
      _verifyPassed.clear();
      _isFlipped = false;
      _loading = false;
    });
    if (items.isNotEmpty) {
      _prefetchBaseWord(items.first);
      if (state.autoPlayAudio) {
        state.audio.speak(
          items.first.headword,
          playbackKey: 'study_word:${items.first.id}',
        );
      }
    }
  }

  /// Inserts [word] into [queue] after [_index] with dynamic spacing, avoiding
  /// placing the exact same word back-to-back whenever possible.
  void _insertWithSpacing(List<WordEntry> queue, WordEntry word, int offset) {
    final minIdx = (_index + 1).clamp(0, queue.length);
    var insertAt = (_index + offset).clamp(minIdx, queue.length);
    if (insertAt > minIdx &&
        insertAt < queue.length &&
        queue[insertAt - 1].id == word.id) {
      insertAt = (insertAt + 1).clamp(minIdx, queue.length);
    }
    queue.insert(insertAt, word);
  }

  Future<void> _rate(FsrsRating rating) async {
    if (_index >= _queue.length) return;
    final state = context.read<AppState>();
    final current = _queue[_index];
    final res = await state.submitReview(current, rating);

    if (!mounted) return;
    final updatedWord = current.copyWithCard(res.card);
    final nextQueue = List<WordEntry>.from(_queue);
    final remainingAfterCurrent = nextQueue.length - (_index + 1);
    final prevLapses = _lapseCount[current.id] ?? 0;

    if (!res.graduatedToday) {
      // 不认识 / 模糊：动态拉长间隔 + 随机抖动，彻底打破固定 +4 死循环
      final lapses = prevLapses + 1;
      _lapseCount[current.id] = lapses;
      _verifyPassed[current.id] = 0;
      final int offset;
      if (rating == FsrsRating.hard) {
        // 模糊：后插 6~10 词
        offset = 6 + _rng.nextInt(5);
      } else if (lapses == 1) {
        // 首次不认识：后插 3~6 词（快速建立印象，随机打乱顺序）
        offset = 3 + _rng.nextInt(4);
      } else if (lapses == 2) {
        // 二次不认识：后插 5~9 词（放行新词进场，避免 4 词死磕）
        offset = 5 + _rng.nextInt(5);
      } else {
        // 顽固词：后插 7~12 词（拉大穿插干扰间隔）
        offset = 7 + _rng.nextInt(6);
      }
      _insertWithSpacing(nextQueue, updatedWord, offset);
    } else if (rating == FsrsRating.good &&
        prevLapses > 0 &&
        (_verifyPassed[current.id] ?? 0) == 0 &&
        remainingAfterCurrent >= 2) {
      // 防「趁热打铁」假认识：曾点过不认识/模糊的词，首次点「认识」后
      // 延迟 10~16 词（或本轮末尾抽查区）二次抽查，经过其他词干扰后仍认识才真正毕业
      _verifyPassed[current.id] = 1;
      final delayedOffset = 10 + _rng.nextInt(7);
      _insertWithSpacing(nextQueue, updatedWord, delayedOffset);
    } else {
      _completedWordIds.add(current.id);
    }

    final nextIndex = _index + 1;
    setState(() {
      _queue = nextQueue;
      _index = nextIndex;
      _isFlipped = false;
    });

    if (_persistingSession) {
      final remainingIds = nextIndex < nextQueue.length
          ? nextQueue.sublist(nextIndex).map((w) => w.id).toSet().toList()
          : const <String>[];
      await state.saveSessionQueue(widget.wordbookId, remainingIds);
    }

    if (nextIndex < nextQueue.length) {
      final nextWord = nextQueue[nextIndex];
      _prefetchBaseWord(nextWord);
      if (state.autoPlayAudio) {
        state.audio.speak(
          nextWord.headword,
          playbackKey: 'study_word:${nextWord.id}',
        );
      }
    }
  }

  Color _relationColor(String type, GlobalMeowPalette p) {
    switch (type) {
      case 'base':
        return p.primary;
      case 'synonym':
        return GlobalMeowColors.good;
      case 'antonym':
        return GlobalMeowColors.again;
      case 'similar_form':
        return GlobalMeowColors.hard;
      default:
        return p.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final isDone = !_loading && _index >= _queue.length;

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
          widget.wordbookTitle,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: LCSelect<String>(
                title: '切换发音口音',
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
                onChanged: (id) async {
                  await state.setAccent(id);
                  if (_index < _queue.length) {
                    state.audio.speak(_queue[_index].headword, accentId: id);
                  }
                },
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : isDone
                ? _buildDoneState(context, p, state)
                : _buildCardSession(context, p, state),
      ),
    );
  }

  Widget _buildDoneState(BuildContext context, GlobalMeowPalette p, AppState state) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlobalMeowMascotIcon(
              size: 92,
              borderRadius: 26,
              hasMedal: state.hasStreakMedal,
            ),
            const SizedBox(height: 20),
            Text(
              _completedWordIds.isNotEmpty ? '本组已完成！' : '今日目标已完成',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: p.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _completedWordIds.isNotEmpty
                  ? '本轮完成 ${_completedWordIds.length} 词巩固，FSRS 已为你安排好下次复习时间。'
                  : '你已完成今日计划，休息一下，或者再来一组继续挑战！',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: p.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 24),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                children: [
                  LCButton(
                    label: '再来一组 (10 词)',
                    icon: Icons.replay_rounded,
                    expanded: true,
                    onPressed: () => _loadQueue(ignoreDailyLimit: true),
                  ),
                  const SizedBox(height: 10),
                  LCButton(
                    label: '返回首页',
                    icon: Icons.check_rounded,
                    variant: LCButtonVariant.secondary,
                    expanded: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardSession(BuildContext context, GlobalMeowPalette p, AppState state) {
    final word = _queue[_index];
    final total = _initialTotal > 0 ? _initialTotal : _queue.length;
    final done = _completedWordIds.length.clamp(0, total);
    final progress = total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    final phonetic = state.accentId == 'en-US' ? word.phoneticUs : word.phoneticUk;

    return LCConstrainedBody(
      maxWidth: 580,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: LCProgressBar(value: progress, height: 7)),
              const SizedBox(width: 12),
              Text(
                '$done / $total',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LCFlipCard(
              isFlipped: _isFlipped,
              onTap: () {
                if (!_isFlipped) setState(() => _isFlipped = true);
              },
              front: _buildFrontCard(p, state, word, phonetic),
              back: _buildBackCard(p, state, word, phonetic),
            ),
          ),
          const SizedBox(height: 16),
          if (!_isFlipped)
            LCButton(
              label: '显示释义与例句',
              icon: Icons.visibility_rounded,
              expanded: true,
              padding: const EdgeInsets.symmetric(vertical: 16),
              onPressed: () => setState(() => _isFlipped = true),
            )
          else
            Row(
              children: [
                LCRatingButton(
                  label: '不认识',
                  color: GlobalMeowColors.again,
                  softColor: p.isDark ? GlobalMeowColors.againSoftDark : GlobalMeowColors.againSoft,
                  onTap: () => _rate(FsrsRating.again),
                ),
                const SizedBox(width: 8),
                LCRatingButton(
                  label: '模糊',
                  color: GlobalMeowColors.hard,
                  softColor: p.isDark ? GlobalMeowColors.hardSoftDark : GlobalMeowColors.hardSoft,
                  onTap: () => _rate(FsrsRating.hard),
                ),
                const SizedBox(width: 8),
                LCRatingButton(
                  label: '认识',
                  color: GlobalMeowColors.good,
                  softColor: p.isDark ? GlobalMeowColors.goodSoftDark : GlobalMeowColors.goodSoft,
                  onTap: () => _rate(FsrsRating.good),
                ),
                const SizedBox(width: 8),
                LCRatingButton(
                  label: '掌握',
                  color: GlobalMeowColors.easy,
                  softColor: p.isDark ? GlobalMeowColors.easySoftDark : GlobalMeowColors.easySoft,
                  onTap: () => _rate(FsrsRating.easy),
                ),
              ],
            ),
        ],
      ),
      ),
    );
  }

  Widget _buildFrontCard(
    GlobalMeowPalette p,
    AppState state,
    WordEntry word,
    String phonetic,
  ) {
    final wordAudioKey = 'study_word:${word.id}';
    return LCCard(
      padding: const EdgeInsets.all(28),
      radius: GlobalMeowRadii.xxl,
      child: Column(
        children: [
          Row(
            children: [
              LCBadge(
                text: word.card == null ? '新词' : '复习',
                color: word.card == null ? p.primary : GlobalMeowColors.hard,
              ),
              const Spacer(),
              Text(
                state.activeAccent.label,
                style: TextStyle(fontSize: 12, color: p.textMuted),
              ),
            ],
          ),
          const Spacer(),
          Text(
            word.headword,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 38,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: p.text,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            phonetic,
            style: TextStyle(
              fontSize: 16,
              color: p.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 22),
          LCAudioChip(
            audio: state.audio,
            playbackKey: wordAudioKey,
            label: '点击朗读 · ${state.activeAccent.flag}',
            onTap: () => state.audio.speak(word.headword, playbackKey: wordAudioKey),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          ),
          const Spacer(),
          Text(
            '轻触卡片任意位置翻面回忆释义',
            style: TextStyle(fontSize: 12, color: p.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildBackCard(
    GlobalMeowPalette p,
    AppState state,
    WordEntry word,
    String phonetic,
  ) {
    final wordAudioKey = 'study_word:${word.id}';
    final baseWord = _baseWordCache[word.id];
    final combinedRelated = <RelatedWord>[
      if (baseWord != null &&
          !word.relatedWords.any(
            (r) => r.term.toLowerCase() == baseWord.headword.toLowerCase(),
          ))
        RelatedWord(
          term: baseWord.headword,
          relationType: 'base',
          noteZh: baseWord.meaningZh,
        ),
      ...word.relatedWords,
    ];
    return LCCard(
      padding: const EdgeInsets.all(22),
      radius: GlobalMeowRadii.xxl,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        word.headword,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        word.partOfSpeech.isNotEmpty
                            ? '$phonetic  ·  ${word.partOfSpeech}'
                            : phonetic,
                        style: TextStyle(fontSize: 13, color: p.textMuted),
                      ),
                    ],
                  ),
                ),
                LCAudioIconButton(
                  audio: state.audio,
                  playbackKey: wordAudioKey,
                  backgroundColor: p.primarySoft,
                  iconColor: p.primary,
                  onPressed: () =>
                      state.audio.speak(word.headword, playbackKey: wordAudioKey),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.primarySoft,
                borderRadius: BorderRadius.circular(GlobalMeowRadii.lg),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    word.meaningZh,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                    ),
                  ),
                  if (word.definitionEn.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      word.definitionEn,
                      style: TextStyle(fontSize: 13, color: p.textSecondary, height: 1.4),
                    ),
                  ],
                ],
              ),
            ),
            if (word.examples.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                '示例句子',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text),
              ),
              const SizedBox(height: 8),
              ...word.examples.map(
                (ex) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ex.sentence,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: p.text,
                                  height: 1.4,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ex.translationZh,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        LCAudioIconButton(
                          audio: state.audio,
                          playbackKey: 'study_ex:${ex.sentence}',
                          idleIcon: Icons.play_arrow_rounded,
                          size: 32,
                          onPressed: () => state.audio.speak(
                            ex.sentence,
                            playbackKey: 'study_ex:${ex.sentence}',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (combinedRelated.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '相关与相似词汇',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text),
              ),
              const SizedBox(height: 8),
              ...combinedRelated.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        final target = await state.database.getWordByHeadword(r.term);
                        if (!mounted) return;
                        if (target != null) {
                          navigator.push(
                            MaterialPageRoute(
                              builder: (_) => WordDetailScreen(word: target),
                            ),
                          );
                        } else {
                          navigator.push(
                            MaterialPageRoute(
                              builder: (_) => DictionarySearchScreen(initialQuery: r.term),
                            ),
                          );
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                        child: Row(
                          children: [
                            LCBadge(
                              text: r.relationLabel,
                              color: _relationColor(r.relationType, p),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.term,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: p.text,
                                    ),
                                  ),
                                  if (r.noteZh.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      r.noteZh,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            LCAudioIconButton(
                              audio: state.audio,
                              playbackKey: 'study_rel:${r.term}',
                              size: 30,
                              onPressed: () => state.audio.speak(
                                r.term,
                                playbackKey: 'study_rel:${r.term}',
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: p.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
