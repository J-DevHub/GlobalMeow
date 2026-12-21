import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/database.dart';
import '../domain/fsrs.dart';
import '../domain/models.dart';
import '../services/audio_service.dart';
import '../services/google_tts_service.dart';
import '../services/launcher_icon_service.dart';

class AppState extends ChangeNotifier {
  final GlobalMeowDatabase database = GlobalMeowDatabase();
  final AudioService audio = AudioService();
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

  static const int medalTargetDays = 21;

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
    await LauncherIconService.syncGoldIcon(hasStreakMedal);
    notifyListeners();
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
    await refresh();
  }
}
