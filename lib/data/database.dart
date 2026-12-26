import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../domain/fsrs.dart';
import '../domain/models.dart';

class GlobalMeowDatabase {
  static const String _userDbName = 'globalmeow.db';
  static const String _dictDbName = 'dict_en.db';
  static const int _userDbVersion = 1;
  static const int _dictBundleVersion = 6; // Bump whenever assets/data/dict_en.db.gz updates
  static const String allMixBookId = 'allmix';
  static const String phraseMixBookId = 'phrase_allmix';

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final userPath = p.join(dbDir, _userDbName);
    final dictPath = p.join(dbDir, _dictDbName);

    // 1. Extract pre-built 100k-word SQLite dictionary DB if missing or outdated.
    final prefs = await SharedPreferences.getInstance();
    final installedDictVer = prefs.getInt('dict_bundle_version') ?? 0;
    final dictFile = File(dictPath);
    if (!dictFile.existsSync() || installedDictVer < _dictBundleVersion) {
      await Directory(dbDir).create(recursive: true);
      final gzData = await rootBundle.load('assets/data/dict_en.db.gz');
      final rawBytes = gzip.decode(gzData.buffer.asUint8List());
      final tmpFile = File('$dictPath.tmp');
      await tmpFile.writeAsBytes(rawBytes, flush: true);
      if (dictFile.existsSync()) {
        await dictFile.delete();
      }
      await tmpFile.rename(dictPath);
      await prefs.setInt('dict_bundle_version', _dictBundleVersion);
    }

    // 2. Open user progress DB (never wiped during dictionary upgrades!) and attach dict.
    _db = await openDatabase(
      userPath,
      version: _userDbVersion,
      onCreate: _onCreateUserDb,
    );
    await _ensureUserTables(_db!);
    final escapedDictPath = dictPath.replaceAll("'", "''");
    await _db!.execute("ATTACH DATABASE '$escapedDictPath' AS dict");
    return _db!;
  }

  Future<void> _onCreateUserDb(Database database, int version) async {
    await _ensureUserTables(database);
  }

  Future<void> _ensureUserTables(Database database) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS fsrs_cards (
        word_id TEXT PRIMARY KEY,
        stability REAL NOT NULL DEFAULT 0,
        difficulty REAL NOT NULL DEFAULT 0,
        elapsed_days INTEGER NOT NULL DEFAULT 0,
        scheduled_days INTEGER NOT NULL DEFAULT 0,
        reps INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        state TEXT NOT NULL DEFAULT 'new',
        due_at INTEGER NOT NULL,
        last_reviewed_at INTEGER
      )
    ''');

    await database.execute('''
      CREATE TABLE IF NOT EXISTS review_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word_id TEXT NOT NULL,
        rating INTEGER NOT NULL,
        state_before TEXT NOT NULL,
        scheduled_days INTEGER NOT NULL,
        reviewed_at INTEGER NOT NULL
      )
    ''');

    await database.execute('''
      CREATE TABLE IF NOT EXISTS daily_stats (
        date TEXT PRIMARY KEY,
        new_count INTEGER NOT NULL DEFAULT 0,
        review_count INTEGER NOT NULL DEFAULT 0,
        correct_count INTEGER NOT NULL DEFAULT 0,
        study_seconds INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await database.execute('CREATE INDEX IF NOT EXISTS idx_cards_due ON fsrs_cards(due_at)');
    await database.execute('''
      DELETE FROM review_logs
      WHERE id NOT IN (
        SELECT MIN(id) FROM review_logs GROUP BY word_id, reviewed_at
      )
    ''');
    await database.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_review_logs_unique ON review_logs(word_id, reviewed_at)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_review_logs_reviewed_at ON review_logs(reviewed_at)',
    );
    await database.execute('''
      CREATE TABLE IF NOT EXISTS phrase_progress (
        phrase_id TEXT PRIMARY KEY,
        status TEXT NOT NULL DEFAULT 'learning',
        attempts INTEGER NOT NULL DEFAULT 0,
        correct_count INTEGER NOT NULL DEFAULT 0,
        last_mode TEXT NOT NULL DEFAULT '',
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  static String todayKey([DateTime? dt]) {
    final d = dt ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<List<Wordbook>> getWordbooks({List<String> mixBookIds = const []}) async {
    final database = await db;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final rows = await database.rawQuery('''
      SELECT wb.*,
        wb.word_count AS total_cnt,
        (SELECT COUNT(*) FROM dict.wordbook_words ww
          INNER JOIN main.fsrs_cards c ON c.word_id = ww.word_id
          WHERE ww.wordbook_id = wb.id AND c.state = 'review' AND c.scheduled_days >= 7) AS mastered_cnt,
        (SELECT COUNT(*) FROM dict.wordbook_words ww
          INNER JOIN main.fsrs_cards c ON c.word_id = ww.word_id
          WHERE ww.wordbook_id = wb.id AND c.due_at <= ?) AS due_cnt
      FROM dict.wordbooks wb
      WHERE wb.category != 'phrase'
      ORDER BY wb.sort_order ASC
    ''', [nowMs]);

    final hasCustomMix = mixBookIds.isNotEmpty;
    final mixPlaceholders = List.filled(mixBookIds.length, '?').join(',');

    final totalMix = hasCustomMix
        ? (Sqflite.firstIntValue(
              await database.rawQuery(
                'SELECT COUNT(DISTINCT word_id) FROM dict.wordbook_words WHERE wordbook_id IN ($mixPlaceholders)',
                mixBookIds,
              ),
            ) ??
            0)
        : (Sqflite.firstIntValue(
              await database.rawQuery('SELECT COUNT(*) FROM dict.words'),
            ) ??
            0);

    final masteredMix = hasCustomMix
        ? (Sqflite.firstIntValue(
              await database.rawQuery(
                "SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww "
                "INNER JOIN main.fsrs_cards c ON c.word_id = ww.word_id "
                "WHERE ww.wordbook_id IN ($mixPlaceholders) AND c.state = 'review' AND c.scheduled_days >= 7",
                mixBookIds,
              ),
            ) ??
            0)
        : (Sqflite.firstIntValue(
              await database.rawQuery(
                "SELECT COUNT(*) FROM main.fsrs_cards WHERE state = 'review' AND scheduled_days >= 7",
              ),
            ) ??
            0);

    final dueMix = hasCustomMix
        ? (Sqflite.firstIntValue(
              await database.rawQuery(
                'SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww '
                'INNER JOIN main.fsrs_cards c ON c.word_id = ww.word_id '
                'WHERE ww.wordbook_id IN ($mixPlaceholders) AND c.due_at <= ?',
                [...mixBookIds, nowMs],
              ),
            ) ??
            0)
        : (Sqflite.firstIntValue(
              await database.rawQuery(
                'SELECT COUNT(*) FROM main.fsrs_cards WHERE due_at <= ?',
                [nowMs],
              ),
            ) ??
            0);

    final list = <Wordbook>[
      Wordbook(
        id: allMixBookId,
        langCode: 'en',
        category: 'mix',
        title: hasCustomMix ? '个人词书' : '全部随机混合',
        subtitle: hasCustomMix
            ? '已选 ${mixBookIds.length} 本词书 · 去重盲抽'
            : '全部 ${rows.length} 本 · 跨分类盲抽',
        description: hasCustomMix
            ? '已融合你选中的 ${mixBookIds.length} 本词书并自动去重，点击「配置融合」可随时增减或全选。'
            : '从全部垂直领域、口语、俚语及考纲词库中去重随机抽取，点击「配置融合」可自由选择要融合的词书。',
        coverAsset: 'assets/covers/allmix.jpg',
        accentHex: '#5B6AF0',
        levelTag: hasCustomMix ? '${mixBookIds.length}本' : 'All',
        wordCount: totalMix,
        masteredCount: masteredMix,
        dueCount: dueMix,
        sortOrder: 0,
        isVirtual: true,
      ),
    ];

    for (final r in rows) {
      list.add(
        Wordbook(
          id: r['id'] as String,
          langCode: r['lang_code'] as String,
          category: r['category'] as String,
          title: r['title'] as String,
          subtitle: r['subtitle'] as String,
          description: r['description'] as String,
          coverAsset: r['cover_asset'] as String,
          accentHex: r['accent_hex'] as String,
          levelTag: r['level_tag'] as String,
          wordCount: (r['total_cnt'] as int?) ?? 0,
          masteredCount: (r['mastered_cnt'] as int?) ?? 0,
          dueCount: (r['due_cnt'] as int?) ?? 0,
          sortOrder: (r['sort_order'] as int?) ?? 0,
        ),
      );
    }
    return list;
  }

  Future<List<WordEntry>> _hydrateWords(
    Database database,
    List<Map<String, Object?>> wordRows,
  ) async {
    if (wordRows.isEmpty) return const [];
    final ids = wordRows.map((e) => e['id'] as String).toList();
    final placeholders = List.filled(ids.length, '?').join(',');

    final exRows = await database.rawQuery(
      'SELECT * FROM dict.examples WHERE word_id IN ($placeholders)',
      ids,
    );
    final relRows = await database.rawQuery(
      'SELECT * FROM dict.related_words WHERE word_id IN ($placeholders)',
      ids,
    );
    final cardRows = await database.query(
      'fsrs_cards',
      where: 'word_id IN ($placeholders)',
      whereArgs: ids,
    );

    final exMap = <String, List<ExampleSentence>>{};
    for (final r in exRows) {
      final wid = r['word_id'] as String;
      exMap.putIfAbsent(wid, () => []).add(
            ExampleSentence(
              sentence: r['sentence'] as String,
              translationZh: r['translation_zh'] as String,
              sourceTag: (r['source_tag'] as String?) ?? '',
            ),
          );
    }

    final relTerms = <String>{};
    for (final r in relRows) {
      final term = (r['term'] as String?)?.trim().toLowerCase() ?? '';
      if (term.isNotEmpty) relTerms.add(term);
    }
    final termMeaningMap = <String, String>{};
    if (relTerms.isNotEmpty) {
      final termList = relTerms.toList();
      const chunkSize = 400;
      for (var i = 0; i < termList.length; i += chunkSize) {
        final chunk = termList.sublist(
          i,
          i + chunkSize > termList.length ? termList.length : i + chunkSize,
        );
        final termPlaceholders = List.filled(chunk.length, '?').join(',');
        final meaningRows = await database.rawQuery(
          'SELECT headword, meaning_zh FROM dict.words WHERE LOWER(headword) IN ($termPlaceholders)',
          chunk,
        );
        for (final mr in meaningRows) {
          final hw = (mr['headword'] as String?)?.trim().toLowerCase() ?? '';
          final mz = (mr['meaning_zh'] as String?)?.trim() ?? '';
          if (hw.isNotEmpty && mz.isNotEmpty) {
            termMeaningMap.putIfAbsent(hw, () => mz);
          }
        }
      }
    }

    final relMap = <String, List<RelatedWord>>{};
    for (final r in relRows) {
      final wid = r['word_id'] as String;
      final term = r['term'] as String;
      final fallbackNote = r['note_zh'] as String;
      final realMeaning = termMeaningMap[term.trim().toLowerCase()];
      relMap.putIfAbsent(wid, () => []).add(
            RelatedWord(
              term: term,
              relationType: r['relation_type'] as String,
              noteZh: (realMeaning != null && realMeaning.isNotEmpty)
                  ? realMeaning
                  : fallbackNote,
            ),
          );
    }

    final cardMap = <String, FsrsCard>{};
    for (final r in cardRows) {
      final wid = r['word_id'] as String;
      cardMap[wid] = FsrsCard(
        wordId: wid,
        stability: (r['stability'] as num).toDouble(),
        difficulty: (r['difficulty'] as num).toDouble(),
        elapsedDays: r['elapsed_days'] as int,
        scheduledDays: r['scheduled_days'] as int,
        reps: r['reps'] as int,
        lapses: r['lapses'] as int,
        state: FsrsCard.stateFromKey(r['state'] as String),
        dueAt: DateTime.fromMillisecondsSinceEpoch(r['due_at'] as int, isUtc: true),
        lastReviewedAt: r['last_reviewed_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                r['last_reviewed_at'] as int,
                isUtc: true,
              ),
      );
    }

    return wordRows.map((r) {
      final wid = r['id'] as String;
      return WordEntry(
        id: wid,
        langCode: (r['lang_code'] as String?) ?? 'en',
        contentType: (r['content_type'] as String?) ?? 'word',
        headword: r['headword'] as String,
        phoneticUk: r['phonetic_uk'] as String,
        phoneticUs: r['phonetic_us'] as String,
        partOfSpeech: r['part_of_speech'] as String,
        meaningZh: r['meaning_zh'] as String,
        definitionEn: r['definition_en'] as String,
        frequencyRank: (r['frequency_rank'] as int?) ?? 0,
        examples: exMap[wid] ?? const [],
        relatedWords: relMap[wid] ?? const [],
        card: cardMap[wid],
      );
    }).toList();
  }

  int _endOfTodayMs() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, 23, 59, 59, 999)
        .toUtc()
        .millisecondsSinceEpoch;
  }

  Future<List<WordEntry>> buildStudyQueue({
    required String wordbookId,
    required int dailyNewLimit,
    required int dailyReviewLimit,
    bool shuffle = false,
    List<String> mixBookIds = const [],
    bool ignoreDailyLimit = false,
    int extraBatchSize = 10,
  }) async {
    final database = await db;
    final nowMs = _endOfTodayMs();
    final today = await getTodayStats();
    final remainingNew = ignoreDailyLimit
        ? extraBatchSize
        : (dailyNewLimit - today.newCount).clamp(0, dailyNewLimit);
    final remainingReview = ignoreDailyLimit
        ? extraBatchSize
        : (dailyReviewLimit - today.reviewCount).clamp(0, dailyReviewLimit);

    final isAll = wordbookId == allMixBookId;
    final hasCustomMix = isAll && mixBookIds.isNotEmpty;
    final mixPlaceholders = List.filled(mixBookIds.length, '?').join(',');
    final orderDue = shuffle || isAll ? 'RANDOM()' : 'c.due_at ASC';

    final dueRows = remainingReview <= 0
        ? <Map<String, Object?>>[]
        : hasCustomMix
            ? await database.rawQuery('''
                SELECT DISTINCT w.* FROM dict.words w
                INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                INNER JOIN main.fsrs_cards c ON c.word_id = w.id
                WHERE ww.wordbook_id IN ($mixPlaceholders) AND c.due_at <= ?
                ORDER BY $orderDue
                LIMIT ?
              ''', [...mixBookIds, nowMs, remainingReview])
            : isAll
                ? await database.rawQuery('''
                    SELECT w.* FROM dict.words w
                    INNER JOIN main.fsrs_cards c ON c.word_id = w.id
                    WHERE c.due_at <= ?
                    ORDER BY $orderDue
                    LIMIT ?
                  ''', [nowMs, remainingReview])
                : await database.rawQuery('''
                    SELECT w.* FROM dict.words w
                    INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                    INNER JOIN main.fsrs_cards c ON c.word_id = w.id
                    WHERE ww.wordbook_id = ? AND c.due_at <= ?
                    ORDER BY $orderDue
                    LIMIT ?
                  ''', [wordbookId, nowMs, remainingReview]);

    const richnessScore = '''
      (
        CASE WHEN EXISTS (SELECT 1 FROM dict.examples e WHERE e.word_id = w.id) THEN 4 ELSE 0 END +
        CASE WHEN w.definition_en IS NOT NULL AND TRIM(w.definition_en) != '' THEN 2 ELSE 0 END +
        CASE WHEN w.part_of_speech IS NOT NULL AND TRIM(w.part_of_speech) != '' THEN 1 ELSE 0 END +
        CASE WHEN EXISTS (SELECT 1 FROM dict.related_words r WHERE r.word_id = w.id) THEN 1 ELSE 0 END
      )
    ''';
    const freqBucket = '''
      CASE
        WHEN w.frequency_rank > 0 AND w.frequency_rank <= 5000 THEN 0
        WHEN w.frequency_rank > 0 AND w.frequency_rank <= 15000 THEN 1
        WHEN w.frequency_rank > 0 THEN 2
        ELSE 3
      END
    ''';
    const orderNewRandom = '$richnessScore DESC, $freqBucket ASC, RANDOM()';
    final orderNew = shuffle || isAll
        ? orderNewRandom
        : '$richnessScore DESC, $freqBucket ASC, CASE WHEN w.frequency_rank > 0 THEN w.frequency_rank ELSE 999999 END ASC, ww.sort_order ASC';

    final newRows = remainingNew <= 0
        ? <Map<String, Object?>>[]
        : hasCustomMix
            ? await database.rawQuery('''
                SELECT DISTINCT w.* FROM dict.words w
                INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                LEFT JOIN main.fsrs_cards c ON c.word_id = w.id
                WHERE ww.wordbook_id IN ($mixPlaceholders) AND c.word_id IS NULL
                ORDER BY $orderNewRandom
                LIMIT ?
              ''', [...mixBookIds, remainingNew])
            : isAll
                ? await database.rawQuery('''
                    SELECT w.* FROM dict.words w
                    LEFT JOIN main.fsrs_cards c ON c.word_id = w.id
                    WHERE c.word_id IS NULL
                    ORDER BY $orderNewRandom
                    LIMIT ?
                  ''', [remainingNew])
                : await database.rawQuery('''
                    SELECT w.* FROM dict.words w
                    INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                    LEFT JOIN main.fsrs_cards c ON c.word_id = w.id
                    WHERE ww.wordbook_id = ? AND c.word_id IS NULL
                    ORDER BY $orderNew
                    LIMIT ?
                  ''', [wordbookId, remainingNew]);

    // 轻度打乱新词与待复习词，并按比例穿插混合（Interleaving），
    // 避免死板按固定顺序连续背一排生词，同时制造天然记忆干扰提升抗遗忘效果。
    final rng = Random();
    final shuffledDue = List<Map<String, Object?>>.from(dueRows)..shuffle(rng);
    final shuffledNew = List<Map<String, Object?>>.from(newRows)..shuffle(rng);
    final interleaved = <Map<String, Object?>>[];
    if (shuffledDue.isEmpty) {
      interleaved.addAll(shuffledNew);
    } else if (shuffledNew.isEmpty) {
      interleaved.addAll(shuffledDue);
    } else {
      final total = shuffledDue.length + shuffledNew.length;
      int di = 0;
      int ni = 0;
      for (int i = 0; i < total; i++) {
        if (di >= shuffledDue.length) {
          interleaved.add(shuffledNew[ni++]);
        } else if (ni >= shuffledNew.length) {
          interleaved.add(shuffledDue[di++]);
        } else {
          // Proportionally distribute due reviews and new words across the session
          final dueProgress = di / shuffledDue.length;
          final newProgress = ni / shuffledNew.length;
          if (dueProgress <= newProgress) {
            interleaved.add(shuffledDue[di++]);
          } else {
            interleaved.add(shuffledNew[ni++]);
          }
        }
      }
    }

    return _hydrateWords(database, interleaved);
  }

  /// Hydrates the given word IDs while preserving their exact order (used to resume a daily session).
  Future<List<WordEntry>> getWordsByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final database = await db;
    final uniqueIds = ids.toSet().toList();
    final placeholders = List.filled(uniqueIds.length, '?').join(',');
    final rows = await database.rawQuery(
      'SELECT * FROM dict.words WHERE id IN ($placeholders)',
      uniqueIds,
    );
    final hydrated = await _hydrateWords(database, rows);
    final byId = {for (final w in hydrated) w.id: w};
    return [for (final id in ids) if (byId.containsKey(id)) byId[id]!];
  }

  /// Looks up a single word by exact headword (case-insensitive) for related-word preview navigation.
  Future<WordEntry?> getWordByHeadword(String headword) async {
    final clean = headword.trim();
    if (clean.isEmpty) return null;
    final database = await db;
    final rows = await database.rawQuery(
      'SELECT * FROM dict.words WHERE LOWER(headword) = LOWER(?) LIMIT 1',
      [clean],
    );
    if (rows.isEmpty) return null;
    final hydrated = await _hydrateWords(database, rows);
    return hydrated.isEmpty ? null : hydrated.first;
  }

  Future<List<WordEntry>> getWordsByBook(
    String wordbookId, {
    String query = '',
    int limit = 120,
    List<String> mixBookIds = const [],
  }) async {
    final database = await db;
    final q = '%${query.trim()}%';
    final isAll = wordbookId == allMixBookId;
    final hasCustomMix = isAll && mixBookIds.isNotEmpty;
    final mixPlaceholders = List.filled(mixBookIds.length, '?').join(',');

    final rows = hasCustomMix
        ? await database.rawQuery(
            query.trim().isEmpty
                ? '''
                  SELECT DISTINCT w.* FROM dict.words w
                  INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                  WHERE ww.wordbook_id IN ($mixPlaceholders)
                  ORDER BY w.headword ASC
                  LIMIT ?
                '''
                : '''
                  SELECT DISTINCT w.* FROM dict.words w
                  INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                  WHERE ww.wordbook_id IN ($mixPlaceholders) AND (w.headword LIKE ? OR w.meaning_zh LIKE ?)
                  ORDER BY w.headword ASC
                  LIMIT ?
                ''',
            query.trim().isEmpty ? [...mixBookIds, limit] : [...mixBookIds, q, q, limit],
          )
        : isAll
            ? await database.rawQuery(
                query.trim().isEmpty
                    ? 'SELECT * FROM dict.words ORDER BY headword ASC LIMIT ?'
                    : 'SELECT * FROM dict.words WHERE headword LIKE ? OR meaning_zh LIKE ? ORDER BY headword ASC LIMIT ?',
                query.trim().isEmpty ? [limit] : [q, q, limit],
              )
            : await database.rawQuery(
                query.trim().isEmpty
                    ? '''
                      SELECT w.* FROM dict.words w
                      INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                      WHERE ww.wordbook_id = ?
                      ORDER BY w.headword ASC
                      LIMIT ?
                    '''
                    : '''
                      SELECT w.* FROM dict.words w
                      INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                      WHERE ww.wordbook_id = ? AND (w.headword LIKE ? OR w.meaning_zh LIKE ?)
                      ORDER BY w.headword ASC
                      LIMIT ?
                    ''',
                query.trim().isEmpty ? [wordbookId, limit] : [wordbookId, q, q, limit],
              );

    return _hydrateWords(database, rows);
  }

  /// Searches the entire 100k-word dictionary by English headword or Chinese meaning.
  /// Ranks exact matches first, then prefix matches, then substring matches by frequency.
  Future<List<WordEntry>> searchDictionary(String query, {int limit = 60}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final database = await db;
    final lower = trimmed.toLowerCase();
    final prefix = '$trimmed%';
    final contains = '%$trimmed%';

    final rows = await database.rawQuery('''
      SELECT * FROM dict.words
      WHERE headword LIKE ? OR meaning_zh LIKE ?
      ORDER BY
        CASE
          WHEN LOWER(headword) = ? THEN 0
          WHEN headword LIKE ? THEN 1
          WHEN meaning_zh LIKE ? THEN 2
          ELSE 3
        END,
        CASE WHEN frequency_rank > 0 THEN frequency_rank ELSE 999999 END ASC,
        LENGTH(headword) ASC
      LIMIT ?
    ''', [contains, contains, lower, prefix, contains, limit]);

    return _hydrateWords(database, rows);
  }

  /// Resolves the likely base/root word (e.g. "flavoring" -> "flavor",
  /// "happiness" -> "happy", "running" -> "run") from the local dictionary.
  Future<WordEntry?> findBaseWord(WordEntry word) async {
    final lower = word.headword.trim().toLowerCase();
    if (lower.length < 4 || lower.contains(' ') || lower.contains('-')) {
      return null;
    }

    final candidates = <String>[];
    void addCand(String c) {
      if (c.length >= 3 && c != lower && !candidates.contains(c)) {
        candidates.add(c);
      }
    }

    String undouble(String s) {
      if (s.length >= 3 && s[s.length - 1] == s[s.length - 2]) {
        return s.substring(0, s.length - 1);
      }
      return s;
    }

    // Inflectional suffixes (-ing, -ed, -ies, -es, -s, -er, -est)
    if (lower.endsWith('ing') && lower.length > 5) {
      final stem = lower.substring(0, lower.length - 3);
      addCand(stem);
      addCand('${stem}e');
      addCand(undouble(stem));
      if (stem.endsWith('y')) addCand('${stem.substring(0, stem.length - 1)}ie');
    }
    if (lower.endsWith('ied') && lower.length > 4) {
      addCand('${lower.substring(0, lower.length - 3)}y');
    }
    if (lower.endsWith('ed') && lower.length > 4) {
      final stem = lower.substring(0, lower.length - 2);
      addCand(stem);
      addCand('${stem}e');
      addCand(undouble(stem));
    }
    if (lower.endsWith('ies') && lower.length > 4) {
      addCand('${lower.substring(0, lower.length - 3)}y');
    }
    if (lower.endsWith('es') && lower.length > 4) {
      addCand(lower.substring(0, lower.length - 2));
      addCand(lower.substring(0, lower.length - 1));
    } else if (lower.endsWith('s') && !lower.endsWith('ss') && lower.length > 4) {
      addCand(lower.substring(0, lower.length - 1));
    }
    if (lower.endsWith('ier') && lower.length > 4) {
      addCand('${lower.substring(0, lower.length - 3)}y');
    }
    if (lower.endsWith('er') && lower.length > 4) {
      final stem = lower.substring(0, lower.length - 2);
      addCand(stem);
      addCand('${stem}e');
      addCand(undouble(stem));
    }
    if (lower.endsWith('iest') && lower.length > 5) {
      addCand('${lower.substring(0, lower.length - 4)}y');
    }
    if (lower.endsWith('est') && lower.length > 5) {
      final stem = lower.substring(0, lower.length - 3);
      addCand(stem);
      addCand('${stem}e');
      addCand(undouble(stem));
    }

    // Derivational suffixes (-ily, -ly, -iness, -ness, -ment, -ation, -tion, -sion, -ity, -ful, -less, -able, -ible, -ous, -ive, -al)
    if (lower.endsWith('ily') && lower.length > 5) {
      addCand('${lower.substring(0, lower.length - 3)}y');
    } else if (lower.endsWith('ly') && lower.length > 4) {
      final stem = lower.substring(0, lower.length - 2);
      addCand(stem);
      addCand('${stem}e');
      if (stem.endsWith('l')) addCand('${stem}e');
    }
    if (lower.endsWith('iness') && lower.length > 6) {
      addCand('${lower.substring(0, lower.length - 5)}y');
    } else if (lower.endsWith('ness') && lower.length > 6) {
      addCand(lower.substring(0, lower.length - 4));
    }
    if (lower.endsWith('ment') && lower.length > 6) {
      final stem = lower.substring(0, lower.length - 4);
      addCand(stem);
      addCand('${stem}e');
    }
    if (lower.endsWith('ation') && lower.length > 7) {
      final stem = lower.substring(0, lower.length - 5);
      addCand('${stem}ate');
      addCand('${stem}e');
      addCand(stem);
    } else if (lower.endsWith('tion') && lower.length > 6) {
      final stem = lower.substring(0, lower.length - 4);
      addCand('${stem}te');
      addCand('${stem}t');
      addCand(stem);
    }
    if (lower.endsWith('ity') && lower.length > 5) {
      final stem = lower.substring(0, lower.length - 3);
      addCand(stem);
      addCand('${stem}e');
      if (stem.endsWith('abil')) {
        addCand('${stem.substring(0, stem.length - 4)}able');
      }
    }
    for (final suf in const ['ful', 'less', 'able', 'ible', 'ous', 'ive', 'al']) {
      if (lower.endsWith(suf) && lower.length > suf.length + 3) {
        final stem = lower.substring(0, lower.length - suf.length);
        addCand(stem);
        addCand('${stem}e');
        if (stem.endsWith('i')) {
          addCand('${stem.substring(0, stem.length - 1)}y');
        }
      }
    }

    if (candidates.isEmpty) return null;

    final database = await db;
    final placeholders = List.filled(candidates.length, '?').join(',');
    final rows = await database.rawQuery(
      '''
      SELECT * FROM dict.words
      WHERE LOWER(headword) IN ($placeholders)
      ORDER BY
        CASE WHEN frequency_rank > 0 THEN frequency_rank ELSE 999999 END ASC,
        LENGTH(headword) ASC
      LIMIT 1
      ''',
      candidates,
    );
    if (rows.isEmpty) return null;
    final hydrated = await _hydrateWords(database, rows);
    if (hydrated.isEmpty) return null;
    final found = hydrated.first;
    if (found.id == word.id) return null;
    return found;
  }

  Future<({
    FsrsCard card,
    bool graduatedToday,
    bool countedAsNew,
    bool countedAsReview,
  })> recordReview({
    required WordEntry word,
    required FsrsRating rating,
    required FsrsEngine engine,
  }) async {
    final database = await db;
    final nowLocal = DateTime.now();
    final now = nowLocal.toUtc();
    final todayStartMs =
        DateTime(nowLocal.year, nowLocal.month, nowLocal.day).millisecondsSinceEpoch;
    final endOfTodayMs = _endOfTodayMs();
    final prev = word.card ?? FsrsCard.initial(word.id);
    final res = engine.review(prev, rating, now: now);
    final next = res.card;
    final key = todayKey(nowLocal);
    final graduatedToday = next.dueAt.millisecondsSinceEpoch > endOfTodayMs;

    bool countedAsNew = false;
    bool countedAsReview = false;

    await database.transaction((txn) async {
      // Check today's prior review logs for this word BEFORE inserting the new log
      // so each word is counted at most once per day (only when it passes today's queue).
      final priorTodayLogs = await txn.query(
        'review_logs',
        columns: ['state_before', 'scheduled_days'],
        where: 'word_id = ? AND reviewed_at >= ?',
        whereArgs: [word.id, todayStartMs],
        orderBy: 'reviewed_at ASC',
      );
      final alreadyGraduatedToday = priorTodayLogs.any(
        (r) => ((r['scheduled_days'] as int?) ?? 0) >= 1,
      );
      final startedAsNewToday = priorTodayLogs.isEmpty
          ? (prev.state == FsrsState.newCard || prev.reps == 0)
          : (priorTodayLogs.first['state_before'] == 'new');

      await txn.insert(
        'fsrs_cards',
        {
          'word_id': next.wordId,
          'stability': next.stability,
          'difficulty': next.difficulty,
          'elapsed_days': next.elapsedDays,
          'scheduled_days': next.scheduledDays,
          'reps': next.reps,
          'lapses': next.lapses,
          'state': next.stateKey,
          'due_at': next.dueAt.millisecondsSinceEpoch,
          'last_reviewed_at': next.lastReviewedAt?.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await txn.insert('review_logs', {
        'word_id': word.id,
        'rating': rating.value,
        'state_before': prev.stateKey,
        'scheduled_days': next.scheduledDays,
        'reviewed_at': now.millisecondsSinceEpoch,
      });

      final shouldCountWord = graduatedToday && !alreadyGraduatedToday;
      final newInc = (shouldCountWord && startedAsNewToday) ? 1 : 0;
      final reviewInc = (shouldCountWord && !startedAsNewToday) ? 1 : 0;
      final correctInc =
          (shouldCountWord && rating.value >= FsrsRating.good.value) ? 1 : 0;

      countedAsNew = newInc == 1;
      countedAsReview = reviewInc == 1;

      final existing = await txn.query(
        'daily_stats',
        where: 'date = ?',
        whereArgs: [key],
      );
      if (existing.isEmpty) {
        if (shouldCountWord) {
          await txn.insert('daily_stats', {
            'date': key,
            'new_count': newInc,
            'review_count': reviewInc,
            'correct_count': correctInc,
            'study_seconds': 8,
          });
        }
      } else {
        final row = existing.first;
        await txn.update(
          'daily_stats',
          {
            'new_count': (row['new_count'] as int) + newInc,
            'review_count': (row['review_count'] as int) + reviewInc,
            'correct_count': (row['correct_count'] as int) + correctInc,
            'study_seconds': (row['study_seconds'] as int) + 8,
          },
          where: 'date = ?',
          whereArgs: [key],
        );
      }
    });

    return (
      card: next,
      graduatedToday: graduatedToday,
      countedAsNew: countedAsNew,
      countedAsReview: countedAsReview,
    );
  }

  Future<Set<String>> getWordIdsStartedAsNewToday() async {
    final database = await db;
    final nowLocal = DateTime.now();
    final todayStartMs =
        DateTime(nowLocal.year, nowLocal.month, nowLocal.day).millisecondsSinceEpoch;
    final rows = await database.rawQuery(
      '''
      SELECT r.word_id
      FROM review_logs r
      INNER JOIN (
        SELECT word_id, MIN(reviewed_at) AS first_at
        FROM review_logs
        WHERE reviewed_at >= ?
        GROUP BY word_id
      ) f ON f.word_id = r.word_id AND f.first_at = r.reviewed_at
      WHERE r.state_before = 'new'
      ''',
      [todayStartMs],
    );
    return {for (final r in rows) r['word_id'] as String};
  }

  Future<DailyStats> getTodayStats() async {
    final database = await db;
    final key = todayKey();
    final rows = await database.query('daily_stats', where: 'date = ?', whereArgs: [key]);
    if (rows.isEmpty) return DailyStats(date: key);
    final r = rows.first;
    return DailyStats(
      date: key,
      newCount: r['new_count'] as int,
      reviewCount: r['review_count'] as int,
      correctCount: r['correct_count'] as int,
      studySeconds: r['study_seconds'] as int,
    );
  }

  Future<Map<String, DailyStats>> getMonthStats(int year, int month) async {
    final database = await db;
    final prefix = '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-%';
    final rows = await database.query(
      'daily_stats',
      where: 'date LIKE ?',
      whereArgs: [prefix],
    );
    final map = <String, DailyStats>{};
    for (final r in rows) {
      final date = r['date'] as String;
      map[date] = DailyStats(
        date: date,
        newCount: r['new_count'] as int,
        reviewCount: r['review_count'] as int,
        correctCount: r['correct_count'] as int,
        studySeconds: r['study_seconds'] as int,
      );
    }
    return map;
  }

  Future<StudySummary> getSummary({
    int dailyGoal = 1,
    String? wordbookId,
    List<String> mixBookIds = const [],
  }) async {
    final database = await db;
    final nowMs = _endOfTodayMs();
    final total = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM dict.words'),
        ) ??
        0;
    final learned = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM main.fsrs_cards'),
        ) ??
        0;
    final mastered = Sqflite.firstIntValue(
          await database.rawQuery(
            "SELECT COUNT(*) FROM main.fsrs_cards WHERE state = 'review' AND scheduled_days >= 7",
          ),
        ) ??
        0;
    final isAll = wordbookId == null || wordbookId == allMixBookId;
    final hasCustomMix = isAll && mixBookIds.isNotEmpty;
    final int due;
    if (hasCustomMix) {
      final mixPlaceholders = List.filled(mixBookIds.length, '?').join(',');
      due = Sqflite.firstIntValue(
            await database.rawQuery(
              '''
              SELECT COUNT(DISTINCT c.word_id) FROM main.fsrs_cards c
              INNER JOIN dict.wordbook_words ww ON ww.word_id = c.word_id
              WHERE ww.wordbook_id IN ($mixPlaceholders) AND c.due_at <= ?
              ''',
              [...mixBookIds, nowMs],
            ),
          ) ??
          0;
    } else if (isAll) {
      due = Sqflite.firstIntValue(
            await database.rawQuery(
              'SELECT COUNT(*) FROM main.fsrs_cards WHERE due_at <= ?',
              [nowMs],
            ),
          ) ??
          0;
    } else {
      due = Sqflite.firstIntValue(
            await database.rawQuery(
              '''
              SELECT COUNT(*) FROM main.fsrs_cards c
              INNER JOIN dict.wordbook_words ww ON ww.word_id = c.word_id
              WHERE ww.wordbook_id = ? AND c.due_at <= ?
              ''',
              [wordbookId, nowMs],
            ),
          ) ??
          0;
    }

    final recent = <DailyStats>[];
    final now = DateTime.now();
    for (var i = 6; i >= 0; i--) {
      final key = todayKey(now.subtract(Duration(days: i)));
      final rows = await database.query('daily_stats', where: 'date = ?', whereArgs: [key]);
      if (rows.isEmpty) {
        recent.add(DailyStats(date: key));
      } else {
        final r = rows.first;
        recent.add(
          DailyStats(
            date: key,
            newCount: r['new_count'] as int,
            reviewCount: r['review_count'] as int,
            correctCount: r['correct_count'] as int,
            studySeconds: r['study_seconds'] as int,
          ),
        );
      }
    }

    // Strict consecutive goal streak: day counts only when total >= dailyGoal.
    // Today can still be in progress; missing yesterday immediately breaks the streak (and medal).
    final threshold = dailyGoal < 1 ? 1 : dailyGoal;
    int streak = 0;
    for (var i = 0; i < 365; i++) {
      final key = todayKey(now.subtract(Duration(days: i)));
      final rows = await database.query('daily_stats', where: 'date = ?', whereArgs: [key]);
      if (rows.isNotEmpty) {
        final totalDay = (rows.first['new_count'] as int) + (rows.first['review_count'] as int);
        if (totalDay >= threshold) {
          streak += 1;
          continue;
        }
      }
      if (i == 0) continue;
      break;
    }

    return StudySummary(
      totalWords: total,
      learnedWords: learned,
      masteredWords: mastered,
      dueWords: due,
      streakDays: streak,
      today: recent.last,
      recent7Days: recent,
    );
  }

  Future<String> exportProgressJson() async {
    final database = await db;
    final cards = await database.query('fsrs_cards');
    final stats = await database.query('daily_stats');
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'GlobalMeow',
      'exported_at': DateTime.now().toIso8601String(),
      'fsrs_cards': cards,
      'daily_stats': stats,
    });
  }

  Future<void> resetProgress() async {
    final database = await db;
    await database.transaction((txn) async {
      await txn.delete('fsrs_cards');
      await txn.delete('review_logs');
      await txn.delete('daily_stats');
    });
  }

  Future<List<Map<String, Object?>>> getAllCardsForSync() async {
    final database = await db;
    return database.query('fsrs_cards');
  }

  Future<List<Map<String, Object?>>> getCardsModifiedSince(int sinceMs) async {
    if (sinceMs <= 0) return getAllCardsForSync();
    final database = await db;
    return database.query(
      'fsrs_cards',
      where: 'last_reviewed_at IS NOT NULL AND last_reviewed_at >= ?',
      whereArgs: [sinceMs],
    );
  }

  Future<List<Map<String, Object?>>> getAllDailyStatsForSync() async {
    final database = await db;
    return database.query('daily_stats');
  }

  Future<List<Map<String, Object?>>> getDailyStatRowForDate(String date) async {
    final database = await db;
    return database.query('daily_stats', where: 'date = ?', whereArgs: [date]);
  }

  Future<Set<String>> getWordIdsReviewedSince(
    int sinceMs, {
    int? graduatedAfterMs,
  }) async {
    final database = await db;
    final where = graduatedAfterMs == null
        ? 'last_reviewed_at IS NOT NULL AND last_reviewed_at >= ?'
        : 'last_reviewed_at IS NOT NULL AND last_reviewed_at >= ? AND due_at > ?';
    final whereArgs = graduatedAfterMs == null
        ? [sinceMs]
        : [sinceMs, graduatedAfterMs];
    final rows = await database.query(
      'fsrs_cards',
      columns: ['word_id'],
      where: where,
      whereArgs: whereArgs,
    );
    return rows
        .map((r) => (r['word_id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  Future<void> applySyncedCard(Map<String, dynamic> payload) async {
    final wordId = (payload['word_id'] ?? '').toString();
    if (wordId.isEmpty) return;
    final database = await db;
    final remoteReviewed = (payload['last_reviewed_at'] as num?)?.toInt() ?? 0;
    final existing = await database.query(
      'fsrs_cards',
      columns: ['last_reviewed_at'],
      where: 'word_id = ?',
      whereArgs: [wordId],
    );
    if (existing.isNotEmpty) {
      final localReviewed = (existing.first['last_reviewed_at'] as int?) ?? 0;
      if (remoteReviewed < localReviewed) return;
    }
    await database.insert(
      'fsrs_cards',
      {
        'word_id': wordId,
        'stability': (payload['stability'] as num?)?.toDouble() ?? 0.0,
        'difficulty': (payload['difficulty'] as num?)?.toDouble() ?? 0.0,
        'elapsed_days': (payload['elapsed_days'] as num?)?.toInt() ?? 0,
        'scheduled_days': (payload['scheduled_days'] as num?)?.toInt() ?? 0,
        'reps': (payload['reps'] as num?)?.toInt() ?? 0,
        'lapses': (payload['lapses'] as num?)?.toInt() ?? 0,
        'state': (payload['state'] ?? 'new').toString(),
        'due_at': (payload['due_at'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
        'last_reviewed_at': remoteReviewed == 0 ? null : remoteReviewed,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> applySyncedDailyStats(Map<String, dynamic> payload) async {
    final date = (payload['date'] ?? '').toString();
    if (date.isEmpty) return;
    final database = await db;
    final existing = await database.query('daily_stats', where: 'date = ?', whereArgs: [date]);
    final newCount = (payload['new_count'] as num?)?.toInt() ?? 0;
    final reviewCount = (payload['review_count'] as num?)?.toInt() ?? 0;
    final correctCount = (payload['correct_count'] as num?)?.toInt() ?? 0;
    final studySeconds = (payload['study_seconds'] as num?)?.toInt() ?? 0;

    if (existing.isEmpty) {
      await database.insert('daily_stats', {
        'date': date,
        'new_count': newCount,
        'review_count': reviewCount,
        'correct_count': correctCount,
        'study_seconds': studySeconds,
      });
    } else {
      final row = existing.first;
      await database.update(
        'daily_stats',
        {
          'new_count': (row['new_count'] as int) > newCount ? row['new_count'] : newCount,
          'review_count': (row['review_count'] as int) > reviewCount ? row['review_count'] : reviewCount,
          'correct_count': (row['correct_count'] as int) > correctCount ? row['correct_count'] : correctCount,
          'study_seconds': (row['study_seconds'] as int) > studySeconds ? row['study_seconds'] : studySeconds,
        },
        where: 'date = ?',
        whereArgs: [date],
      );
    }
  }

  Future<List<Map<String, Object?>>> getReviewLogsModifiedSince(int sinceMs) async {
    final database = await db;
    return database.query(
      'review_logs',
      columns: ['word_id', 'rating', 'state_before', 'scheduled_days', 'reviewed_at'],
      where: 'reviewed_at >= ?',
      whereArgs: [sinceMs],
      orderBy: 'reviewed_at ASC',
    );
  }

  /// Idempotently inserts a synced review log (deduplicated by unique index on word_id + reviewed_at).
  Future<void> applySyncedReviewLog(Map<String, dynamic> payload) async {
    final wordId = (payload['word_id'] ?? '').toString();
    final reviewedAt = (payload['reviewed_at'] as num?)?.toInt() ?? 0;
    if (wordId.isEmpty || reviewedAt <= 0) return;
    final database = await db;
    await database.insert(
      'review_logs',
      {
        'word_id': wordId,
        'rating': (payload['rating'] as num?)?.toInt() ?? 3,
        'state_before': (payload['state_before'] ?? 'review').toString(),
        'scheduled_days': (payload['scheduled_days'] as num?)?.toInt() ?? 0,
        'reviewed_at': reviewedAt,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<bool> hasReviewLogsForDate(String date) async {
    final parts = date.split('-');
    if (parts.length != 3) return false;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return false;
    final startMs = DateTime(y, m, d).millisecondsSinceEpoch;
    final endMs = DateTime(y, m, d, 23, 59, 59, 999).millisecondsSinceEpoch;
    final database = await db;
    final cnt = Sqflite.firstIntValue(
          await database.rawQuery(
            'SELECT COUNT(*) FROM review_logs WHERE reviewed_at >= ? AND reviewed_at <= ?',
            [startMs, endMs],
          ),
        ) ??
        0;
    return cnt > 0;
  }

  /// Recomputes daily_stats deterministically from deduplicated review_logs for the given
  /// local calendar dates (YYYY-MM-DD). Guarantees 100% consistent counts across devices
  /// even when two devices review the same word offline simultaneously.
  Future<void> recomputeDailyStatsFromLogs(Iterable<String> dates) async {
    final uniqueDates = dates.where((d) => d.length == 10).toSet();
    if (uniqueDates.isEmpty) return;
    final database = await db;

    for (final date in uniqueDates) {
      final parts = date.split('-');
      if (parts.length != 3) continue;
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y == null || m == null || d == null) continue;
      final startMs = DateTime(y, m, d).millisecondsSinceEpoch;
      final endMs = DateTime(y, m, d, 23, 59, 59, 999).millisecondsSinceEpoch;

      final rows = await database.query(
        'review_logs',
        columns: ['word_id', 'rating', 'state_before', 'scheduled_days', 'reviewed_at'],
        where: 'reviewed_at >= ? AND reviewed_at <= ?',
        whereArgs: [startMs, endMs],
        orderBy: 'reviewed_at ASC',
      );
      if (rows.isEmpty) continue;

      final byWord = <String, List<Map<String, Object?>>>{};
      for (final r in rows) {
        final wid = (r['word_id'] ?? '').toString();
        if (wid.isEmpty) continue;
        byWord.putIfAbsent(wid, () => []).add(r);
      }

      int newCount = 0;
      int reviewCount = 0;
      int correctCount = 0;
      for (final logs in byWord.values) {
        // Only count words that graduated at least once on this day (scheduled_days >= 1)
        Map<String, Object?>? firstGraduated;
        for (final log in logs) {
          if (((log['scheduled_days'] as int?) ?? 0) >= 1) {
            firstGraduated = log;
            break;
          }
        }
        if (firstGraduated == null) continue;

        final startedAsNew = (logs.first['state_before'] ?? '').toString() == 'new';
        if (startedAsNew) {
          newCount++;
        } else {
          reviewCount++;
        }
        final rating = (firstGraduated['rating'] as int?) ?? 0;
        if (rating >= FsrsRating.good.value) {
          correctCount++;
        }
      }

      final studySeconds = rows.length * 8;
      final existing = await database.query(
        'daily_stats',
        where: 'date = ?',
        whereArgs: [date],
      );
      if (existing.isEmpty) {
        await database.insert('daily_stats', {
          'date': date,
          'new_count': newCount,
          'review_count': reviewCount,
          'correct_count': correctCount,
          'study_seconds': studySeconds,
        });
      } else {
        await database.update(
          'daily_stats',
          {
            'new_count': newCount,
            'review_count': reviewCount,
            'correct_count': correctCount,
            'study_seconds': studySeconds,
          },
          where: 'date = ?',
          whereArgs: [date],
        );
      }
    }
  }

  /// Returns words matching the mastered criteria used by [getSummary]
  /// (`state = 'review' AND scheduled_days >= 7`), ordered by retention interval.
  Future<List<WordEntry>> getMasteredWords({
    String query = '',
    int limit = 500,
  }) async {
    final database = await db;
    final trimmed = query.trim();
    final q = '%$trimmed%';
    final rows = trimmed.isEmpty
        ? await database.rawQuery(
            '''
            SELECT w.* FROM dict.words w
            INNER JOIN main.fsrs_cards c ON c.word_id = w.id
            WHERE c.state = 'review' AND c.scheduled_days >= 7
            ORDER BY c.scheduled_days DESC, c.last_reviewed_at DESC
            LIMIT ?
            ''',
            [limit],
          )
        : await database.rawQuery(
            '''
            SELECT w.* FROM dict.words w
            INNER JOIN main.fsrs_cards c ON c.word_id = w.id
            WHERE c.state = 'review' AND c.scheduled_days >= 7
              AND (w.headword LIKE ? OR w.meaning_zh LIKE ?)
            ORDER BY c.scheduled_days DESC, c.last_reviewed_at DESC
            LIMIT ?
            ''',
            [q, q, limit],
          );
    return _hydrateWords(database, rows);
  }

  /// Returns unlearned word count for the given wordbook/mix (used to estimate days to finish).
  Future<int> getUnlearnedWordCount(
    String wordbookId, {
    List<String> mixBookIds = const [],
  }) async {
    final database = await db;
    final isAll = wordbookId == allMixBookId;
    final hasCustomMix = isAll && mixBookIds.isNotEmpty;
    if (hasCustomMix) {
      final placeholders = List.filled(mixBookIds.length, '?').join(',');
      return Sqflite.firstIntValue(
            await database.rawQuery(
              '''
              SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww
              LEFT JOIN main.fsrs_cards c ON c.word_id = ww.word_id
              WHERE ww.wordbook_id IN ($placeholders) AND c.word_id IS NULL
              ''',
              mixBookIds,
            ),
          ) ??
          0;
    }
    if (isAll) {
      return Sqflite.firstIntValue(
            await database.rawQuery(
              '''
              SELECT COUNT(*) FROM dict.words w
              LEFT JOIN main.fsrs_cards c ON c.word_id = w.id
              WHERE c.word_id IS NULL
              ''',
            ),
          ) ??
          0;
    }
    return Sqflite.firstIntValue(
          await database.rawQuery(
            '''
            SELECT COUNT(*) FROM dict.wordbook_words ww
            LEFT JOIN main.fsrs_cards c ON c.word_id = ww.word_id
            WHERE ww.wordbook_id = ? AND c.word_id IS NULL
            ''',
            [wordbookId],
          ),
        ) ??
        0;
  }

  /// Returns all standalone phrasebooks (`category = 'phrase'`) plus the virtual
  /// `个人短语书` (`phrase_allmix`), using independent `phrase_progress` stats.
  Future<List<Wordbook>> getPhrasebooks({List<String> mixBookIds = const []}) async {
    final database = await db;
    final rows = await database.rawQuery('''
      SELECT wb.*,
        wb.word_count AS total_cnt,
        (SELECT COUNT(*) FROM dict.wordbook_words ww
          INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id
          WHERE ww.wordbook_id = wb.id AND pp.status = 'mastered') AS mastered_cnt
      FROM dict.wordbooks wb
      WHERE wb.category = 'phrase'
      ORDER BY wb.sort_order ASC
    ''');

    final hasCustomMix = mixBookIds.isNotEmpty;
    final mixPlaceholders = List.filled(mixBookIds.length, '?').join(',');
    final allPhraseIdsQuery = hasCustomMix
        ? 'SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww '
            'WHERE ww.wordbook_id IN ($mixPlaceholders)'
        : "SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww "
            "INNER JOIN dict.wordbooks wb ON wb.id = ww.wordbook_id "
            "WHERE wb.category = 'phrase'";
    final allMasteredQuery = hasCustomMix
        ? 'SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww '
            'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
            "WHERE ww.wordbook_id IN ($mixPlaceholders) AND pp.status = 'mastered'"
        : 'SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww '
            "INNER JOIN dict.wordbooks wb ON wb.id = ww.wordbook_id "
            'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
            "WHERE wb.category = 'phrase' AND pp.status = 'mastered'";

    final totalMix = Sqflite.firstIntValue(
          await database.rawQuery(
            allPhraseIdsQuery,
            hasCustomMix ? mixBookIds : const [],
          ),
        ) ??
        0;
    final masteredMix = Sqflite.firstIntValue(
          await database.rawQuery(
            allMasteredQuery,
            hasCustomMix ? mixBookIds : const [],
          ),
        ) ??
        0;

    final list = <Wordbook>[
      Wordbook(
        id: phraseMixBookId,
        langCode: 'en',
        category: 'phrase_mix',
        title: '个人短语书',
        subtitle: hasCustomMix ? '已选 ${mixBookIds.length} 本短语书融合' : '融合全部短语书自由练习',
        description: '自由勾选要组合学习的短语书，按组（5条/组）与单元（4组/单元）进行拼写、听写与复述训练。',
        coverAsset: 'assets/covers/mix.jpg',
        accentHex: '#0D9488',
        levelTag: hasCustomMix ? '${mixBookIds.length}本' : '全部',
        wordCount: totalMix,
        masteredCount: masteredMix,
        dueCount: 0,
        sortOrder: 0,
        isVirtual: true,
      ),
    ];

    for (final r in rows) {
      list.add(
        Wordbook(
          id: r['id'] as String,
          langCode: (r['lang_code'] as String?) ?? 'en',
          category: (r['category'] as String?) ?? 'phrase',
          title: (r['title'] as String?) ?? '',
          subtitle: (r['subtitle'] as String?) ?? '',
          description: (r['description'] as String?) ?? '',
          coverAsset: (r['cover_asset'] as String?) ?? 'assets/covers/phr_verbs.jpg',
          accentHex: (r['accent_hex'] as String?) ?? '#0D9488',
          levelTag: (r['level_tag'] as String?) ?? 'Phrases',
          wordCount: (r['total_cnt'] as int?) ?? 0,
          masteredCount: (r['mastered_cnt'] as int?) ?? 0,
          dueCount: 0,
          sortOrder: (r['sort_order'] as int?) ?? 0,
        ),
      );
    }
    return list;
  }

  /// Independent summary counts for the active phrasebook (`total`, `learned`, `mastered`).
  Future<Map<String, int>> getPhraseSummary({
    required String phraseBookId,
    List<String> mixBookIds = const [],
  }) async {
    final database = await db;
    final isMix = phraseBookId == phraseMixBookId;
    final hasCustomMix = isMix && mixBookIds.isNotEmpty;
    final mixPlaceholders = List.filled(mixBookIds.length, '?').join(',');

    final total = hasCustomMix
        ? (Sqflite.firstIntValue(
              await database.rawQuery(
                'SELECT COUNT(DISTINCT word_id) FROM dict.wordbook_words WHERE wordbook_id IN ($mixPlaceholders)',
                mixBookIds,
              ),
            ) ??
            0)
        : isMix
            ? (Sqflite.firstIntValue(
                  await database.rawQuery(
                    "SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww "
                    "INNER JOIN dict.wordbooks wb ON wb.id = ww.wordbook_id "
                    "WHERE wb.category = 'phrase'",
                  ),
                ) ??
                0)
            : (Sqflite.firstIntValue(
                  await database.rawQuery(
                    'SELECT COUNT(*) FROM dict.wordbook_words WHERE wordbook_id = ?',
                    [phraseBookId],
                  ),
                ) ??
                0);

    final learned = hasCustomMix
        ? (Sqflite.firstIntValue(
              await database.rawQuery(
                'SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww '
                'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
                'WHERE ww.wordbook_id IN ($mixPlaceholders)',
                mixBookIds,
              ),
            ) ??
            0)
        : isMix
            ? (Sqflite.firstIntValue(
                  await database.rawQuery(
                    "SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww "
                    "INNER JOIN dict.wordbooks wb ON wb.id = ww.wordbook_id "
                    'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
                    "WHERE wb.category = 'phrase'",
                  ),
                ) ??
                0)
            : (Sqflite.firstIntValue(
                  await database.rawQuery(
                    'SELECT COUNT(*) FROM dict.wordbook_words ww '
                    'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
                    'WHERE ww.wordbook_id = ?',
                    [phraseBookId],
                  ),
                ) ??
                0);

    final mastered = hasCustomMix
        ? (Sqflite.firstIntValue(
              await database.rawQuery(
                'SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww '
                'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
                "WHERE ww.wordbook_id IN ($mixPlaceholders) AND pp.status = 'mastered'",
                mixBookIds,
              ),
            ) ??
            0)
        : isMix
            ? (Sqflite.firstIntValue(
                  await database.rawQuery(
                    "SELECT COUNT(DISTINCT ww.word_id) FROM dict.wordbook_words ww "
                    "INNER JOIN dict.wordbooks wb ON wb.id = ww.wordbook_id "
                    'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
                    "WHERE wb.category = 'phrase' AND pp.status = 'mastered'",
                  ),
                ) ??
                0)
            : (Sqflite.firstIntValue(
                  await database.rawQuery(
                    'SELECT COUNT(*) FROM dict.wordbook_words ww '
                    'INNER JOIN main.phrase_progress pp ON pp.phrase_id = ww.word_id '
                    "WHERE ww.wordbook_id = ? AND pp.status = 'mastered'",
                    [phraseBookId],
                  ),
                ) ??
                0);

    return {'total': total, 'learned': learned, 'mastered': mastered};
  }

  /// Returns ordered phrase entries belonging to a phrasebook (or `phrase_allmix`).
  Future<List<WordEntry>> getPhrasesByBook(
    String phraseBookId, {
    List<String> mixBookIds = const [],
    int limit = 2000,
  }) async {
    final database = await db;
    final isMix = phraseBookId == phraseMixBookId;
    final hasCustomMix = isMix && mixBookIds.isNotEmpty;
    final mixPlaceholders = List.filled(mixBookIds.length, '?').join(',');

    final rows = hasCustomMix
        ? await database.rawQuery(
            '''
            SELECT DISTINCT w.* FROM dict.words w
            INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
            WHERE ww.wordbook_id IN ($mixPlaceholders)
            ORDER BY ww.wordbook_id ASC, ww.sort_order ASC
            LIMIT ?
            ''',
            [...mixBookIds, limit],
          )
        : isMix
            ? await database.rawQuery(
                '''
                SELECT DISTINCT w.* FROM dict.words w
                INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                INNER JOIN dict.wordbooks wb ON wb.id = ww.wordbook_id
                WHERE wb.category = 'phrase'
                ORDER BY wb.sort_order ASC, ww.sort_order ASC
                LIMIT ?
                ''',
                [limit],
              )
            : await database.rawQuery(
                '''
                SELECT w.* FROM dict.words w
                INNER JOIN dict.wordbook_words ww ON ww.word_id = w.id
                WHERE ww.wordbook_id = ?
                ORDER BY ww.sort_order ASC
                LIMIT ?
                ''',
                [phraseBookId, limit],
              );
    return _hydrateWords(database, rows);
  }

  Future<Map<String, String>> getPhraseProgressMap(Iterable<String> phraseIds) async {
    final ids = phraseIds.toSet().toList();
    if (ids.isEmpty) return const {};
    final database = await db;
    final result = <String, String>{};
    const chunkSize = 400;
    for (var i = 0; i < ids.length; i += chunkSize) {
      final chunk = ids.sublist(
        i,
        i + chunkSize > ids.length ? ids.length : i + chunkSize,
      );
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await database.rawQuery(
        'SELECT phrase_id, status FROM main.phrase_progress WHERE phrase_id IN ($placeholders)',
        chunk,
      );
      for (final r in rows) {
        result[(r['phrase_id'] ?? '').toString()] = (r['status'] ?? 'learning').toString();
      }
    }
    return result;
  }

  Future<void> recordPhraseResult({
    required String phraseId,
    required String mode,
    required bool passed,
  }) async {
    final database = await db;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final existing = await database.query(
      'phrase_progress',
      where: 'phrase_id = ?',
      whereArgs: [phraseId],
    );
    if (existing.isEmpty) {
      await database.insert('phrase_progress', {
        'phrase_id': phraseId,
        'status': passed ? 'mastered' : 'learning',
        'attempts': 1,
        'correct_count': passed ? 1 : 0,
        'last_mode': mode,
        'updated_at': nowMs,
      });
    } else {
      final row = existing.first;
      final prevStatus = (row['status'] ?? 'learning').toString();
      await database.update(
        'phrase_progress',
        {
          'status': passed ? 'mastered' : prevStatus,
          'attempts': ((row['attempts'] as int?) ?? 0) + 1,
          'correct_count': ((row['correct_count'] as int?) ?? 0) + (passed ? 1 : 0),
          'last_mode': mode,
          'updated_at': nowMs,
        },
        where: 'phrase_id = ?',
        whereArgs: [phraseId],
      );
    }
  }

  Future<List<Map<String, Object?>>> getPhraseProgressModifiedSince(int sinceMs) async {
    final database = await db;
    return database.query(
      'phrase_progress',
      where: 'updated_at >= ?',
      whereArgs: [sinceMs],
      orderBy: 'updated_at ASC',
    );
  }

  /// Idempotently merges a synced phrase_progress row (keeps mastered status once reached
  /// and takes max attempts/correct_count for monotonic cross-device convergence).
  Future<void> applySyncedPhraseProgress(Map<String, dynamic> payload) async {
    final phraseId = (payload['phrase_id'] ?? '').toString();
    if (phraseId.isEmpty) return;
    final remoteUpdated = (payload['updated_at'] as num?)?.toInt() ?? 0;
    final remoteStatus = (payload['status'] ?? 'learning').toString();
    final remoteAttempts = (payload['attempts'] as num?)?.toInt() ?? 0;
    final remoteCorrect = (payload['correct_count'] as num?)?.toInt() ?? 0;
    final remoteMode = (payload['last_mode'] ?? '').toString();

    final database = await db;
    final existing = await database.query(
      'phrase_progress',
      where: 'phrase_id = ?',
      whereArgs: [phraseId],
    );
    if (existing.isEmpty) {
      await database.insert('phrase_progress', {
        'phrase_id': phraseId,
        'status': remoteStatus,
        'attempts': remoteAttempts,
        'correct_count': remoteCorrect,
        'last_mode': remoteMode,
        'updated_at': remoteUpdated,
      });
      return;
    }

    final row = existing.first;
    final localUpdated = (row['updated_at'] as int?) ?? 0;
    final localStatus = (row['status'] ?? 'learning').toString();
    final localAttempts = (row['attempts'] as int?) ?? 0;
    final localCorrect = (row['correct_count'] as int?) ?? 0;
    final localMode = (row['last_mode'] ?? '').toString();

    final mergedStatus =
        (localStatus == 'mastered' || remoteStatus == 'mastered') ? 'mastered' : 'learning';
    final mergedAttempts = remoteAttempts > localAttempts ? remoteAttempts : localAttempts;
    final mergedCorrect = remoteCorrect > localCorrect ? remoteCorrect : localCorrect;
    final mergedMode = remoteUpdated >= localUpdated && remoteMode.isNotEmpty
        ? remoteMode
        : localMode;
    final mergedUpdated = remoteUpdated > localUpdated ? remoteUpdated : localUpdated;

    await database.update(
      'phrase_progress',
      {
        'status': mergedStatus,
        'attempts': mergedAttempts,
        'correct_count': mergedCorrect,
        'last_mode': mergedMode,
        'updated_at': mergedUpdated,
      },
      where: 'phrase_id = ?',
      whereArgs: [phraseId],
    );
  }
}
