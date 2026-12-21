import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:globalmeow/domain/fsrs.dart';
import 'package:globalmeow/domain/models.dart';
import 'package:globalmeow/services/updater_service.dart';

void main() {
  group('FsrsEngine', () {
    const engine = FsrsEngine();

    test('new card reviewed as Good transitions to review with positive interval', () {
      final card = FsrsCard.initial('en_adapt');
      final res = engine.review(card, FsrsRating.good, now: DateTime.utc(2026, 1, 1));
      expect(res.card.state, FsrsState.review);
      expect(res.card.reps, 1);
      expect(res.card.scheduledDays, greaterThanOrEqualTo(1));
      expect(res.card.dueAt.isAfter(DateTime.utc(2026, 1, 1)), isTrue);
    });

    test('new card reviewed as Again enters learning and increments lapses', () {
      final card = FsrsCard.initial('en_adapt');
      final res = engine.review(card, FsrsRating.again, now: DateTime.utc(2026, 1, 1));
      expect(res.card.state, FsrsState.learning);
      expect(res.card.lapses, 1);
      expect(res.interval.inMinutes, 1);
    });

    test('Easy produces longer interval than Good which exceeds Hard', () {
      final card = FsrsCard.initial('en_adapt');
      final now = DateTime.utc(2026, 1, 1);
      final hard = engine.review(card, FsrsRating.hard, now: now).interval;
      final good = engine.review(card, FsrsRating.good, now: now).interval;
      final easy = engine.review(card, FsrsRating.easy, now: now).interval;
      expect(good > hard, isTrue);
      expect(easy >= good, isTrue);
    });

    test('previewLabels returns all 4 ratings', () {
      final labels = engine.previewLabels(FsrsCard.initial('en_adapt'));
      expect(labels.keys.length, 4);
      expect(labels[FsrsRating.again], isNotEmpty);
      expect(labels[FsrsRating.easy], isNotEmpty);
    });
  });

  group('UpdaterService.compareSemver', () {
    test('compares semantic versions properly', () {
      expect(UpdaterService.compareSemver('0.0.2', '0.0.1'), 1);
      expect(UpdaterService.compareSemver('v1.0.0', '0.9.9'), 1);
      expect(UpdaterService.compareSemver('0.0.1', 'v0.0.1'), 0);
      expect(UpdaterService.compareSemver('0.0.1', '0.1.0'), -1);
    });
  });

  group('Wordbook seed bundle', () {
    test('all wordbooks have existing cover images and thousands of real words', () {
      final gzBytes = File('assets/data/wordbooks_en.json.gz').readAsBytesSync();
      final raw = utf8.decode(gzip.decode(gzBytes));
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final books = (data['wordbooks'] as List).cast<Map<String, dynamic>>();
      final words = (data['words'] as List).cast<Map<String, dynamic>>();

      expect(books.length, greaterThanOrEqualTo(11));
      expect(words.length, greaterThanOrEqualTo(15000));

      for (final b in books) {
        final cover = b['cover_asset'] as String;
        expect(File(cover).existsSync(), isTrue, reason: 'Missing cover: $cover');
        expect((b['word_count'] as int), greaterThanOrEqualTo(2000), reason: 'Too few words: ${b['id']}');
      }
      expect(File('assets/covers/allmix.jpg').existsSync(), isTrue);
      expect(File('assets/images/globalmeow_icon.png').existsSync(), isTrue);
    });
  });
}
