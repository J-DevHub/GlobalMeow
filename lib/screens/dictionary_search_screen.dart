import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design_system/design_system.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'word_detail_screen.dart';

class DictionarySearchScreen extends StatefulWidget {
  final String initialQuery;

  const DictionarySearchScreen({super.key, this.initialQuery = ''});

  @override
  State<DictionarySearchScreen> createState() => _DictionarySearchScreenState();
}

class _DictionarySearchScreenState extends State<DictionarySearchScreen> {
  late final TextEditingController _controller;
  Timer? _debounce;
  List<WordEntry> _results = const [];
  bool _loading = false;
  bool _hasSearched = false;

  static const List<String> _suggestions = [
    '算法',
    '金融',
    'adapt',
    'serendipity',
    '法律',
    'medical',
  ];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) {
      _runSearch(widget.initialQuery);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _results = const [];
        _loading = false;
        _hasSearched = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () => _runSearch(value));
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    setState(() => _loading = true);
    final state = context.read<AppState>();
    final items = await state.database.searchDictionary(trimmed);
    if (!mounted) return;
    setState(() {
      _results = items;
      _loading = false;
      _hasSearched = true;
    });
  }

  void _applySuggestion(String term) {
    _controller.text = term;
    _controller.selection = TextSelection.collapsed(offset: term.length);
    _runSearch(term);
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 14,
        title: Row(
          children: [
            LCIconButton(
              icon: Icons.arrow_back_rounded,
              size: 38,
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _controller,
                autofocus: widget.initialQuery.isEmpty,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: _runSearch,
                style: TextStyle(fontSize: 15, color: p.text),
                decoration: InputDecoration(
                  hintText: '搜索英文单词或中文释义...',
                  hintStyle: TextStyle(color: p.textMuted, fontSize: 14),
                  prefixIcon: Icon(Icons.search_rounded, color: p.textMuted, size: 20),
                  suffixIcon: _controller.text.isEmpty
                      ? null
                      : IconButton(
                          icon: Icon(Icons.close_rounded, color: p.textMuted, size: 18),
                          onPressed: () {
                            _controller.clear();
                            _onChanged('');
                          },
                        ),
                  filled: true,
                  fillColor: p.surface,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                    borderSide: BorderSide(color: p.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                    borderSide: BorderSide(color: p.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
                    borderSide: BorderSide(color: p.primary, width: 1.4),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: LCConstrainedBody(
          maxWidth: 760,
          child: _buildBody(context, p, state),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, GlobalMeowPalette p, AppState state) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_hasSearched) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
        children: [
          Text(
            '试试搜索',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: p.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _suggestions
                .map(
                  (term) => LCChip(
                    label: term,
                    icon: Icons.search_rounded,
                    onTap: () => _applySuggestion(term),
                  ),
                )
                .toList(),
          ),
        ],
      );
    }

    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded, size: 48, color: p.textMuted),
              const SizedBox(height: 12),
              Text(
                '未找到相关词条',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
              ),
              const SizedBox(height: 4),
              Text(
                '试试缩短英文关键词或换个中文释义搜索',
                style: TextStyle(fontSize: 13, color: p.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final w = _results[i];
        final phonetic = state.accentId == 'en-US'
            ? (w.phoneticUs.isNotEmpty ? w.phoneticUs : w.phoneticUk)
            : (w.phoneticUk.isNotEmpty ? w.phoneticUk : w.phoneticUs);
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
                        Flexible(
                          child: Text(
                            w.headword,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: p.text,
                            ),
                          ),
                        ),
                        if (phonetic.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              phonetic,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: p.textMuted),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      w.partOfSpeech.isNotEmpty ? '${w.partOfSpeech} ${w.meaningZh}' : w.meaningZh,
                      maxLines: 2,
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
    );
  }
}
