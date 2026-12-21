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
      expect(UpdaterService.compareSemver('0.0.4', '0.0.3'), 1);
      expect(UpdaterService.compareSemver('v1.0.0', '0.9.9'), 1);
      expect(UpdaterService.compareSemver('0.0.4', 'v0.0.4'), 0);
      expect(UpdaterService.compareSemver('0.0.4', '0.1.0'), -1);
    });
  });

  group('Pre-built 100k SQLite dictionary & covers', () {
    test('dict_en.db.gz and all 17 covers exist and are valid', () {
      final dbFile = File('assets/data/dict_en.db.gz');
      expect(dbFile.existsSync(), isTrue);
      expect(dbFile.lengthSync(), greaterThan(5 * 1024 * 1024));
      final bytes = dbFile.readAsBytesSync();
      // Verify gzip magic bytes
      expect(bytes[0], 0x1f);
      expect(bytes[1], 0x8b);

      const covers = [
        'daily.jpg', 'slang.jpg', 'tech.jpg', 'medical.jpg', 'legal.jpg',
        'mechanical.jpg', 'finance.jpg', 'business.jpg',
        'cet4.jpg', 'cet6.jpg', 'tem4.jpg', 'tem8.jpg', 'kaoyan.jpg',
        'ielts.jpg', 'toefl.jpg', 'gre.jpg', 'allmix.jpg',
      ];
      for (final c in covers) {
        expect(File('assets/covers/$c').existsSync(), isTrue, reason: 'Missing cover: $c');
      }
      expect(File('assets/images/globalmeow_icon.png').existsSync(), isTrue);
      expect(File('assets/images/globalmeow_icon_gold.png').existsSync(), isTrue);
      for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        expect(
          File('android/app/src/main/res/mipmap-$d/ic_launcher_gold.png').existsSync(),
          isTrue,
          reason: 'Missing mipmap-$d/ic_launcher_gold.png',
        );
      }
    });
  });
}
