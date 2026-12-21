import 'dart:math' as math;
import 'models.dart';

/// Ratings matching FSRS / Anki convention.
enum FsrsRating {
  again(1),
  hard(2),
  good(3),
  easy(4);

  final int value;
  const FsrsRating(this.value);
}

class FsrsScheduleResult {
  final FsrsCard card;
  final Duration interval;
  final String label;

  const FsrsScheduleResult({
    required this.card,
    required this.interval,
    required this.label,
  });
}

/// Pure-Dart implementation of FSRS v4.5 spaced repetition scheduler.
/// Tracks Stability (S), Difficulty (D), and Retrievability (R) per word.
class FsrsEngine {
  static const List<double> _w = [
    0.4872, 1.4003, 3.7145, 13.8206,
    5.1618, 1.2298, 0.8975, 0.031,
    1.6474, 0.1367, 1.0461, 2.1072,
    0.0793, 0.3246, 1.587, 0.2272,
    2.8755,
  ];

  static const double _factor = 19.0 / 81.0;
  static const double _decay = -0.5;

  final double requestRetention;
  final int maximumIntervalDays;

  const FsrsEngine({
    this.requestRetention = 0.9,
    this.maximumIntervalDays = 365,
  });

  double _initStability(int rating) {
    return math.max(_w[rating - 1], 0.1);
  }

  double _initDifficulty(int rating) {
    return (_w[4] - _w[5] * (rating - 3)).clamp(1.0, 10.0);
  }

  double _nextDifficulty(double d, int rating) {
    final nextD = d - _w[6] * (rating - 3);
    final meanReverted = _w[7] * _initDifficulty(3) + (1 - _w[7]) * nextD;
    return meanReverted.clamp(1.0, 10.0);
  }

  double retrievability(double elapsedDays, double stability) {
    if (stability <= 0) return 0;
    return math.pow(1 + _factor * elapsedDays / stability, _decay).toDouble();
  }

  int _nextIntervalDays(double stability) {
    final raw = (stability / _factor) *
        (math.pow(requestRetention, 1.0 / _decay) - 1.0);
    return raw.round().clamp(1, maximumIntervalDays);
  }

  double _nextRecallStability(
    double d,
    double s,
    double r,
    FsrsRating rating,
  ) {
    final hardPenalty = rating == FsrsRating.hard ? _w[15] : 1.0;
    final easyBonus = rating == FsrsRating.easy ? _w[16] : 1.0;
    final growth = math.exp(_w[8]) *
        (11 - d) *
        math.pow(s, -_w[9]) *
        (math.exp((1 - r) * _w[10]) - 1) *
        hardPenalty *
        easyBonus;
    return (s * (1 + growth)).clamp(0.1, maximumIntervalDays.toDouble());
  }

  double _nextForgetStability(double d, double s, double r) {
    return (_w[11] *
            math.pow(d, -_w[12]) *
            (math.pow(s + 1, _w[13]) - 1) *
            math.exp((1 - r) * _w[14]))
        .clamp(0.1, s);
  }

  FsrsScheduleResult review(
    FsrsCard card,
    FsrsRating rating, {
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    final elapsed = card.lastReviewedAt == null
        ? 0
        : math.max(0, ts.difference(card.lastReviewedAt!).inDays);

    double s;
    double d;
    FsrsState nextState;
    int scheduledDays = 0;
    Duration interval;
    int lapses = card.lapses;

    if (card.state == FsrsState.newCard || card.reps == 0) {
      s = _initStability(rating.value);
      d = _initDifficulty(rating.value);
      switch (rating) {
        case FsrsRating.again:
          nextState = FsrsState.learning;
          interval = const Duration(minutes: 1);
          lapses += 1;
          break;
        case FsrsRating.hard:
          nextState = FsrsState.learning;
          interval = const Duration(minutes: 10);
          break;
        case FsrsRating.good:
          nextState = FsrsState.review;
          scheduledDays = _nextIntervalDays(s);
          interval = Duration(days: scheduledDays);
          break;
        case FsrsRating.easy:
          nextState = FsrsState.review;
          scheduledDays = math.max(4, _nextIntervalDays(s));
          interval = Duration(days: scheduledDays);
          break;
      }
    } else if (card.state == FsrsState.learning || card.state == FsrsState.relearning) {
      final r = retrievability(elapsed.toDouble(), card.stability);
      d = _nextDifficulty(card.difficulty, rating.value);
      if (rating == FsrsRating.again) {
        s = _nextForgetStability(d, card.stability, r);
        nextState = FsrsState.relearning;
        interval = const Duration(minutes: 5);
        lapses += 1;
      } else if (rating == FsrsRating.hard) {
        s = card.stability;
        nextState = FsrsState.learning;
        interval = const Duration(minutes: 15);
      } else if (rating == FsrsRating.good) {
        s = _nextRecallStability(d, card.stability, r, rating);
        nextState = FsrsState.review;
        scheduledDays = _nextIntervalDays(s);
        interval = Duration(days: scheduledDays);
      } else {
        s = _nextRecallStability(d, card.stability, r, rating);
        nextState = FsrsState.review;
        scheduledDays = math.max(4, _nextIntervalDays(s));
        interval = Duration(days: scheduledDays);
      }
    } else {
      final r = retrievability(elapsed.toDouble(), card.stability);
      d = _nextDifficulty(card.difficulty, rating.value);
      if (rating == FsrsRating.again) {
        s = _nextForgetStability(d, card.stability, r);
        nextState = FsrsState.relearning;
        interval = const Duration(minutes: 10);
        lapses += 1;
      } else {
        s = _nextRecallStability(d, card.stability, r, rating);
        nextState = FsrsState.review;
        scheduledDays = _nextIntervalDays(s);
        interval = Duration(days: scheduledDays);
      }
    }

    final updated = FsrsCard(
      wordId: card.wordId,
      stability: s,
      difficulty: d,
      elapsedDays: elapsed,
      scheduledDays: scheduledDays,
      reps: card.reps + 1,
      lapses: lapses,
      state: nextState,
      dueAt: ts.add(interval),
      lastReviewedAt: ts,
    );

    return FsrsScheduleResult(
      card: updated,
      interval: interval,
      label: formatInterval(interval),
    );
  }

  Map<FsrsRating, String> previewLabels(FsrsCard card, {DateTime? now}) {
    return {
      for (final rating in FsrsRating.values)
        rating: review(card, rating, now: now).label,
    };
  }

  static String formatInterval(Duration duration) {
    if (duration.inDays >= 30) {
      final months = duration.inDays / 30.0;
      return months >= 12
          ? '${(months / 12).toStringAsFixed(1)}年'
          : '${months.round()}个月';
    }
    if (duration.inDays >= 1) return '${duration.inDays}天';
    if (duration.inHours >= 1) return '${duration.inHours}小时';
    return '${math.max(1, duration.inMinutes)}分钟';
  }
}
