import 'dart:convert';
import 'dart:io';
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
  static const int _dictBundleVersion = 4; // Bump whenever assets/data/dict_en.db.gz updates
  static const String allMixBookId = 'allmix';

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
  }

  static String todayKey([DateTime? dt]) {
    final d = dt ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<List<Wordbook>> getWordbooks() async {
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
      ORDER BY wb.sort_order ASC
    ''', [nowMs]);

    final totalUnique = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM dict.words'),
        ) ??
        0;
    final masteredUnique = Sqflite.firstIntValue(
          await database.rawQuery(
            "SELECT COUNT(*) FROM main.fsrs_cards WHERE state = 'review' AND scheduled_days >= 7",
          ),
        ) ??
        0;
    final dueUnique = Sqflite.firstIntValue(
          await database.rawQuery(
            'SELECT COUNT(*) FROM main.fsrs_cards WHERE due_at <= ?',
            [nowMs],
          ),
        ) ??
        0;

    final list = <Wordbook>[
      Wordbook(
        id: allMixBookId,
        langCode: 'en',
        category: 'mix',
        title: '全部随机混合',
        subtitle: '10 万词库跨分类盲抽',
        description: '从全部垂直领域、口语、俚语及考纲词库中去重随机抽取，全面拓展真实词汇量。',
        coverAsset: 'assets/covers/allmix.jpg',
        accentHex: '#5B6AF0',
        levelTag: 'All',
        wordCount: totalUnique,
        masteredCount: masteredUnique,
        dueCount: dueUnique,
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

    final relMap = <String, List<RelatedWord>>{};
    for (final r in relRows) {
      final wid = r['word_id'] as String;
      relMap.putIfAbsent(wid, () => []).add(
            RelatedWord(
              term: r['term'] as String,
              relationType: r['relation_type'] as String,
              noteZh: r['note_zh'] as String,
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

  Future<List<WordEntry>> buildStudyQueue({
    required String wordbookId,
    required int dailyNewLimit,
    required int dailyReviewLimit,
    bool shuffle = false,
  }) async {
    final database = await db;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final today = await getTodayStats();
    final remainingNew = (dailyNewLimit - today.newCount).clamp(0, dailyNewLimit);
    final remainingReview =
        (dailyReviewLimit - today.reviewCount).clamp(0, dailyReviewLimit);

    final isAll = wordbookId == allMixBookId;
    final orderDue = shuffle || isAll ? 'RANDOM()' : 'c.due_at ASC';
    final orderNew = shuffle || isAll ? 'RANDOM()' : 'ww.sort_order ASC';

    final dueRows = remainingReview <= 0
        ? <Map<String, Object?>>[]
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

    final newRows = remainingNew <= 0
        ? <Map<String, Object?>>[]
        : isAll
            ? await database.rawQuery('''
                SELECT w.* FROM dict.words w
                LEFT JOIN main.fsrs_cards c ON c.word_id = w.id
                WHERE c.word_id IS NULL
                ORDER BY RANDOM()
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

    return _hydrateWords(database, [...dueRows, ...newRows]);
  }

  Future<List<WordEntry>> getWordsByBook(
    String wordbookId, {
    String query = '',
    int limit = 120,
  }) async {
    final database = await db;
    final q = '%${query.trim()}%';
    final isAll = wordbookId == allMixBookId;

    final rows = isAll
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

  Future<FsrsCard> recordReview({
    required WordEntry word,
    required FsrsRating rating,
    required FsrsEngine engine,
  }) async {
    final database = await db;
    final now = DateTime.now().toUtc();
    final isNew = word.card == null || word.card!.reps == 0;
    final prev = word.card ?? FsrsCard.initial(word.id);
    final res = engine.review(prev, rating, now: now);
    final next = res.card;
    final key = todayKey();

    await database.transaction((txn) async {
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

      final existing = await txn.query(
        'daily_stats',
        where: 'date = ?',
        whereArgs: [key],
      );
      final correctInc = rating.value >= FsrsRating.good.value ? 1 : 0;
      if (existing.isEmpty) {
        await txn.insert('daily_stats', {
          'date': key,
          'new_count': isNew ? 1 : 0,
          'review_count': isNew ? 0 : 1,
          'correct_count': correctInc,
          'study_seconds': 8,
        });
      } else {
        final row = existing.first;
        await txn.update(
          'daily_stats',
          {
            'new_count': (row['new_count'] as int) + (isNew ? 1 : 0),
            'review_count': (row['review_count'] as int) + (isNew ? 0 : 1),
            'correct_count': (row['correct_count'] as int) + correctInc,
            'study_seconds': (row['study_seconds'] as int) + 8,
          },
          where: 'date = ?',
          whereArgs: [key],
        );
      }
    });

    return next;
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

  Future<StudySummary> getSummary() async {
    final database = await db;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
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
    final due = Sqflite.firstIntValue(
          await database.rawQuery(
            'SELECT COUNT(*) FROM main.fsrs_cards WHERE due_at <= ?',
            [nowMs],
          ),
        ) ??
        0;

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

    int streak = 0;
    for (var i = 0; i < 365; i++) {
      final key = todayKey(now.subtract(Duration(days: i)));
      final rows = await database.query('daily_stats', where: 'date = ?', whereArgs: [key]);
      if (rows.isNotEmpty) {
        final totalDay = (rows.first['new_count'] as int) + (rows.first['review_count'] as int);
        if (totalDay > 0) {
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
}
