import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'word_detail_screen.dart';

class MasteredWordsScreen extends StatefulWidget {
  const MasteredWordsScreen({super.key});

  @override
  State<MasteredWordsScreen> createState() => _MasteredWordsScreenState();
}

class _MasteredWordsScreenState extends State<MasteredWordsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<WordEntry> _words = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load([String query = '']) async {
    final state = context.read<AppState>();
    final items = await state.database.getMasteredWords(query: query);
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
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '已掌握单词',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.text,
              ),
            ),
            if (!_loading) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: GlobalMeowColors.good.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_words.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: GlobalMeowColors.good,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 720,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => _load(v),
                  decoration: InputDecoration(
                    hintText: '搜索已掌握单词（英文 / 中文释义）',
                    hintStyle: TextStyle(color: p.textMuted, fontSize: 14),
                    prefixIcon: Icon(Icons.search_rounded, color: p.textMuted, size: 20),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: Icon(Icons.close_rounded, color: p.textMuted, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              _load('');
                            },
                          ),
                    filled: true,
                    fillColor: p.surface,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _words.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.verified_outlined,
                                    size: 52,
                                    color: p.textMuted,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _searchCtrl.text.trim().isEmpty
                                        ? '还没有已掌握的单词'
                                        : '没有找到匹配的已掌握单词',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: p.text,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _searchCtrl.text.trim().isEmpty
                                        ? '复习间隔达到 7 天以上的单词会自动归入这里'
                                        : '换个关键词试试',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                            itemCount: _words.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final word = _words[index];
                              final phonetic = state.accentId == 'en-US'
                                  ? word.phoneticUs
                                  : word.phoneticUk;
                              final days = word.card?.scheduledDays ?? 0;
                              final playbackKey = 'mastered:${word.id}';

                              return LCCard(
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => WordDetailScreen(word: word),
                                    ),
                                  );
                                },
                                padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
                                radius: GlobalMeowRadii.lg,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  word.headword,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w800,
                                                    color: p.text,
                                                  ),
                                                ),
                                              ),
                                              if (days > 0) ...[
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: GlobalMeowColors.good
                                                        .withValues(alpha: 0.14),
                                                    borderRadius: BorderRadius.circular(999),
                                                  ),
                                                  child: Text(
                                                    '$days 天',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                      color: GlobalMeowColors.good,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          if (phonetic.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              phonetic,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: p.textMuted,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 4),
                                          Text(
                                            word.meaningZh,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    LCIconButton(
                                      icon: Icons.volume_up_rounded,
                                      size: 36,
                                      onPressed: () {
                                        state.audio.speak(
                                          word.headword,
                                          playbackKey: playbackKey,
                                        );
                                      },
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: p.textMuted,
                                      size: 20,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
