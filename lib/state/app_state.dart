import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/database.dart';
import '../domain/fsrs.dart';
import '../domain/models.dart';
import '../domain/tts_provider.dart';
import '../services/audio_service.dart';
import '../services/cloud_service.dart';
import '../services/google_tts_service.dart';
import '../services/launcher_icon_service.dart';
import '../services/sync_engine.dart';

class AppState extends ChangeNotifier {
  final GlobalMeowDatabase database = GlobalMeowDatabase();
  final AudioService audio = AudioService();
  final CloudService cloud = CloudService();
  final FsrsEngine fsrs = const FsrsEngine();

  bool _ready = false;
  bool get ready => _ready;

  String _activeBookId = GlobalMeowDatabase.allMixBookId;
  String get activeBookId => _activeBookId;

  String _accentId = AccentOption.defaultAccentId;
  String get accentId => _accentId;

  double _speechRate = 0.48;
  double get speechRate => _speechRate;

  int _dailyNewGoal = 20;
  int get dailyNewGoal => _dailyNewGoal;

  int _dailyReviewCap = 60;
  int get dailyReviewCap => _dailyReviewCap;

  bool _autoPlayAudio = true;
  bool get autoPlayAudio => _autoPlayAudio;

  bool _preferOfflineTts = false;
  bool get preferOfflineTts => _preferOfflineTts;

  bool _useCloudTts = false;
  bool get useCloudTts => cloud.isVip && _useCloudTts;

  List<TtsProviderEntry> _customTtsProviders = const [];
  List<TtsProviderEntry> get customTtsProviders => _customTtsProviders;

  int _ttsProvidersUpdatedAt = 0;
  int get ttsProvidersUpdatedAt => _ttsProvidersUpdatedAt;

  String _googleKey = '';
  String get googleKey => _googleKey;

  String _googleModel = GoogleTtsModelOption.defaultModel;
  String get googleModel => _googleModel;

  String _googleVoice = '';
  String get googleVoice => _googleVoice;

  Map<String, String> _accentVoices = const {};
  Map<String, String> get accentVoices => _accentVoices;

  String voiceForAccent(String accentId) {
    final saved = _accentVoices[accentId];
    if (saved != null && saved.trim().isNotEmpty) {
      return GoogleTtsService.resolveVoice(accentId, _googleModel, saved);
    }
    return GoogleTtsService.resolveVoice(accentId, _googleModel, _googleVoice);
  }

  String _proxyUrl = '';
  String get proxyUrl => _proxyUrl;

  bool get hasGoogleKey =>
      _googleKey.trim().isNotEmpty ||
      _customTtsProviders.any((p) => p.enabled && p.apiKey.trim().isNotEmpty);

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  List<Wordbook> _wordbooks = const [];
  List<Wordbook> get wordbooks => _wordbooks;

  StudySummary? _summary;
  StudySummary? get summary => _summary;

  static const int medalTargetDays = 14;
  static const Duration _heartbeatInterval = Duration(seconds: 20);
  static const Duration _debounceSyncDelay = Duration(milliseconds: 1500);

  bool get hasStreakMedal => (_summary?.streakDays ?? 0) >= medalTargetDays;

  List<String> _mixBookIds = const []; // empty = all wordbooks
  List<String> get mixBookIds => _mixBookIds;

  // Automatic heartbeat & incremental sync state
  int _settingsUpdatedAt = 0;
  int get settingsUpdatedAt => _settingsUpdatedAt;

  bool _settingsDirty = false;
  bool get settingsDirty => _settingsDirty;

  bool _studyDirty = false;
  bool get studyDirty => _studyDirty;

  bool _ttsKeyDirty = false;
  bool get ttsKeyDirty => _ttsKeyDirty;

  int _lastResetAtMs = 0;
  int get lastResetAtMs => _lastResetAtMs;

  bool _resetDirty = false;
  bool get resetDirty => _resetDirty;

  bool _syncInFlight = false;
  bool get isSyncing => _syncInFlight;
  bool _syncQueued = false;
  Timer? _heartbeatTimer;
  Timer? _debounceSyncTimer;

  Wordbook? get activeWordbook {
    if (_wordbooks.isEmpty) return null;
    return _wordbooks.firstWhere(
      (b) => b.id == _activeBookId,
      orElse: () => _wordbooks.first,
    );
  }

  String _activePhraseBookId = GlobalMeowDatabase.phraseMixBookId;
  String get activePhraseBookId => _activePhraseBookId;

  List<String> _phraseMixBookIds = const []; // empty = all phrasebooks
  List<String> get phraseMixBookIds => _phraseMixBookIds;

  List<Wordbook> _phrasebooks = const [];
  List<Wordbook> get phrasebooks => _phrasebooks;

  Map<String, int> _phraseSummary = const {'total': 0, 'learned': 0, 'mastered': 0};
  Map<String, int> get phraseSummary => _phraseSummary;

  Wordbook? get activePhraseBook {
    if (_phrasebooks.isEmpty) return null;
    return _phrasebooks.firstWhere(
      (b) => b.id == _activePhraseBookId,
      orElse: () => _phrasebooks.first,
    );
  }

  AccentOption get activeAccent => AccentOption.byId(_accentId);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _activeBookId = prefs.getString('active_book_id') ?? GlobalMeowDatabase.allMixBookId;
    _mixBookIds = prefs.getStringList('mix_book_ids') ?? const [];
    _activePhraseBookId =
        prefs.getString('active_phrase_book_id') ?? GlobalMeowDatabase.phraseMixBookId;
    _phraseMixBookIds = prefs.getStringList('phrase_mix_book_ids') ?? const [];
    _accentId = prefs.getString('accent_id') ?? AccentOption.defaultAccentId;
    _speechRate = prefs.getDouble('speech_rate') ?? 0.48;
    _dailyNewGoal = prefs.getInt('daily_new_goal') ?? 20;
    _dailyReviewCap = prefs.getInt('daily_review_cap') ?? 60;
    _autoPlayAudio = prefs.getBool('auto_play_audio') ?? true;
    _preferOfflineTts = prefs.getBool('prefer_offline_tts') ?? false;
    _googleKey = prefs.getString('gcloud_tts_key') ?? '';
    _googleModel = prefs.getString('gcloud_tts_model') ?? GoogleTtsModelOption.defaultModel;
    _googleVoice = prefs.getString('gcloud_tts_voice') ?? '';
    final rawAccentVoices = prefs.getString('gcloud_tts_accent_voices_json') ?? '';
    if (rawAccentVoices.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawAccentVoices);
        if (decoded is Map) {
          _accentVoices = decoded.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          );
        }
      } catch (_) {}
    }
    if (_accentVoices.isEmpty && _googleVoice.isNotEmpty) {
      _accentVoices = {_accentId: _googleVoice};
    }
    if (_accentVoices.containsKey(_accentId)) {
      _googleVoice = _accentVoices[_accentId]!;
    }
    _proxyUrl = prefs.getString('gcloud_tts_proxy') ?? '';
    _settingsUpdatedAt = prefs.getInt('settings_updated_at') ?? 0;
    _settingsDirty = prefs.getBool('settings_dirty') ?? false;
    _lastResetAtMs = prefs.getInt('last_reset_at_ms') ?? 0;
    _resetDirty = prefs.getBool('reset_dirty') ?? false;
    _ttsProvidersUpdatedAt = prefs.getInt('tts_providers_updated_at') ?? 0;

    final rawProviders = prefs.getString('custom_tts_providers_json') ?? '';
    _customTtsProviders = TtsProviderEntry.decodeList(rawProviders);
    // Seamlessly migrate legacy single Google TTS Key into the custom providers list
    if (_customTtsProviders.isEmpty && _googleKey.trim().isNotEmpty) {
      _customTtsProviders = [
        TtsProviderEntry(
          id: 'tts_legacy_google',
          name: 'Google Cloud TTS',
          provider: 'google',
          enabled: true,
          apiKey: _googleKey.trim(),
          model: _googleModel,
          voice: _googleVoice,
        ),
      ];
      await prefs.setString(
        'custom_tts_providers_json',
        TtsProviderEntry.encodeList(_customTtsProviders),
      );
    }

    final tm = prefs.getString('theme_mode') ?? 'system';
    _themeMode = tm == 'dark'
        ? ThemeMode.dark
        : tm == 'light'
            ? ThemeMode.light
            : ThemeMode.system;

    await cloud.init();
    _useCloudTts = prefs.getBool('use_cloud_tts') ?? cloud.isVip;

    audio.cloudSynthesizer = ({
      required String text,
      required String accentId,
      required double speechRate,
      String voice = '',
    }) async {
      if (!cloud.isVip) return null;
      return cloud.synthesizeCloudTts(
        text: text,
        accentId: accentId,
        speechRate: speechRate,
        voice: voice,
      );
    };

    await audio.init(
      accentId: _accentId,
      speechRate: _speechRate,
      preferOfflineTts: _preferOfflineTts,
      useCloudTts: useCloudTts,
      customProviders: _customTtsProviders,
      googleKey: _googleKey,
      googleModel: _googleModel,
      googleVoice: _googleVoice,
      accentVoices: _accentVoices,
      proxyUrl: _proxyUrl,
    );
    await _loadSavedSessionFromPrefs();
    await refresh();
    _ready = true;
    notifyListeners();

    if (cloud.isLoggedIn) {
      cloud.fetchMe().then((_) {
        audio.setUseCloudTts(useCloudTts);
        notifyListeners();
      }).catchError((_) {});
      startSyncHeartbeat();
      triggerSync(immediate: true);
    }
  }

  @override
  void dispose() {
    stopSyncHeartbeat();
    super.dispose();
  }

  bool _accountRefreshInFlight = false;

  /// Silently pulls the latest account profile, 8-digit publicId, and Diamond
  /// membership status from the server, notifying UI only when something changed.
  Future<void> refreshAccountStatus() async {
    if (!cloud.isLoggedIn || _accountRefreshInFlight) return;
    _accountRefreshInFlight = true;
    final prevUser = cloud.user;
    try {
      final nextUser = await cloud.fetchMe();
      final changed = prevUser == null ||
          prevUser.publicId != nextUser.publicId ||
          prevUser.nickname != nextUser.nickname ||
          prevUser.bio != nextUser.bio ||
          prevUser.avatarUrl != nextUser.avatarUrl ||
          prevUser.role != nextUser.role ||
          prevUser.subscription.isVip != nextUser.subscription.isVip ||
          prevUser.subscription.status != nextUser.subscription.status ||
          prevUser.subscription.planCode != nextUser.subscription.planCode ||
          prevUser.subscription.expiresAtMs != nextUser.subscription.expiresAtMs;
      if (changed) {
        audio.setUseCloudTts(useCloudTts);
        notifyListeners();
      }
    } catch (_) {
      // Silent retry on next heartbeat/resume.
    } finally {
      _accountRefreshInFlight = false;
    }
  }

  void startSyncHeartbeat() {
    _heartbeatTimer?.cancel();
    if (!cloud.isLoggedIn) return;
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (cloud.isLoggedIn) {
        unawaited(refreshAccountStatus());
        triggerSync(immediate: true);
      } else {
        stopSyncHeartbeat();
      }
    });
  }

  void stopSyncHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _debounceSyncTimer?.cancel();
    _debounceSyncTimer = null;
  }

  /// Called after login, register, or logout to manage automatic sync lifecycle.
  void onAuthChanged() {
    audio.setUseCloudTts(useCloudTts);
    if (cloud.isLoggedIn) {
      startSyncHeartbeat();
      triggerSync(immediate: true, forceFullPush: cloud.lastPushAtMs == 0);
    } else {
      stopSyncHeartbeat();
    }
    notifyListeners();
  }

  /// Schedules a seamless background sync. Debounced by default so rapid word
  /// reviews or setting adjustments batch cleanly into a single network roundtrip.
  void triggerSync({bool immediate = false, bool forceFullPush = false}) {
    if (!cloud.isLoggedIn) return;
    if (immediate) {
      _debounceSyncTimer?.cancel();
      _debounceSyncTimer = null;
      unawaited(_runBackgroundSync(forceFullPush: forceFullPush));
      return;
    }
    _debounceSyncTimer?.cancel();
    _debounceSyncTimer = Timer(_debounceSyncDelay, () {
      unawaited(_runBackgroundSync(forceFullPush: forceFullPush));
    });
  }

  Future<void> _runBackgroundSync({bool forceFullPush = false}) async {
    if (!cloud.isLoggedIn) return;
    if (_syncInFlight) {
      _syncQueued = true;
      return;
    }
    _syncInFlight = true;
    try {
      await SyncEngine.syncNow(this, forceFullPush: forceFullPush);
    } catch (_) {
      // Silent failure on background heartbeat; next tick will retry seamlessly.
    } finally {
      _syncInFlight = false;
      if (_syncQueued) {
        _syncQueued = false;
        if (cloud.isLoggedIn) {
          unawaited(_runBackgroundSync());
        }
      }
    }
  }

  Future<void> _markSettingsDirty() async {
    _settingsUpdatedAt = DateTime.now().millisecondsSinceEpoch;
    _settingsDirty = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('settings_updated_at', _settingsUpdatedAt);
    await prefs.setBool('settings_dirty', true);
    triggerSync();
  }

  Future<void> markSyncedAfterPush() async {
    _settingsDirty = false;
    _studyDirty = false;
    _ttsKeyDirty = false;
    _resetDirty = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_dirty', false);
    await prefs.setBool('reset_dirty', false);
  }

  static const String _deviceStatsPrefix = 'daily_stats_devices_';

  Future<Map<String, Map<String, int>>> loadDeviceDailyStats(String date) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_deviceStatsPrefix$date');
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, Map<String, int>>{};
      decoded.forEach((devId, val) {
        if (val is Map) {
          out[devId.toString()] = {
            'new_count': (val['new_count'] as num?)?.toInt() ?? 0,
            'review_count': (val['review_count'] as num?)?.toInt() ?? 0,
            'correct_count': (val['correct_count'] as num?)?.toInt() ?? 0,
            'study_seconds': (val['study_seconds'] as num?)?.toInt() ?? 0,
          };
        }
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveDeviceDailyStats(
    String date,
    Map<String, Map<String, int>> byDevice,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_deviceStatsPrefix$date', jsonEncode(byDevice));
  }

  Future<void> _clearAllDeviceDailyStats() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith(_deviceStatsPrefix)).toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }

  Future<void> _recordLocalDeviceDailyDelta({
    required String date,
    required bool isNew,
    required bool isCorrect,
  }) async {
    final devId = cloud.deviceId.isNotEmpty ? cloud.deviceId : 'local';
    final byDevice = await loadDeviceDailyStats(date);
    final cur = byDevice[devId] ??
        {'new_count': 0, 'review_count': 0, 'correct_count': 0, 'study_seconds': 0};
    cur['new_count'] = (cur['new_count'] ?? 0) + (isNew ? 1 : 0);
    cur['review_count'] = (cur['review_count'] ?? 0) + (isNew ? 0 : 1);
    cur['correct_count'] = (cur['correct_count'] ?? 0) + (isCorrect ? 1 : 0);
    cur['study_seconds'] = (cur['study_seconds'] ?? 0) + 8;
    byDevice[devId] = cur;
    await _saveDeviceDailyStats(date, byDevice);
  }

  /// Conflict-free CRDT-style G-Counter merge across devices for a single day's stats.
  /// Each device tracks its own monotonically increasing counters; total is the sum across devices.
  Future<Map<String, int>> mergeDeviceDailyStats(
    String date,
    Map<String, dynamic>? remoteByDevice,
  ) async {
    final merged = await loadDeviceDailyStats(date);
    if (remoteByDevice != null) {
      remoteByDevice.forEach((devId, rawVal) {
        if (rawVal is! Map) return;
        final id = devId.toString();
        final cur = merged[id] ??
            {'new_count': 0, 'review_count': 0, 'correct_count': 0, 'study_seconds': 0};
        for (final field in const [
          'new_count',
          'review_count',
          'correct_count',
          'study_seconds',
        ]) {
          final remoteNum = (rawVal[field] as num?)?.toInt() ?? 0;
          cur[field] = math.max(cur[field] ?? 0, remoteNum);
        }
        merged[id] = cur;
      });
      await _saveDeviceDailyStats(date, merged);
    }

    int sumNew = 0;
    int sumReview = 0;
    int sumCorrect = 0;
    int sumSeconds = 0;
    for (final entry in merged.values) {
      sumNew += entry['new_count'] ?? 0;
      sumReview += entry['review_count'] ?? 0;
      sumCorrect += entry['correct_count'] ?? 0;
      sumSeconds += entry['study_seconds'] ?? 0;
    }
    return {
      'new_count': sumNew,
      'review_count': sumReview,
      'correct_count': sumCorrect,
      'study_seconds': sumSeconds,
    };
  }

  Future<void> applyRemoteReset(int resetAtMs) async {
    await database.resetProgress();
    await clearSavedSession();
    await _clearAllDeviceDailyStats();
    _lastResetAtMs = resetAtMs;
    _resetDirty = false;
    _studyDirty = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_reset_at_ms', _lastResetAtMs);
    await prefs.setBool('reset_dirty', false);
  }

  /// Applies pulled remote settings without marking local settings dirty.
  Future<void> applySyncedSettings(
    Map<String, dynamic> payload,
    int remoteUpdatedAt,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    final bookId = payload['active_book_id']?.toString();
    if (bookId != null && bookId.isNotEmpty) {
      _activeBookId = bookId;
      await prefs.setString('active_book_id', _activeBookId);
    }

    if (payload.containsKey('mix_book_ids') && payload['mix_book_ids'] is List) {
      final rawIds = (payload['mix_book_ids'] as List)
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      final nonVirtual =
          _wordbooks.where((b) => !b.isVirtual).map((b) => b.id).toSet();
      if (nonVirtual.isNotEmpty) {
        final cleaned = rawIds.where(nonVirtual.contains).toSet().toList();
        _mixBookIds = (cleaned.length >= nonVirtual.length) ? const [] : cleaned;
      } else {
        _mixBookIds = rawIds;
      }
      await prefs.setStringList('mix_book_ids', _mixBookIds);
    }

    final accent = payload['accent_id']?.toString();
    if (accent != null && accent.isNotEmpty) {
      _accentId = accent;
      await audio.setAccent(accent);
      await prefs.setString('accent_id', accent);
    }

    final rate = (payload['speech_rate'] as num?)?.toDouble();
    if (rate != null) {
      _speechRate = rate.clamp(0.32, 0.72);
      await audio.setSpeechRate(_speechRate);
      await prefs.setDouble('speech_rate', _speechRate);
    }

    final newGoal = (payload['daily_new_goal'] as num?)?.toInt();
    if (newGoal != null) {
      _dailyNewGoal = newGoal.clamp(5, 200);
      await prefs.setInt('daily_new_goal', _dailyNewGoal);
    }

    final reviewCap = (payload['daily_review_cap'] as num?)?.toInt();
    if (reviewCap != null) {
      _dailyReviewCap = reviewCap.clamp(10, 500);
      await prefs.setInt('daily_review_cap', _dailyReviewCap);
    }

    if (payload['auto_play_audio'] is bool) {
      _autoPlayAudio = payload['auto_play_audio'] as bool;
      await prefs.setBool('auto_play_audio', _autoPlayAudio);
    }

    if (payload['prefer_offline_tts'] is bool) {
      _preferOfflineTts = payload['prefer_offline_tts'] as bool;
      await audio.setPreferOfflineTts(_preferOfflineTts);
      await prefs.setBool('prefer_offline_tts', _preferOfflineTts);
    }

    if (payload['use_cloud_tts'] is bool) {
      _useCloudTts = payload['use_cloud_tts'] as bool;
      await prefs.setBool('use_cloud_tts', _useCloudTts);
      audio.setUseCloudTts(useCloudTts);
    }

    final gModel = payload['google_model']?.toString();
    if (gModel != null && gModel.isNotEmpty) {
      _googleModel = gModel;
      await prefs.setString('gcloud_tts_model', _googleModel);
    }

    final rawVoices = payload['accent_voices'];
    if (rawVoices is Map) {
      _accentVoices = rawVoices.map(
        (k, v) => MapEntry(k.toString(), v.toString()),
      );
      await prefs.setString(
        'gcloud_tts_accent_voices_json',
        jsonEncode(_accentVoices),
      );
    }

    final gVoice = payload['google_voice']?.toString();
    if (gVoice != null) {
      _googleVoice = _accentVoices[_accentId] ?? gVoice;
      await prefs.setString('gcloud_tts_voice', _googleVoice);
    }

    audio.setGoogleConfig(
      key: _googleKey,
      modelId: _googleModel,
      voiceName: _googleVoice,
      accentVoices: _accentVoices,
      proxyUrl: _proxyUrl,
    );

    _settingsUpdatedAt = remoteUpdatedAt;
    _settingsDirty = false;
    await prefs.setInt('settings_updated_at', _settingsUpdatedAt);
    await prefs.setBool('settings_dirty', false);
  }

  Future<void> setUseCloudTts(bool value) async {
    if (value && !cloud.isVip) return;
    _useCloudTts = value;
    audio.setUseCloudTts(useCloudTts);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('use_cloud_tts', _useCloudTts);
    notifyListeners();
    await _markSettingsDirty();
  }

  Future<void> saveCustomTtsProviders(List<TtsProviderEntry> providers) async {
    _customTtsProviders = List.of(providers);
    _ttsProvidersUpdatedAt = DateTime.now().millisecondsSinceEpoch;
    _ttsKeyDirty = true;
    audio.setCustomProviders(_customTtsProviders);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'custom_tts_providers_json',
      TtsProviderEntry.encodeList(_customTtsProviders),
    );
    await prefs.setInt('tts_providers_updated_at', _ttsProvidersUpdatedAt);
    notifyListeners();
    triggerSync();
  }

  Future<void> applySyncedCustomTtsProviders(
    List<TtsProviderEntry> providers,
    int remoteUpdatedAt,
  ) async {
    _customTtsProviders = List.of(providers);
    _ttsProvidersUpdatedAt = remoteUpdatedAt;
    _ttsKeyDirty = false;
    audio.setCustomProviders(_customTtsProviders);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'custom_tts_providers_json',
      TtsProviderEntry.encodeList(_customTtsProviders),
    );
    await prefs.setInt('tts_providers_updated_at', _ttsProvidersUpdatedAt);
    notifyListeners();
  }

  Future<void> setProxyUrl(String proxyUrl) async {
    _proxyUrl = proxyUrl.trim();
    audio.setProxyUrl(_proxyUrl);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gcloud_tts_proxy', _proxyUrl);
    notifyListeners();
  }

  Future<void> refresh() async {
    _wordbooks = await database.getWordbooks(mixBookIds: _mixBookIds);
    _summary = await database.getSummary(
      dailyGoal: _dailyNewGoal,
      wordbookId: _activeBookId,
      mixBookIds: _mixBookIds,
    );
    _phrasebooks = await database.getPhrasebooks(mixBookIds: _phraseMixBookIds);
    _phraseSummary = await database.getPhraseSummary(
      phraseBookId: _activePhraseBookId,
      mixBookIds: _phraseMixBookIds,
    );
    await LauncherIconService.syncGoldIcon(hasStreakMedal);
    notifyListeners();
  }

  Future<void> setPhraseMixBookIds(List<String> ids) async {
    final nonVirtual = _phrasebooks.where((b) => !b.isVirtual).map((b) => b.id).toSet();
    final cleaned = ids.where(nonVirtual.contains).toSet().toList();
    _phraseMixBookIds = (nonVirtual.isNotEmpty && cleaned.length >= nonVirtual.length)
        ? const []
        : cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('phrase_mix_book_ids', _phraseMixBookIds);
    await refresh();
  }

  Future<void> setActivePhraseBook(String bookId) async {
    _activePhraseBookId = bookId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_phrase_book_id', bookId);
    _phraseSummary = await database.getPhraseSummary(
      phraseBookId: _activePhraseBookId,
      mixBookIds: _phraseMixBookIds,
    );
    notifyListeners();
  }

  Future<void> recordPhraseResult({
    required String phraseId,
    required String mode,
    required bool passed,
  }) async {
    await database.recordPhraseResult(
      phraseId: phraseId,
      mode: mode,
      passed: passed,
    );
    _phrasebooks = await database.getPhrasebooks(mixBookIds: _phraseMixBookIds);
    _phraseSummary = await database.getPhraseSummary(
      phraseBookId: _activePhraseBookId,
      mixBookIds: _phraseMixBookIds,
    );
    _studyDirty = true;
    notifyListeners();
    triggerSync();
  }

  Future<void> setMixBookIds(List<String> ids) async {
    final nonVirtual = _wordbooks.where((b) => !b.isVirtual).map((b) => b.id).toSet();
    final cleaned = ids.where(nonVirtual.contains).toSet().toList();
    // Store empty list when user selects all books so future new wordbooks are included too.
    _mixBookIds = (nonVirtual.isNotEmpty && cleaned.length >= nonVirtual.length)
        ? const []
        : cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('mix_book_ids', _mixBookIds);
    await clearSavedSession();
    await refresh();
    await _markSettingsDirty();
  }

  Future<void> setActiveBook(String bookId) async {
    _activeBookId = bookId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_book_id', bookId);
    await refresh();
    await _markSettingsDirty();
  }

  Future<void> setAccent(String accentId) async {
    _accentId = accentId;
    // Restore the user's saved voice for this accent (do not reset to default).
    _googleVoice = _accentVoices[accentId] ?? '';
    await audio.setAccent(accentId);
    audio.setGoogleConfig(
      key: _googleKey,
      modelId: _googleModel,
      voiceName: _googleVoice,
      accentVoices: _accentVoices,
      proxyUrl: _proxyUrl,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accent_id', accentId);
    await prefs.setString('gcloud_tts_voice', _googleVoice);
    notifyListeners();
    await _markSettingsDirty();
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.32, 0.72);
    await audio.setSpeechRate(_speechRate);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('speech_rate', _speechRate);
    notifyListeners();
    await _markSettingsDirty();
  }

  Future<void> setGoals({required int dailyNew, required int dailyReviewCap}) async {
    _dailyNewGoal = dailyNew.clamp(5, 200);
    _dailyReviewCap = dailyReviewCap.clamp(10, 500);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('daily_new_goal', _dailyNewGoal);
    await prefs.setInt('daily_review_cap', _dailyReviewCap);
    _summary = await database.getSummary(
      dailyGoal: _dailyNewGoal,
      wordbookId: _activeBookId,
      mixBookIds: _mixBookIds,
    );
    await _reconcileSessionWithGoals();
    await LauncherIconService.syncGoldIcon(hasStreakMedal);
    notifyListeners();
    await _markSettingsDirty();
  }

  Future<List<WordEntry>> _reconcileSessionWithGoals({String? bookId}) async {
    await _loadSavedSessionFromPrefs();
    final targetBookId = bookId ?? _activeBookId;
    final today = _todaySessionDate();
    final targetKey = _sessionBookKey(targetBookId);
    if (_savedSessionDate != today ||
        _savedSessionBookKey != targetKey ||
        _savedSessionIds.isEmpty) {
      return const [];
    }

    final todayStats = await database.getTodayStats();
    final targetNewRemaining =
        (_dailyNewGoal - todayStats.newCount).clamp(0, _dailyNewGoal);
    final targetReviewRemaining =
        (_dailyReviewCap - todayStats.reviewCount).clamp(0, _dailyReviewCap);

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

    final currentWords = await database.getWordsByIds(_savedSessionIds);
    final startedAsNewToday = await database.getWordIdsStartedAsNewToday();
    final keptReviews = <WordEntry>[];
    final keptNews = <WordEntry>[];
    for (final w in currentWords) {
      if (w.card != null && w.card!.dueAt.millisecondsSinceEpoch > endOfTodayMs) {
        // Drop words that already graduated past today
        continue;
      }
      final isNewWordToday = w.card == null || startedAsNewToday.contains(w.id);
      if (isNewWordToday) {
        if (keptNews.length < targetNewRemaining) keptNews.add(w);
      } else {
        if (keptReviews.length < targetReviewRemaining) keptReviews.add(w);
      }
    }

    final seenIds = <String>{
      ...keptReviews.map((w) => w.id),
      ...keptNews.map((w) => w.id),
    };
    final needMoreReviews = targetReviewRemaining - keptReviews.length;
    final needMoreNews = targetNewRemaining - keptNews.length;

    if (needMoreReviews > 0 || needMoreNews > 0) {
      final candidates = await database.buildStudyQueue(
        wordbookId: targetBookId,
        dailyNewLimit: _dailyNewGoal + _savedSessionIds.length,
        dailyReviewLimit: _dailyReviewCap + _savedSessionIds.length,
        mixBookIds: _mixBookIds,
      );
      for (final c in candidates) {
        if (seenIds.contains(c.id)) continue;
        final isNewWordToday = c.card == null || startedAsNewToday.contains(c.id);
        if (!isNewWordToday && keptReviews.length < targetReviewRemaining) {
          keptReviews.add(c);
          seenIds.add(c.id);
        } else if (isNewWordToday && keptNews.length < targetNewRemaining) {
          keptNews.add(c);
          seenIds.add(c.id);
        }
        if (keptReviews.length >= targetReviewRemaining &&
            keptNews.length >= targetNewRemaining) {
          break;
        }
      }
    }

    // Preserve original relative order for kept words, appending newly added words at the end
    final byId = <String, WordEntry>{
      for (final w in keptReviews) w.id: w,
      for (final w in keptNews) w.id: w,
    };
    final ordered = <WordEntry>[
      for (final w in currentWords)
        if (byId.containsKey(w.id)) byId[w.id]!,
    ];
    final keptSet = ordered.map((w) => w.id).toSet();
    for (final w in [...keptReviews, ...keptNews]) {
      if (!keptSet.contains(w.id)) {
        ordered.add(w);
        keptSet.add(w.id);
      }
    }

    final nextIds = ordered.map((w) => w.id).toList();
    final unchanged = nextIds.length == _savedSessionIds.length &&
        List.generate(nextIds.length, (i) => nextIds[i] == _savedSessionIds[i])
            .every((eq) => eq);
    if (!unchanged) {
      await saveSessionQueue(targetBookId, nextIds);
    }
    return ordered;
  }

  Future<void> setAutoPlayAudio(bool value) async {
    _autoPlayAudio = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_play_audio', value);
    notifyListeners();
    await _markSettingsDirty();
  }

  Future<void> setPreferOfflineTts(bool value) async {
    _preferOfflineTts = value;
    await audio.setPreferOfflineTts(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('prefer_offline_tts', value);
    notifyListeners();
    await _markSettingsDirty();
  }

  Future<void> setGoogleVoice(String voiceName, {String? accentId}) async {
    final targetAccent = accentId ?? _accentId;
    final cleanVoice = voiceName.trim();
    _accentVoices = {..._accentVoices, targetAccent: cleanVoice};
    if (targetAccent == _accentId) {
      _googleVoice = cleanVoice;
    }
    audio.setGoogleConfig(
      key: _googleKey,
      modelId: _googleModel,
      voiceName: _googleVoice,
      accentVoices: _accentVoices,
      proxyUrl: _proxyUrl,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gcloud_tts_voice', _googleVoice);
    await prefs.setString(
      'gcloud_tts_accent_voices_json',
      jsonEncode(_accentVoices),
    );
    notifyListeners();
    await _markSettingsDirty();
  }

  Future<void> setGoogleConfig({
    required String key,
    required String modelId,
    String? voiceName,
    required String proxyUrl,
    bool fromSync = false,
  }) async {
    _googleKey = key.trim();
    _googleModel =
        modelId.trim().isEmpty ? GoogleTtsModelOption.defaultModel : modelId.trim();
    if (voiceName != null) _googleVoice = voiceName.trim();
    _proxyUrl = proxyUrl.trim();
    audio.setGoogleConfig(
      key: _googleKey,
      modelId: _googleModel,
      voiceName: _googleVoice,
      proxyUrl: _proxyUrl,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gcloud_tts_key', _googleKey);
    await prefs.setString('gcloud_tts_model', _googleModel);
    await prefs.setString('gcloud_tts_voice', _googleVoice);
    await prefs.setString('gcloud_tts_proxy', _proxyUrl);
    notifyListeners();
    if (!fromSync) {
      _ttsKeyDirty = true;
      await _markSettingsDirty();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'theme_mode',
      mode == ThemeMode.dark
          ? 'dark'
          : mode == ThemeMode.light
              ? 'light'
              : 'system',
    );
    notifyListeners();
  }

  Future<List<WordEntry>> buildQueue({
    String? bookId,
    bool shuffle = false,
    bool ignoreDailyLimit = false,
    int extraBatchSize = 10,
  }) {
    return database.buildStudyQueue(
      wordbookId: bookId ?? _activeBookId,
      dailyNewLimit: _dailyNewGoal,
      dailyReviewLimit: _dailyReviewCap,
      shuffle: shuffle,
      mixBookIds: _mixBookIds,
      ignoreDailyLimit: ignoreDailyLimit,
      extraBatchSize: extraBatchSize,
    );
  }

  String _sessionBookKey(String wordbookId) {
    if (wordbookId == GlobalMeowDatabase.allMixBookId && _mixBookIds.isNotEmpty) {
      final sorted = [..._mixBookIds]..sort();
      return '$wordbookId:${sorted.join(',')}';
    }
    return wordbookId;
  }

  String _todaySessionDate() => GlobalMeowDatabase.todayKey(DateTime.now());

  List<String> _savedSessionIds = const [];
  List<String> get savedSessionIds => _savedSessionIds;
  String _savedSessionDate = '';
  String _savedSessionBookKey = '';
  int _savedSessionUpdatedAt = 0;
  int get savedSessionUpdatedAt => _savedSessionUpdatedAt;

  void notifyCloudChanged() => notifyListeners();

  bool get hasPendingSession {
    final activeKey = _sessionBookKey(_activeBookId);
    return _savedSessionDate == _todaySessionDate() &&
        _savedSessionBookKey == activeKey &&
        _savedSessionIds.isNotEmpty;
  }

  Future<void> _loadSavedSessionFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _savedSessionDate = prefs.getString('active_session_date') ?? '';
    _savedSessionBookKey = prefs.getString('active_session_book_key') ?? '';
    _savedSessionIds = prefs.getStringList('active_session_queue_ids') ?? const [];
    _savedSessionUpdatedAt = prefs.getInt('active_session_updated_at') ?? 0;
  }

  Future<void> saveSessionQueue(
    String wordbookId,
    List<String> wordIds, {
    bool fromSync = false,
    int? updatedAtMs,
  }) async {
    final today = _todaySessionDate();
    final key = _sessionBookKey(wordbookId);
    final ts = updatedAtMs ?? DateTime.now().millisecondsSinceEpoch;
    _savedSessionDate = today;
    _savedSessionBookKey = key;
    _savedSessionIds = List<String>.from(wordIds);
    _savedSessionUpdatedAt = ts;
    final prefs = await SharedPreferences.getInstance();
    if (wordIds.isEmpty) {
      await prefs.remove('active_session_date');
      await prefs.remove('active_session_book_key');
      await prefs.remove('active_session_queue_ids');
      await prefs.setInt('active_session_updated_at', ts);
    } else {
      await prefs.setString('active_session_date', today);
      await prefs.setString('active_session_book_key', key);
      await prefs.setStringList('active_session_queue_ids', _savedSessionIds);
      await prefs.setInt('active_session_updated_at', ts);
    }
    if (!fromSync) {
      _studyDirty = true;
      triggerSync();
    }
  }

  Future<void> clearSavedSession() async {
    _savedSessionDate = '';
    _savedSessionBookKey = '';
    _savedSessionIds = const [];
    _savedSessionUpdatedAt = 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('active_session_date');
    await prefs.remove('active_session_book_key');
    await prefs.remove('active_session_queue_ids');
    await prefs.remove('active_session_updated_at');
  }

  Future<List<WordEntry>> buildOrResumeQueue({
    required String bookId,
    bool shuffle = false,
    bool ignoreDailyLimit = false,
    int extraBatchSize = 10,
  }) async {
    // Extra batch ("再来一组") or explicit shuffle always generates a fresh queue
    if (shuffle || ignoreDailyLimit) {
      return buildQueue(
        bookId: bookId,
        shuffle: shuffle,
        ignoreDailyLimit: ignoreDailyLimit,
        extraBatchSize: extraBatchSize,
      );
    }

    await _loadSavedSessionFromPrefs();
    final today = _todaySessionDate();
    final key = _sessionBookKey(bookId);
    if (_savedSessionDate == today &&
        _savedSessionBookKey == key &&
        _savedSessionIds.isNotEmpty) {
      final resumed = await _reconcileSessionWithGoals(bookId: bookId);
      if (resumed.isNotEmpty) {
        return resumed;
      }
    }

    final fresh = await buildQueue(bookId: bookId);
    await saveSessionQueue(bookId, fresh.map((w) => w.id).toList());
    return fresh;
  }

  Future<({
    FsrsCard card,
    bool graduatedToday,
    bool countedAsNew,
    bool countedAsReview,
  })> submitReview(WordEntry word, FsrsRating rating) async {
    final isCorrect = rating.value >= FsrsRating.good.value;
    final res = await database.recordReview(
      word: word,
      rating: rating,
      engine: fsrs,
    );
    if (res.countedAsNew || res.countedAsReview) {
      await _recordLocalDeviceDailyDelta(
        date: GlobalMeowDatabase.todayKey(),
        isNew: res.countedAsNew,
        isCorrect: isCorrect,
      );
    }
    await refresh();
    _studyDirty = true;
    triggerSync();
    return res;
  }

  Future<void> resetAllProgress() async {
    await database.resetProgress();
    await clearSavedSession();
    await _clearAllDeviceDailyStats();
    _lastResetAtMs = DateTime.now().millisecondsSinceEpoch;
    _resetDirty = true;
    _studyDirty = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_reset_at_ms', _lastResetAtMs);
    await prefs.setBool('reset_dirty', true);
    await refresh();
    triggerSync(immediate: true);
  }
}
