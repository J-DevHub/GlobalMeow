import 'dart:math' as math;
import '../data/database.dart';
import '../state/app_state.dart';

class SyncSummary {
  final int pushed;
  final int pulled;
  final int cursor;

  const SyncSummary({
    required this.pushed,
    required this.pulled,
    required this.cursor,
  });
}

/// Extensible namespace-based bidirectional sync engine (vocab + settings + optional encrypted TTS keys).
/// Ready for future `reading.*`, `listening.*`, `speaking.*`, `video.*` and multi-language packs.
class SyncEngine {
  static Future<SyncSummary> syncNow(AppState state) async {
    final cloud = state.cloud;
    if (!cloud.isLoggedIn) {
      throw Exception('请先登录账号后再同步');
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final changes = <Map<String, dynamic>>[];

    // 1. Settings
    changes.add({
      'namespace': 'profile.settings',
      'lang_code': 'global',
      'entity_id': 'app_settings',
      'updated_at': nowMs,
      'deleted': false,
      'schema_version': 1,
      'payload': {
        'active_book_id': state.activeBookId,
        'mix_book_ids': state.mixBookIds,
        'accent_id': state.accentId,
        'speech_rate': state.speechRate,
        'daily_new_goal': state.dailyNewGoal,
        'daily_review_cap': state.dailyReviewCap,
        'auto_play_audio': state.autoPlayAudio,
        'prefer_offline_tts': state.preferOfflineTts,
        'google_model': state.googleModel,
        'google_voice': state.googleVoice,
      },
    });

    // 2. Optional encrypted TTS key sync (only if user opted in)
    if (cloud.syncTtsKey && state.hasGoogleKey) {
      changes.add({
        'namespace': 'secrets.tts_keys',
        'lang_code': 'global',
        'entity_id': 'google_cloud_tts',
        'updated_at': nowMs,
        'deleted': false,
        'schema_version': 1,
        'payload': {
          'api_key': state.googleKey,
          'model_id': state.googleModel,
          'voice': state.googleVoice,
          'proxy_url': state.proxyUrl,
        },
      });
    }

    // 3. FSRS cards
    final cards = await state.database.getAllCardsForSync();
    for (final c in cards) {
      final wid = (c['word_id'] ?? '').toString();
      if (wid.isEmpty) continue;
      changes.add({
        'namespace': 'vocab.fsrs_cards',
        'lang_code': 'en',
        'entity_id': wid,
        'updated_at': (c['last_reviewed_at'] as int?) ?? nowMs,
        'deleted': false,
        'schema_version': 1,
        'payload': Map<String, dynamic>.from(c),
      });
    }

    // 4. Daily stats (includes streak_days for leaderboard)
    final streakDays = state.summary?.streakDays ?? 0;
    final stats = await state.database.getAllDailyStatsForSync();
    for (final s in stats) {
      final date = (s['date'] ?? '').toString();
      if (date.isEmpty) continue;
      changes.add({
        'namespace': 'vocab.daily_stats',
        'lang_code': 'en',
        'entity_id': date,
        'updated_at': nowMs,
        'deleted': false,
        'schema_version': 1,
        'payload': {
          'date': date,
          'new_count': s['new_count'] ?? 0,
          'review_count': s['review_count'] ?? 0,
          'correct_count': s['correct_count'] ?? 0,
          'study_seconds': s['study_seconds'] ?? 0,
          'streak_days': streakDays,
        },
      });
    }

    // 5. Today's active session queue (phone half-done -> tablet resume)
    final todayKey = GlobalMeowDatabase.todayKey(DateTime.now());
    if (state.hasPendingSession) {
      changes.add({
        'namespace': 'vocab.active_session',
        'lang_code': 'en',
        'entity_id': todayKey,
        'updated_at': nowMs,
        'deleted': false,
        'schema_version': 1,
        'payload': {
          'date': todayKey,
          'wordbook_id': state.activeBookId,
          'word_ids': state.savedSessionIds,
        },
      });
    }

    // Push in chunks of 500
    int totalPushed = 0;
    int latestCursor = cloud.syncCursor;
    for (var i = 0; i < changes.length; i += 500) {
      final chunk = changes.sublist(i, math.min(i + 500, changes.length));
      final res = await cloud.pushSync(chunk);
      totalPushed += (res['accepted'] as num?)?.toInt() ?? 0;
      final c = (res['cursor'] as num?)?.toInt() ?? latestCursor;
      if (c > latestCursor) latestCursor = c;
    }

    // Pull incremental changes from cursor
    int pulledCount = 0;
    int pullCursor = cloud.syncCursor;
    bool hasMore = true;
    while (hasMore) {
      final res = await cloud.pullSync(pullCursor, limit: 500);
      final list = ((res['changes'] as List?) ?? const []).whereType<Map>();
      for (final raw in list) {
        final ns = (raw['namespace'] ?? '').toString();
        final deleted = raw['deleted'] == true;
        final payload = (raw['payload'] as Map?)?.cast<String, dynamic>() ?? const {};
        if (deleted) continue;

        switch (ns) {
          case 'vocab.fsrs_cards':
            await state.database.applySyncedCard(payload);
            pulledCount++;
            break;
          case 'vocab.daily_stats':
            await state.database.applySyncedDailyStats(payload);
            pulledCount++;
            break;
          case 'vocab.active_session':
            if ((payload['date'] ?? '').toString() == todayKey) {
              final wb = (payload['wordbook_id'] ?? state.activeBookId).toString();
              final ids = ((payload['word_ids'] as List?) ?? const [])
                  .map((e) => e.toString())
                  .toList();
              if (ids.isNotEmpty) {
                await state.saveSessionQueue(wb, ids);
                pulledCount++;
              }
            }
            break;
          case 'secrets.tts_keys':
            if (cloud.syncTtsKey) {
              final apiKey = (payload['api_key'] ?? '').toString();
              if (apiKey.isNotEmpty) {
                await state.setGoogleConfig(
                  key: apiKey,
                  modelId: (payload['model_id'] ?? state.googleModel).toString(),
                  voiceName: (payload['voice'] ?? state.googleVoice).toString(),
                  proxyUrl: (payload['proxy_url'] ?? state.proxyUrl).toString(),
                );
                pulledCount++;
              }
            }
            break;
          case 'profile.settings':
            final accent = payload['accent_id']?.toString();
            if (accent != null && accent.isNotEmpty) await state.setAccent(accent);
            final rate = (payload['speech_rate'] as num?)?.toDouble();
            if (rate != null) await state.setSpeechRate(rate);
            pulledCount++;
            break;
        }
      }
      pullCursor = (res['cursor'] as num?)?.toInt() ?? pullCursor;
      hasMore = res['has_more'] == true;
    }

    await cloud.updateSyncCursor(math.max(latestCursor, pullCursor));
    await state.refresh();
    return SyncSummary(
      pushed: totalPushed,
      pulled: pulledCount,
      cursor: cloud.syncCursor,
    );
  }
}
