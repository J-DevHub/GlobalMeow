import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'dictionary_search_screen.dart';

class WordDetailScreen extends StatefulWidget {
  final WordEntry word;

  const WordDetailScreen({super.key, required this.word});

  @override
  State<WordDetailScreen> createState() => _WordDetailScreenState();
}

class _WordDetailScreenState extends State<WordDetailScreen> {
  WordEntry? _baseWord;

  @override
  void initState() {
    super.initState();
    _loadBaseWord();
  }

  Future<void> _loadBaseWord() async {
    final state = context.read<AppState>();
    final found = await state.database.findBaseWord(widget.word);
    if (!mounted || found == null) return;
    setState(() => _baseWord = found);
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

  String _cardStateLabel(FsrsCard? card) {
    if (card == null || card.reps == 0) return '新词';
    if (card.isMastered) return '已掌握';
    switch (card.state) {
      case FsrsState.learning:
        return '学习中';
      case FsrsState.relearning:
        return '重新学习';
      case FsrsState.review:
        return '复习中';
      case FsrsState.newCard:
        return '新词';
    }
  }

  Color _cardStateColor(FsrsCard? card, GlobalMeowPalette p) {
    if (card == null || card.reps == 0) return p.primary;
    if (card.isMastered) return GlobalMeowColors.good;
    return GlobalMeowColors.hard;
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();
    final word = widget.word;
    final phonetic = state.accentId == 'en-US'
        ? (word.phoneticUs.isNotEmpty ? word.phoneticUs : word.phoneticUk)
        : (word.phoneticUk.isNotEmpty ? word.phoneticUk : word.phoneticUs);

    final combinedRelated = <RelatedWord>[
      if (_baseWord != null &&
          !word.relatedWords.any(
            (r) => r.term.toLowerCase() == _baseWord!.headword.toLowerCase(),
          ))
        RelatedWord(
          term: _baseWord!.headword,
          relationType: 'base',
          noteZh: _baseWord!.meaningZh,
        ),
      ...word.relatedWords,
    ];

    final ukKey = 'detail_uk:${word.id}';
    final usKey = 'detail_us:${word.id}';
    final otherKey = 'detail_other:${word.id}:${state.accentId}';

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
          '单词详情',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text),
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
                onChanged: (id) {
                  state.setAccent(id);
                  final key = id == 'en-GB'
                      ? ukKey
                      : id == 'en-US'
                          ? usKey
                          : 'detail_other:${word.id}:$id';
                  state.audio.speak(word.headword, accentId: id, playbackKey: key);
                },
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SelectionArea(
          child: LCConstrainedBody(
            maxWidth: 720,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
              children: [
                // Main word header card
                LCCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          LCBadge(
                            text: _cardStateLabel(word.card),
                            color: _cardStateColor(word.card, p),
                          ),
                          if (word.partOfSpeech.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            LCBadge(text: word.partOfSpeech, color: p.textSecondary),
                          ],
                          const Spacer(),
                          if (word.frequencyRank > 0)
                            Text(
                              '词频 #${word.frequencyRank}',
                              style: TextStyle(fontSize: 11, color: p.textMuted),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              word.headword,
                              style: TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.7,
                                color: p.text,
                              ),
                            ),
                          ),
                          LCIconButton(
                            icon: Icons.copy_rounded,
                            size: 36,
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: word.headword));
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text('已复制「${word.headword}」'),
                                    duration: const Duration(milliseconds: 1400),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                            },
                          ),
                        ],
                      ),
                    if (phonetic.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        phonetic,
                        style: TextStyle(
                          fontSize: 16,
                          color: p.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // Both UK & US chips start with identical neutral style and
                    // highlight + animate only when actively loading/playing.
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        LCAudioChip(
                          audio: state.audio,
                          playbackKey: ukKey,
                          label: '英音 ${word.phoneticUk.isNotEmpty ? word.phoneticUk : ''}'.trim(),
                          onTap: () => state.audio.speak(
                            word.headword,
                            accentId: 'en-GB',
                            playbackKey: ukKey,
                          ),
                        ),
                        LCAudioChip(
                          audio: state.audio,
                          playbackKey: usKey,
                          label: '美音 ${word.phoneticUs.isNotEmpty ? word.phoneticUs : ''}'.trim(),
                          onTap: () => state.audio.speak(
                            word.headword,
                            accentId: 'en-US',
                            playbackKey: usKey,
                          ),
                        ),
                        if (state.accentId != 'en-GB' && state.accentId != 'en-US')
                          LCAudioChip(
                            audio: state.audio,
                            playbackKey: otherKey,
                            label: '${state.activeAccent.flag} ${state.activeAccent.label}',
                            onTap: () => state.audio.speak(
                              word.headword,
                              playbackKey: otherKey,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Definitions card
              LCCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '释义',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textMuted),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      word.meaningZh,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: p.text,
                        height: 1.4,
                      ),
                    ),
                    if (word.definitionEn.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.surfaceAlt,
                          borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                        ),
                        child: Text(
                          word.definitionEn,
                          style: TextStyle(
                            fontSize: 13,
                            color: p.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (word.examples.isNotEmpty) ...[
                const SizedBox(height: 14),
                LCCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '示例句子',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...word.examples.map(
                        (ex) {
                          final exKey = 'detail_ex:${ex.sentence}';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Container(
                              padding: const EdgeInsets.all(14),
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
                                            fontWeight: FontWeight.w500,
                                            color: p.text,
                                            height: 1.45,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          ex.translationZh,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: p.textSecondary,
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  LCAudioIconButton(
                                    audio: state.audio,
                                    playbackKey: exKey,
                                    idleIcon: Icons.play_arrow_rounded,
                                    size: 34,
                                    onPressed: () => state.audio.speak(
                                      ex.sentence,
                                      playbackKey: exKey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],

              if (combinedRelated.isNotEmpty) ...[
                const SizedBox(height: 14),
                LCCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '原词与相关词汇',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...combinedRelated.map(
                        (r) {
                          final relKey = 'detail_rel:${r.term}';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Material(
                              color: p.surfaceAlt,
                              borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
                                onTap: () async {
                                  final navigator = Navigator.of(context);
                                  final target = r.relationType == 'base' && _baseWord != null
                                      ? _baseWord
                                      : await state.database.getWordByHeadword(r.term);
                                  if (!context.mounted) return;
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
                                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                                  child: Row(
                                    children: [
                                      LCBadge(
                                        text: r.relationLabel,
                                        color: _relationColor(r.relationType, p),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              r.term,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 15,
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
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: p.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      LCAudioIconButton(
                                        audio: state.audio,
                                        playbackKey: relKey,
                                        size: 32,
                                        onPressed: () => state.audio.speak(
                                          r.term,
                                          playbackKey: relKey,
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
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }
}
