import 'dart:math' as math;
import '../data/database.dart';
import '../domain/tts_provider.dart';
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

/// Extensible namespace-based bidirectional sync engine (vocab + settings + encrypted TTS keys).
/// Implements ISSH-grade conflict resolution:
/// - Pull-first with strict pullCursor advancement (never skips concurrent changes)
/// - Progress reset tombstone (prevents deleted/reset progress from resurrecting)
/// - CRDT G-Counter per-device daily_stats merge (no lost counts when studying offline on 2 devices)
/// - Active session deduplication (strips words already reviewed today on any device)
/// - Settings LWW by settings_updated_at (fresh devices never overwrite custom mixed wordbooks)
class SyncEngine {
  static Future<SyncSummary> syncNow(
    AppState state, {
    bool forceFullPush = false,
  }) async {
    final cloud = state.cloud;
    if (!cloud.isLoggedIn) {
      throw Exception('请先登录账号后再同步');
    }

    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final todayKey = GlobalMeowDatabase.todayKey(now);
    final todayStartMs = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;

    // ==================== 1. PULL FIRST ====================
    int pulledCount = 0;
    int pullCursor = cloud.syncCursor;
    bool hasMore = true;
    final allPulled = <Map<String, dynamic>>[];

    while (hasMore) {
      final res = await cloud.pullSync(pullCursor, limit: 500);
      final list = ((res['changes'] as List?) ?? const []).whereType<Map>();
      for (final raw in list) {
        allPulled.add(raw.cast<String, dynamic>());
      }
      pullCursor = (res['cursor'] as num?)?.toInt() ?? pullCursor;
      hasMore = res['has_more'] == true;
    }

    // Pass 1: Process reset tombstones first so older cards/stats in the same batch are ignored.
    int maxRemoteResetAt = 0;
    for (final raw in allPulled) {
      if (raw['deleted'] == true) continue;
      if ((raw['namespace'] ?? '').toString() == 'vocab.reset_tombstone') {
        final payload = (raw['payload'] as Map?)?.cast<String, dynamic>() ?? const {};
        final ts = (payload['reset_at'] as num?)?.toInt() ??
            (raw['updated_at'] as num?)?.toInt() ??
            0;
        if (ts > maxRemoteResetAt) maxRemoteResetAt = ts;
      }
    }
    if (maxRemoteResetAt > state.lastResetAtMs) {
      await state.applyRemoteReset(maxRemoteResetAt);
      pulledCount++;
    }
    final effectiveResetAt = state.lastResetAtMs;

    // Pass 2: Apply cards, CRDT daily_stats, settings, TTS keys, and capture latest session.
    Map<String, dynamic>? latestSettingsPayload;
    int latestSettingsUpdatedAt = 0;

    Map<String, dynamic>? latestSessionPayload;
    int latestSessionUpdatedAt = 0;
    bool cardsPulled = false;
    final touchedLogDates = <String>{};
    final pendingDailyStats = <Map<String, dynamic>>[];

    for (final raw in allPulled) {
      final ns = (raw['namespace'] ?? '').toString();
      final deleted = raw['deleted'] == true;
      final payload =
          (raw['payload'] as Map?)?.cast<String, dynamic>() ?? const {};
      final recUpdatedAt = (raw['updated_at'] as num?)?.toInt() ?? 0;
      if (deleted) continue;

      switch (ns) {
        case 'vocab.fsrs_cards':
          final cardReviewedAt = (payload['last_reviewed_at'] as num?)?.toInt() ?? recUpdatedAt;
          if (effectiveResetAt > 0 && cardReviewedAt <= effectiveResetAt) {
            break;
          }
          await state.database.applySyncedCard(payload);
          cardsPulled = true;
          pulledCount++;
          break;

        case 'vocab.review_logs':
          final reviewedAt = (payload['reviewed_at'] as num?)?.toInt() ?? 0;
          if (reviewedAt <= 0) break;
          if (effectiveResetAt > 0 && reviewedAt <= effectiveResetAt) {
            break;
          }
          await state.database.applySyncedReviewLog(payload);
          final dt = DateTime.fromMillisecondsSinceEpoch(reviewedAt, isUtc: true).toLocal();
          touchedLogDates.add(GlobalMeowDatabase.todayKey(dt));
          pulledCount++;
          break;

        case 'vocab.phrase_progress':
          final ppUpdatedAt = (payload['updated_at'] as num?)?.toInt() ?? recUpdatedAt;
          if (effectiveResetAt > 0 && ppUpdatedAt <= effectiveResetAt) {
            break;
          }
          await state.database.applySyncedPhraseProgress(payload);
          pulledCount++;
          break;

        case 'vocab.daily_stats':
          if (effectiveResetAt > 0 && recUpdatedAt > 0 && recUpdatedAt <= effectiveResetAt) {
            break;
          }
          final date = (payload['date'] ?? '').toString();
          if (date.isEmpty) break;
          pendingDailyStats.add(payload);
          break;

        case 'vocab.active_session':
          if ((payload['date'] ?? '').toString() == todayKey) {
            final ts = (payload['session_updated_at'] as num?)?.toInt() ?? recUpdatedAt;
            if (effectiveResetAt > 0 && ts <= effectiveResetAt) break;
            if (ts >= latestSessionUpdatedAt) {
              latestSessionUpdatedAt = ts;
              latestSessionPayload = payload;
            }
          }
          break;

        case 'secrets.tts_providers':
          final remoteTs =
              (payload['providers_updated_at'] as num?)?.toInt() ?? recUpdatedAt;
          final rawList = (payload['providers'] as List?) ?? const [];
          final parsed = rawList
              .whereType<Map>()
              .map((m) => TtsProviderEntry.fromJson(m.cast<String, dynamic>()))
              .where((e) => e.id.isNotEmpty)
              .toList();
          if (state.ttsProvidersUpdatedAt == 0 ||
              remoteTs > state.ttsProvidersUpdatedAt) {
            await state.applySyncedCustomTtsProviders(
              parsed,
              remoteTs > 0 ? remoteTs : nowMs,
            );
            pulledCount++;
          }
          break;

        case 'secrets.tts_keys':
          final apiKey = (payload['api_key'] ?? '').toString();
          if (apiKey.isNotEmpty) {
            await state.setGoogleConfig(
              key: apiKey,
              modelId: (payload['model_id'] ?? state.googleModel).toString(),
              voiceName: (payload['voice'] ?? state.googleVoice).toString(),
              proxyUrl: (payload['proxy_url'] ?? state.proxyUrl).toString(),
              fromSync: true,
            );
            pulledCount++;
          }
          break;

        case 'profile.settings':
          final remoteTs =
              (payload['settings_updated_at'] as num?)?.toInt() ?? recUpdatedAt;
          if (remoteTs >= latestSettingsUpdatedAt) {
            latestSettingsUpdatedAt = remoteTs;
            latestSettingsPayload = payload;
          }
          pulledCount++;
          break;
      }
    }

    // Apply newest pulled settings if newer than local edits (or untouched locally).
    if (latestSettingsPayload != null &&
        (state.settingsUpdatedAt == 0 ||
            latestSettingsUpdatedAt > state.settingsUpdatedAt)) {
      await state.applySyncedSettings(
        latestSettingsPayload,
        latestSettingsUpdatedAt > 0 ? latestSettingsUpdatedAt : nowMs,
      );
    }

    // Recompute daily_stats deterministically from deduplicated review_logs for exact cross-device parity.
    if (touchedLogDates.isNotEmpty) {
      await state.database.recomputeDailyStatsFromLogs(touchedLogDates);
    }
    // Fall back to legacy CRDT G-Counter stats ONLY for dates that have no review_logs yet.
    for (final payload in pendingDailyStats) {
      final date = (payload['date'] ?? '').toString();
      if (date.isEmpty) continue;
      final hasLogs = touchedLogDates.contains(date) ||
          await state.database.hasReviewLogsForDate(date);
      if (hasLogs) continue;
      final remoteByDevice =
          (payload['by_device'] as Map?)?.cast<String, dynamic>();
      final summed = await state.mergeDeviceDailyStats(date, remoteByDevice);
      final mergedPayload = <String, dynamic>{
        'date': date,
        'new_count': math.max(
          (payload['new_count'] as num?)?.toInt() ?? 0,
          summed['new_count'] ?? 0,
        ),
        'review_count': math.max(
          (payload['review_count'] as num?)?.toInt() ?? 0,
          summed['review_count'] ?? 0,
        ),
        'correct_count': math.max(
          (payload['correct_count'] as num?)?.toInt() ?? 0,
          summed['correct_count'] ?? 0,
        ),
        'study_seconds': math.max(
          (payload['study_seconds'] as num?)?.toInt() ?? 0,
          summed['study_seconds'] ?? 0,
        ),
      };
      await state.database.applySyncedDailyStats(mergedPayload);
      pulledCount++;
    }

    // Smart active_session merge: always strip words already graduated today on any device.
    if (latestSessionPayload != null || (cardsPulled && state.hasPendingSession)) {
      final nowLocal = DateTime.now();
      final endOfTodayMs = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day,
        23,
        59,
        59,
        999,
      ).millisecondsSinceEpoch;
      final reviewedToday = await state.database.getWordIdsReviewedSince(
        todayStartMs,
        graduatedAfterMs: endOfTodayMs,
      );
      if (latestSessionPayload != null &&
          latestSessionUpdatedAt >= state.savedSessionUpdatedAt) {
        final wb = (latestSessionPayload['wordbook_id'] ?? state.activeBookId).toString();
        final rawIds = ((latestSessionPayload['word_ids'] as List?) ?? const [])
            .map((e) => e.toString())
            .where((id) => id.isNotEmpty && !reviewedToday.contains(id))
            .toList();
        await state.saveSessionQueue(
          wb,
          rawIds,
          fromSync: true,
          updatedAtMs: latestSessionUpdatedAt > 0 ? latestSessionUpdatedAt : nowMs,
        );
        pulledCount++;
      } else if (cardsPulled && state.hasPendingSession) {
        final filtered = state.savedSessionIds
            .where((id) => !reviewedToday.contains(id))
            .toList();
        if (filtered.length != state.savedSessionIds.length) {
          await state.saveSessionQueue(
            state.activeBookId,
            filtered,
            fromSync: true,
            updatedAtMs: state.savedSessionUpdatedAt,
          );
        }
      }
    }

    // Advance syncCursor strictly to pullCursor so concurrent writes are never skipped.
    await cloud.updateSyncCursor(pullCursor);

    // ==================== 2. PUSH DIRTY / INITIAL CHANGES ====================
    final isInitialPush = forceFullPush || cloud.lastPushAtMs == 0;
    final changes = <Map<String, dynamic>>[];

    // 2a. Reset tombstone
    if (state.resetDirty || (isInitialPush && state.lastResetAtMs > 0)) {
      changes.add({
        'namespace': 'vocab.reset_tombstone',
        'lang_code': 'en',
        'entity_id': 'progress_reset',
        'updated_at': state.lastResetAtMs,
        'deleted': false,
        'schema_version': 1,
        'payload': {'reset_at': state.lastResetAtMs},
      });
    }

    // 2b. Settings (only push when locally modified, or initial push when user has local edits)
    if (state.settingsDirty || (isInitialPush && state.settingsUpdatedAt > 0)) {
      final ts = state.settingsUpdatedAt > 0 ? state.settingsUpdatedAt : nowMs;
      changes.add({
        'namespace': 'profile.settings',
        'lang_code': 'global',
        'entity_id': 'app_settings',
        'updated_at': ts,
        'deleted': false,
        'schema_version': 1,
        'payload': {
          'settings_updated_at': ts,
          'active_book_id': state.activeBookId,
          'mix_book_ids': state.mixBookIds,
          'accent_id': state.accentId,
          'speech_rate': state.speechRate,
          'daily_new_goal': state.dailyNewGoal,
          'daily_review_cap': state.dailyReviewCap,
          'auto_play_audio': state.autoPlayAudio,
          'prefer_offline_tts': state.preferOfflineTts,
          'use_cloud_tts': state.useCloudTts,
          'google_model': state.googleModel,
          'google_voice': state.googleVoice,
          'accent_voices': state.accentVoices,
        },
      });
    }

    // 2c. Encrypted custom TTS providers list (synced automatically across devices)
    if (state.ttsKeyDirty ||
        (isInitialPush && state.customTtsProviders.isNotEmpty)) {
      final ts =
          state.ttsProvidersUpdatedAt > 0 ? state.ttsProvidersUpdatedAt : nowMs;
      changes.add({
        'namespace': 'secrets.tts_providers',
        'lang_code': 'global',
        'entity_id': 'custom_tts_list',
        'updated_at': ts,
        'deleted': false,
        'schema_version': 1,
        'payload': {
          'providers_updated_at': ts,
          'providers':
              state.customTtsProviders.map((e) => e.toJson()).toList(),
        },
      });
    }

    // 2d. FSRS cards + CRDT daily_stats + active_session
    if (isInitialPush || state.studyDirty) {
      final sinceMs =
          isInitialPush ? 0 : math.max(0, cloud.lastPushAtMs - 5000);
      final cards = await state.database.getCardsModifiedSince(sinceMs);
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

      final logs = await state.database.getReviewLogsModifiedSince(sinceMs);
      for (final log in logs) {
        final wid = (log['word_id'] ?? '').toString();
        final reviewedAt = (log['reviewed_at'] as int?) ?? 0;
        if (wid.isEmpty || reviewedAt <= 0) continue;
        changes.add({
          'namespace': 'vocab.review_logs',
          'lang_code': 'en',
          'entity_id': '${wid}_$reviewedAt',
          'updated_at': reviewedAt,
          'deleted': false,
          'schema_version': 1,
          'payload': {
            'word_id': wid,
            'rating': log['rating'] ?? 3,
            'state_before': log['state_before'] ?? 'review',
            'scheduled_days': log['scheduled_days'] ?? 0,
            'reviewed_at': reviewedAt,
          },
        });
      }

      final phraseRows = await state.database.getPhraseProgressModifiedSince(sinceMs);
      for (final pr in phraseRows) {
        final pid = (pr['phrase_id'] ?? '').toString();
        final updatedAt = (pr['updated_at'] as int?) ?? 0;
        if (pid.isEmpty || updatedAt <= 0) continue;
        changes.add({
          'namespace': 'vocab.phrase_progress',
          'lang_code': 'en',
          'entity_id': pid,
          'updated_at': updatedAt,
          'deleted': false,
          'schema_version': 1,
          'payload': {
            'phrase_id': pid,
            'status': pr['status'] ?? 'learning',
            'attempts': pr['attempts'] ?? 0,
            'correct_count': pr['correct_count'] ?? 0,
            'last_mode': pr['last_mode'] ?? '',
            'updated_at': updatedAt,
          },
        });
      }

      final streakDays = state.summary?.streakDays ?? 0;
      final stats = isInitialPush
          ? await state.database.getAllDailyStatsForSync()
          : await state.database.getDailyStatRowForDate(todayKey);
      for (final s in stats) {
        final date = (s['date'] ?? '').toString();
        if (date.isEmpty) continue;
        final byDevice = await state.loadDeviceDailyStats(date);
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
            if (byDevice.isNotEmpty) 'by_device': byDevice,
          },
        });
      }

      if (state.hasPendingSession) {
        changes.add({
          'namespace': 'vocab.active_session',
          'lang_code': 'en',
          'entity_id': todayKey,
          'updated_at': state.savedSessionUpdatedAt > 0
              ? state.savedSessionUpdatedAt
              : nowMs,
          'deleted': false,
          'schema_version': 1,
          'payload': {
            'date': todayKey,
            'session_updated_at': state.savedSessionUpdatedAt > 0
                ? state.savedSessionUpdatedAt
                : nowMs,
            'wordbook_id': state.activeBookId,
            'word_ids': state.savedSessionIds,
          },
        });
      }
    }

    int totalPushed = 0;
    if (changes.isNotEmpty) {
      for (var i = 0; i < changes.length; i += 500) {
        final chunk = changes.sublist(i, math.min(i + 500, changes.length));
        final res = await cloud.pushSync(chunk);
        totalPushed += (res['accepted'] as num?)?.toInt() ?? 0;
      }
      await cloud.updateLastPushAt(nowMs);
      await state.markSyncedAfterPush();
    } else if (isInitialPush) {
      await cloud.updateLastPushAt(nowMs);
    }

    if (pulledCount > 0) {
      await state.refresh();
    } else {
      state.notifyCloudChanged();
    }

    return SyncSummary(
      pushed: totalPushed,
      pulled: pulledCount,
      cursor: cloud.syncCursor,
    );
  }
}
