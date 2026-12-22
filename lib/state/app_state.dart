import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/database.dart';
import '../domain/fsrs.dart';
import '../domain/models.dart';
import '../services/audio_service.dart';
import '../services/cloud_service.dart';
import '../services/google_tts_service.dart';
import '../services/launcher_icon_service.dart';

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

  String _googleKey = '';
  String get googleKey => _googleKey;

  String _googleModel = GoogleTtsModelOption.defaultModel;
  String get googleModel => _googleModel;

  String _googleVoice = '';
  String get googleVoice => _googleVoice;

  String _proxyUrl = '';
  String get proxyUrl => _proxyUrl;

  bool get hasGoogleKey => _googleKey.trim().isNotEmpty;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  List<Wordbook> _wordbooks = const [];
  List<Wordbook> get wordbooks => _wordbooks;

  StudySummary? _summary;
  StudySummary? get summary => _summary;

  static const int medalTargetDays = 14;

  bool get hasStreakMedal => (_summary?.streakDays ?? 0) >= medalTargetDays;

  List<String> _mixBookIds = const []; // empty = all wordbooks
  List<String> get mixBookIds => _mixBookIds;

  Wordbook? get activeWordbook {
    if (_wordbooks.isEmpty) return null;
    return _wordbooks.firstWhere(
      (b) => b.id == _activeBookId,
      orElse: () => _wordbooks.first,
    );
  }

  AccentOption get activeAccent => AccentOption.byId(_accentId);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _activeBookId = prefs.getString('active_book_id') ?? GlobalMeowDatabase.allMixBookId;
    _mixBookIds = prefs.getStringList('mix_book_ids') ?? const [];
    _accentId = prefs.getString('accent_id') ?? AccentOption.defaultAccentId;
    _speechRate = prefs.getDouble('speech_rate') ?? 0.48;
    _dailyNewGoal = prefs.getInt('daily_new_goal') ?? 20;
    _dailyReviewCap = prefs.getInt('daily_review_cap') ?? 60;
    _autoPlayAudio = prefs.getBool('auto_play_audio') ?? true;
    _preferOfflineTts = prefs.getBool('prefer_offline_tts') ?? false;
    _googleKey = prefs.getString('gcloud_tts_key') ?? '';
    _googleModel = prefs.getString('gcloud_tts_model') ?? GoogleTtsModelOption.defaultModel;
    _googleVoice = prefs.getString('gcloud_tts_voice') ?? '';
    _proxyUrl = prefs.getString('gcloud_tts_proxy') ?? '';
    final tm = prefs.getString('theme_mode') ?? 'system';
    _themeMode = tm == 'dark'
        ? ThemeMode.dark
        : tm == 'light'
            ? ThemeMode.light
            : ThemeMode.system;

    await audio.init(
      accentId: _accentId,
      speechRate: _speechRate,
      preferOfflineTts: _preferOfflineTts,
      googleKey: _googleKey,
      googleModel: _googleModel,
      googleVoice: _googleVoice,
      proxyUrl: _proxyUrl,
    );
    await cloud.init();
    if (cloud.isLoggedIn) {
      cloud.fetchMe().then((_) => notifyListeners()).catchError((_) {});
    }
    await _loadSavedSessionFromPrefs();
    await refresh();
    _ready = true;
    notifyListeners();
  }

  Future<void> refresh() async {
    _wordbooks = await database.getWordbooks(mixBookIds: _mixBookIds);
    _summary = await database.getSummary(dailyGoal: _dailyNewGoal);
    await LauncherIconService.syncGoldIcon(hasStreakMedal);
    notifyListeners();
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
  }

  Future<void> setActiveBook(String bookId) async {
    _activeBookId = bookId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_book_id', bookId);
    notifyListeners();
  }

  Future<void> setAccent(String accentId) async {
    _accentId = accentId;
    await audio.setAccent(accentId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accent_id', accentId);
    notifyListeners();
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.32, 0.72);
    await audio.setSpeechRate(_speechRate);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('speech_rate', _speechRate);
    notifyListeners();
  }

  Future<void> setGoals({required int dailyNew, required int dailyReviewCap}) async {
    _dailyNewGoal = dailyNew.clamp(5, 200);
    _dailyReviewCap = dailyReviewCap.clamp(10, 500);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('daily_new_goal', _dailyNewGoal);
    await prefs.setInt('daily_review_cap', _dailyReviewCap);
    _summary = await database.getSummary(dailyGoal: _dailyNewGoal);
    await _reconcileSessionWithGoals();
    await LauncherIconService.syncGoldIcon(hasStreakMedal);
    notifyListeners();
  }

  Future<void> _reconcileSessionWithGoals() async {
    await _loadSavedSessionFromPrefs();
    final today = _todaySessionDate();
    final activeKey = _sessionBookKey(_activeBookId);
    if (_savedSessionDate != today ||
        _savedSessionBookKey != activeKey ||
        _savedSessionIds.isEmpty) {
      return;
    }

    final summary = _summary ?? await database.getSummary(dailyGoal: _dailyNewGoal);
    final targetNewRemaining =
        (_dailyNewGoal - summary.today.newCount).clamp(0, _dailyNewGoal);
    final targetReviewRemaining =
        (_dailyReviewCap - summary.today.reviewCount).clamp(0, _dailyReviewCap);

    final currentWords = await database.getWordsByIds(_savedSessionIds);
    final keptReviews = <WordEntry>[];
    final keptNews = <WordEntry>[];
    for (final w in currentWords) {
      if (w.card != null) {
        if (keptReviews.length < targetReviewRemaining) keptReviews.add(w);
      } else {
        if (keptNews.length < targetNewRemaining) keptNews.add(w);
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
        wordbookId: _activeBookId,
        dailyNewLimit: _dailyNewGoal + _savedSessionIds.length,
        dailyReviewLimit: _dailyReviewCap + _savedSessionIds.length,
        mixBookIds: _mixBookIds,
      );
      for (final c in candidates) {
        if (seenIds.contains(c.id)) continue;
        if (c.card != null && keptReviews.length < targetReviewRemaining) {
          keptReviews.add(c);
          seenIds.add(c.id);
        } else if (c.card == null && keptNews.length < targetNewRemaining) {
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
    final keptIdOrder = <String>[
      for (final w in currentWords)
        if (seenIds.contains(w.id)) w.id,
    ];
    final keptSet = keptIdOrder.toSet();
    final appendedIds = <String>[
      for (final w in [...keptReviews, ...keptNews])
        if (!keptSet.contains(w.id)) w.id,
    ];
    await saveSessionQueue(_activeBookId, [...keptIdOrder, ...appendedIds]);
  }

  Future<void> setAutoPlayAudio(bool value) async {
    _autoPlayAudio = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_play_audio', value);
    notifyListeners();
  }

  Future<void> setPreferOfflineTts(bool value) async {
    _preferOfflineTts = value;
    await audio.setPreferOfflineTts(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('prefer_offline_tts', value);
    notifyListeners();
  }

  Future<void> setGoogleVoice(String voiceName) async {
    _googleVoice = voiceName.trim();
    audio.setGoogleConfig(
      key: _googleKey,
      modelId: _googleModel,
      voiceName: _googleVoice,
      proxyUrl: _proxyUrl,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gcloud_tts_voice', _googleVoice);
    notifyListeners();
  }

  Future<void> setGoogleConfig({
    required String key,
    required String modelId,
    String? voiceName,
    required String proxyUrl,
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
  }

  Future<void> saveSessionQueue(String wordbookId, List<String> wordIds) async {
    final today = _todaySessionDate();
    final key = _sessionBookKey(wordbookId);
    _savedSessionDate = today;
    _savedSessionBookKey = key;
    _savedSessionIds = List<String>.from(wordIds);
    final prefs = await SharedPreferences.getInstance();
    if (wordIds.isEmpty) {
      await prefs.remove('active_session_date');
      await prefs.remove('active_session_book_key');
      await prefs.remove('active_session_queue_ids');
    } else {
      await prefs.setString('active_session_date', today);
      await prefs.setString('active_session_book_key', key);
      await prefs.setStringList('active_session_queue_ids', _savedSessionIds);
    }
  }

  Future<void> clearSavedSession() async {
    _savedSessionDate = '';
    _savedSessionBookKey = '';
    _savedSessionIds = const [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('active_session_date');
    await prefs.remove('active_session_book_key');
    await prefs.remove('active_session_queue_ids');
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
      final resumed = await database.getWordsByIds(_savedSessionIds);
      if (resumed.isNotEmpty) {
        return resumed;
      }
    }

    final fresh = await buildQueue(bookId: bookId);
    await saveSessionQueue(bookId, fresh.map((w) => w.id).toList());
    return fresh;
  }

  Future<FsrsCard> submitReview(WordEntry word, FsrsRating rating) async {
    final card = await database.recordReview(
      word: word,
      rating: rating,
      engine: fsrs,
    );
    await refresh();
    return card;
  }

  Future<void> resetAllProgress() async {
    await database.resetProgress();
    await clearSavedSession();
    await refresh();
  }
}
