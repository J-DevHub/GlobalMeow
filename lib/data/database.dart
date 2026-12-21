import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../domain/fsrs.dart';
import '../domain/models.dart';

class GlobalMeowDatabase {
  static const String _dbName = 'globalmeow.db';
  static const int _dbVersion = 2;
  static const String allMixBookId = 'allmix';

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    _db = await openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    await _ensureSeedLoaded(_db!);
    return _db!;
  }

  Future<void> _onUpgrade(Database database, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Refresh dictionary tables while preserving fsrs_cards, review_logs, and daily_stats.
      await database.transaction((txn) async {
        await txn.delete('wordbook_words');
        await txn.delete('examples');
        await txn.delete('related_words');
        await txn.delete('words');
        await txn.delete('wordbooks');
      });
    }
  }

  Future<void> _onCreate(Database database, int version) async {
    await database.execute('''
      CREATE TABLE wordbooks (
        id TEXT PRIMARY KEY,
        lang_code TEXT NOT NULL DEFAULT 'en',
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        subtitle TEXT NOT NULL,
        description TEXT NOT NULL,
        cover_asset TEXT NOT NULL,
        accent_hex TEXT NOT NULL,
        level_tag TEXT NOT NULL,
        word_count INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await database.execute('''
      CREATE TABLE words (
        id TEXT PRIMARY KEY,
        lang_code TEXT NOT NULL DEFAULT 'en',
        content_type TEXT NOT NULL DEFAULT 'word',
        headword TEXT NOT NULL,
        phonetic_uk TEXT NOT NULL,
        phonetic_us TEXT NOT NULL,
        part_of_speech TEXT NOT NULL,
        meaning_zh TEXT NOT NULL,
        definition_en TEXT NOT NULL,
        frequency_rank INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await database.execute('''
      CREATE TABLE wordbook_words (
        wordbook_id TEXT NOT NULL,
        word_id TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (wordbook_id, word_id)
      )
    ''');

    await database.execute('''
      CREATE TABLE examples (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word_id TEXT NOT NULL,
        sentence TEXT NOT NULL,
        translation_zh TEXT NOT NULL,
        source_tag TEXT NOT NULL DEFAULT ''
      )
    ''');

    await database.execute('''
      CREATE TABLE related_words (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word_id TEXT NOT NULL,
        term TEXT NOT NULL,
        relation_type TEXT NOT NULL,
        note_zh TEXT NOT NULL
      )
    ''');

    await database.execute('''
      CREATE TABLE fsrs_cards (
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
      CREATE TABLE review_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        word_id TEXT NOT NULL,
        rating INTEGER NOT NULL,
        state_before TEXT NOT NULL,
        scheduled_days INTEGER NOT NULL,
        reviewed_at INTEGER NOT NULL
      )
    ''');

    await database.execute('''
      CREATE TABLE daily_stats (
        date TEXT PRIMARY KEY,
        new_count INTEGER NOT NULL DEFAULT 0,
        review_count INTEGER NOT NULL DEFAULT 0,
        correct_count INTEGER NOT NULL DEFAULT 0,
        study_seconds INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await database.execute('CREATE INDEX idx_examples_word ON examples(word_id)');
    await database.execute('CREATE INDEX idx_related_word ON related_words(word_id)');
    await database.execute('CREATE INDEX idx_cards_due ON fsrs_cards(due_at)');
  }

  Future<void> _ensureSeedLoaded(Database database) async {
    final wordCount = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM words'),
        ) ??
        0;
    if (wordCount >= 1000) return;

    final gzData = await rootBundle.load('assets/data/wordbooks_en.json.gz');
    final jsonBytes = gzip.decode(gzData.buffer.asUint8List());
    final data = jsonDecode(utf8.decode(jsonBytes)) as Map<String, dynamic>;
    final books = (data['wordbooks'] as List).cast<Map<String, dynamic>>();
    final words = (data['words'] as List).cast<Map<String, dynamic>>();

    await database.transaction((txn) async {
      await txn.delete('wordbook_words');
      await txn.delete('examples');
      await txn.delete('related_words');
      await txn.delete('words');
      await txn.delete('wordbooks');

      final batch = txn.batch();
      for (final b in books) {
        batch.insert(
          'wordbooks',
          {
            'id': b['id'],
            'lang_code': b['lang_code'] ?? 'en',
            'category': b['category'] ?? 'exam',
            'title': b['title'],
            'subtitle': b['subtitle'] ?? '',
            'description': b['description'] ?? '',
            'cover_asset': b['cover_asset'] ?? 'assets/covers/allmix.jpg',
            'accent_hex': b['accent_hex'] ?? '#5B6AF0',
            'level_tag': b['level_tag'] ?? '',
            'word_count': b['word_count'] ?? 0,
            'sort_order': b['sort_order'] ?? 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (var i = 0; i < words.length; i++) {
        final w = words[i];
        final wid = w['id'] as String;
        batch.insert(
          'words',
          {
            'id': wid,
            'lang_code': w['lang_code'] ?? 'en',
            'content_type': w['content_type'] ?? 'word',
            'headword': w['headword'],
            'phonetic_uk': w['phonetic_uk'] ?? '',
            'phonetic_us': w['phonetic_us'] ?? '',
            'part_of_speech': w['part_of_speech'] ?? '',
            'meaning_zh': w['meaning_zh'] ?? '',
            'definition_en': w['definition_en'] ?? '',
            'frequency_rank': w['frequency_rank'] ?? 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        final bookIds = (w['books'] as List? ?? const []).cast<String>();
        for (final bid in bookIds) {
          batch.insert(
            'wordbook_words',
            {'wordbook_id': bid, 'word_id': wid, 'sort_order': i},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }

        for (final ex in (w['examples'] as List? ?? const []).cast<Map<String, dynamic>>()) {
          batch.insert('examples', {
            'word_id': wid,
            'sentence': ex['sentence'] ?? '',
            'translation_zh': ex['translation_zh'] ?? '',
            'source_tag': ex['source_tag'] ?? '',
          });
        }

        for (final rel in (w['related'] as List? ?? const []).cast<Map<String, dynamic>>()) {
          batch.insert('related_words', {
            'word_id': wid,
            'term': rel['term'] ?? '',
            'relation_type': rel['relation_type'] ?? 'synonym',
            'note_zh': rel['note_zh'] ?? '',
          });
        }
      }
      await batch.commit(noResult: true);
    });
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
        (SELECT COUNT(*) FROM wordbook_words ww WHERE ww.wordbook_id = wb.id) AS total_cnt,
        (SELECT COUNT(*) FROM wordbook_words ww
          INNER JOIN fsrs_cards c ON c.word_id = ww.word_id
          WHERE ww.wordbook_id = wb.id AND c.state = 'review' AND c.scheduled_days >= 7) AS mastered_cnt,
        (SELECT COUNT(*) FROM wordbook_words ww
          INNER JOIN fsrs_cards c ON c.word_id = ww.word_id
          WHERE ww.wordbook_id = wb.id AND c.due_at <= ?) AS due_cnt
      FROM wordbooks wb
      ORDER BY wb.sort_order ASC
    ''', [nowMs]);

    final totalUnique = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM words'),
        ) ??
        0;
    final masteredUnique = Sqflite.firstIntValue(
          await database.rawQuery(
            "SELECT COUNT(*) FROM fsrs_cards WHERE state = 'review' AND scheduled_days >= 7",
          ),
        ) ??
        0;
    final dueUnique = Sqflite.firstIntValue(
          await database.rawQuery(
            'SELECT COUNT(*) FROM fsrs_cards WHERE due_at <= ?',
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
        subtitle: '跨词书去重盲抽',
        description: '从所有内置词书中自动去重并随机抽取，打破顺序记忆，全面巩固词汇。',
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

    final exRows = await database.query(
      'examples',
      where: 'word_id IN ($placeholders)',
      whereArgs: ids,
    );
    final relRows = await database.query(
      'related_words',
      where: 'word_id IN ($placeholders)',
      whereArgs: ids,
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
                SELECT w.* FROM words w
                INNER JOIN fsrs_cards c ON c.word_id = w.id
                WHERE c.due_at <= ?
                ORDER BY $orderDue
                LIMIT ?
              ''', [nowMs, remainingReview])
            : await database.rawQuery('''
                SELECT w.* FROM words w
                INNER JOIN wordbook_words ww ON ww.word_id = w.id
                INNER JOIN fsrs_cards c ON c.word_id = w.id
                WHERE ww.wordbook_id = ? AND c.due_at <= ?
                ORDER BY $orderDue
                LIMIT ?
              ''', [wordbookId, nowMs, remainingReview]);

    final newRows = remainingNew <= 0
        ? <Map<String, Object?>>[]
        : isAll
            ? await database.rawQuery('''
                SELECT w.* FROM words w
                LEFT JOIN fsrs_cards c ON c.word_id = w.id
                WHERE c.word_id IS NULL
                ORDER BY RANDOM()
                LIMIT ?
              ''', [remainingNew])
            : await database.rawQuery('''
                SELECT w.* FROM words w
                INNER JOIN wordbook_words ww ON ww.word_id = w.id
                LEFT JOIN fsrs_cards c ON c.word_id = w.id
                WHERE ww.wordbook_id = ? AND c.word_id IS NULL
                ORDER BY $orderNew
                LIMIT ?
              ''', [wordbookId, remainingNew]);

    final combined = [...dueRows, ...newRows];
    return _hydrateWords(database, combined);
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
                ? 'SELECT * FROM words ORDER BY headword ASC LIMIT ?'
                : 'SELECT * FROM words WHERE headword LIKE ? OR meaning_zh LIKE ? ORDER BY headword ASC LIMIT ?',
            query.trim().isEmpty ? [limit] : [q, q, limit],
          )
        : await database.rawQuery(
            query.trim().isEmpty
                ? '''
                  SELECT w.* FROM words w
                  INNER JOIN wordbook_words ww ON ww.word_id = w.id
                  WHERE ww.wordbook_id = ?
                  ORDER BY w.headword ASC
                  LIMIT ?
                '''
                : '''
                  SELECT w.* FROM words w
                  INNER JOIN wordbook_words ww ON ww.word_id = w.id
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
          await database.rawQuery('SELECT COUNT(*) FROM words'),
        ) ??
        0;
    final learned = Sqflite.firstIntValue(
          await database.rawQuery('SELECT COUNT(*) FROM fsrs_cards'),
        ) ??
        0;
    final mastered = Sqflite.firstIntValue(
          await database.rawQuery(
            "SELECT COUNT(*) FROM fsrs_cards WHERE state = 'review' AND scheduled_days >= 7",
          ),
        ) ??
        0;
    final due = Sqflite.firstIntValue(
          await database.rawQuery(
            'SELECT COUNT(*) FROM fsrs_cards WHERE due_at <= ?',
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
      if (i == 0) continue; // don't break streak if today hasn't started yet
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
