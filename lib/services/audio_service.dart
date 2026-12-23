import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../domain/models.dart';
import '../domain/tts_provider.dart';
import 'google_tts_service.dart';

typedef CloudTtsSynthesizer = Future<Uint8List?> Function({
  required String text,
  required String accentId,
  required double speechRate,
  String voice,
});

enum AudioPhase { idle, loading, playing }

class AudioPlaybackState {
  final AudioPhase phase;
  final String key;

  const AudioPlaybackState({
    this.phase = AudioPhase.idle,
    this.key = '',
  });

  static const AudioPlaybackState idle = AudioPlaybackState();

  bool isActiveFor(String targetKey) =>
      phase != AudioPhase.idle && key == targetKey;

  bool isLoadingFor(String targetKey) =>
      phase == AudioPhase.loading && key == targetKey;

  bool isPlayingFor(String targetKey) =>
      phase == AudioPhase.playing && key == targetKey;
}

class AudioCacheStats {
  final int fileCount;
  final int totalBytes;

  const AudioCacheStats({
    required this.fileCount,
    required this.totalBytes,
  });

  String get formattedSize {
    if (totalBytes <= 0) return '0 B';
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(totalBytes / 1024 / 1024).toStringAsFixed(2)} MB';
  }
}

/// Multi-accent audio engine with priority failover:
/// 1) Local MP3 cache first (instant replay).
/// 2) Server Diamond Cloud TTS (if enabled by Diamond member, no client proxy needed).
/// 3) User's custom TTS providers in priority order (with optional HTTP proxy).
/// 4) Built-in offline system TTS fallback.
///
/// On Android, local/cloud MP3 playback uses native MediaPlayer + LoudnessEnhancer
/// bound strictly to our player's audioSessionId (+10 dB in-app boost without
/// touching the system volume slider).
class AudioService {
  static const MethodChannel _loudChannel =
      MethodChannel('app.globalmeow/loud_player');
  static const int _androidGainMb = 1000; // +10 dB in-app loudness boost

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();

  /// Live playback status for UI loading spinners & animated speaker icons.
  final ValueNotifier<AudioPlaybackState> playbackState =
      ValueNotifier<AudioPlaybackState>(AudioPlaybackState.idle);

  bool _ttsInitialized = false;
  bool _playerConfigured = false;
  bool _loudChannelBound = false;
  StreamSubscription<void>? _playerCompleteSub;
  List<Map<String, String>> _voices = const [];

  double _speechRate = 0.48;
  String _currentAccentId = AccentOption.defaultAccentId;
  bool _preferOfflineTts = false;
  bool _useCloudTts = false;
  List<TtsProviderEntry> _customProviders = const [];
  String _googleKey = '';
  String _googleModel = GoogleTtsModelOption.defaultModel;
  String _googleVoice = '';
  Map<String, String> _accentVoices = const {};
  String _proxyUrl = '';
  int _speakSeq = 0;
  String _lastSource = '';

  /// Optional UI callback wired at app root to surface notices globally.
  void Function(String message)? onNotice;

  /// Optional callback to synthesize audio via Server Diamond Cloud TTS.
  CloudTtsSynthesizer? cloudSynthesizer;

  String get currentAccentId => _currentAccentId;
  double get speechRate => _speechRate;
  bool get preferOfflineTts => _preferOfflineTts;
  bool get useCloudTts => _useCloudTts;
  List<TtsProviderEntry> get customProviders => _customProviders;
  String get googleKey => _googleKey;
  String get googleModel => _googleModel;
  String get googleVoice => _googleVoice;
  Map<String, String> get accentVoices => _accentVoices;
  String get proxyUrl => _proxyUrl;
  String get lastSource => _lastSource;
  bool get hasGoogleKey =>
      _googleKey.trim().isNotEmpty ||
      _customProviders.any((p) => p.enabled && p.apiKey.trim().isNotEmpty);

  /// Returns the preferred voice configured for [accentId], falling back to
  /// legacy [_googleVoice] (if it matches that accent) or the accent default.
  String voiceForAccent(String accentId, {String? modelId}) {
    final model = (modelId != null && modelId.trim().isNotEmpty)
        ? modelId.trim()
        : _googleModel;
    final perAccent = _accentVoices[accentId];
    if (perAccent != null && perAccent.trim().isNotEmpty) {
      return GoogleTtsService.resolveVoice(accentId, model, perAccent);
    }
    return GoogleTtsService.resolveVoice(accentId, model, _googleVoice);
  }

  Future<void> init({
    String? accentId,
    double? speechRate,
    bool? preferOfflineTts,
    bool? useCloudTts,
    List<TtsProviderEntry>? customProviders,
    String? googleKey,
    String? googleModel,
    String? googleVoice,
    Map<String, String>? accentVoices,
    String? proxyUrl,
  }) async {
    if (accentId != null) _currentAccentId = accentId;
    if (speechRate != null) _speechRate = speechRate;
    if (preferOfflineTts != null) _preferOfflineTts = preferOfflineTts;
    if (useCloudTts != null) _useCloudTts = useCloudTts;
    if (customProviders != null) _customProviders = List.of(customProviders);
    if (googleKey != null) _googleKey = googleKey.trim();
    if (googleModel != null && googleModel.trim().isNotEmpty) {
      _googleModel = googleModel.trim();
    }
    if (googleVoice != null) _googleVoice = googleVoice.trim();
    if (accentVoices != null) _accentVoices = Map.of(accentVoices);
    if (proxyUrl != null) _proxyUrl = proxyUrl.trim();

    _bindLoudChannel();
    await _configurePlayer();
    await _initTts();
  }

  void _bindLoudChannel() {
    if (_loudChannelBound || kIsWeb || !Platform.isAndroid) return;
    _loudChannelBound = true;
    _loudChannel.setMethodCallHandler((call) async {
      if (call.method == 'onComplete') {
        final args = call.arguments;
        final seq = (args is Map) ? (args['seq'] as int? ?? 0) : 0;
        if (seq == _speakSeq) {
          _setPlaybackState(AudioPlaybackState.idle);
        }
      }
    });
  }

  void _setPlaybackState(AudioPlaybackState next) {
    if (playbackState.value.phase == next.phase &&
        playbackState.value.key == next.key) {
      return;
    }
    playbackState.value = next;
  }

  Future<void> _configurePlayer() async {
    if (_playerConfigured) return;
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setVolume(1.0);
      await _player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gain,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {
              AVAudioSessionOptions.duckOthers,
            },
          ),
        ),
      );
      _playerCompleteSub ??= _player.onPlayerComplete.listen((_) {
        _setPlaybackState(AudioPlaybackState.idle);
      });
      _playerConfigured = true;
    } catch (e) {
      debugPrint('AudioPlayer configure warning: $e');
    }
  }

  Future<void> _initTts() async {
    if (_ttsInitialized) return;
    try {
      await _tts.awaitSpeakCompletion(false);
      await _tts.setVolume(1.0);
      _tts.setCompletionHandler(() {
        _setPlaybackState(AudioPlaybackState.idle);
      });
      _tts.setCancelHandler(() {
        _setPlaybackState(AudioPlaybackState.idle);
      });
      _tts.setErrorHandler((_) {
        _setPlaybackState(AudioPlaybackState.idle);
      });
      if (!kIsWeb && Platform.isIOS) {
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
            IosTextToSpeechAudioCategoryOptions.duckOthers,
          ],
          IosTextToSpeechAudioMode.spokenAudio,
        );
      }
      final raw = await _tts.getVoices;
      if (raw is List) {
        _voices = raw
            .whereType<Map>()
            .map((e) => e.map((k, v) => MapEntry(k.toString(), v.toString())))
            .toList();
      }
      _ttsInitialized = true;
    } catch (e) {
      debugPrint('AudioService TTS init warning: $e');
    }
  }

  Future<void> setAccent(String accentId) async {
    _currentAccentId = accentId;
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.32, 0.68);
  }

  Future<void> setPreferOfflineTts(bool value) async {
    _preferOfflineTts = value;
  }

  void setUseCloudTts(bool value) {
    _useCloudTts = value;
  }

  void setCustomProviders(List<TtsProviderEntry> providers) {
    _customProviders = List.of(providers);
  }

  void setProxyUrl(String proxyUrl) {
    _proxyUrl = proxyUrl.trim();
  }

  void setAccentVoices(Map<String, String> voices) {
    _accentVoices = Map.of(voices);
  }

  void setGoogleConfig({
    required String key,
    required String modelId,
    String? voiceName,
    Map<String, String>? accentVoices,
    required String proxyUrl,
  }) {
    _googleKey = key.trim();
    _googleModel = modelId.trim().isEmpty
        ? GoogleTtsModelOption.defaultModel
        : modelId.trim();
    if (voiceName != null) _googleVoice = voiceName.trim();
    if (accentVoices != null) _accentVoices = Map.of(accentVoices);
    _proxyUrl = proxyUrl.trim();
  }

  Future<Directory> _cacheDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'tts_cache'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _cacheKey(String accentId, String text, String resolvedVoice) {
    final normalized =
        'gcloud_g14|$_googleModel|$resolvedVoice|$accentId|${text.trim().toLowerCase()}';
    final digest = sha1.convert(utf8.encode(normalized)).toString();
    final safeAccent = accentId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${safeAccent}_$digest.mp3';
  }

  Future<File> _cacheFileFor(
      String accentId, String text, String resolvedVoice) async {
    final dir = await _cacheDir();
    return File(p.join(dir.path, _cacheKey(accentId, text, resolvedVoice)));
  }

  Future<AudioCacheStats> getCacheStats() async {
    try {
      final dir = await _cacheDir();
      int count = 0;
      int bytes = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.mp3')) {
          count += 1;
          bytes += await entity.length();
        }
      }
      return AudioCacheStats(fileCount: count, totalBytes: bytes);
    } catch (_) {
      return const AudioCacheStats(fileCount: 0, totalBytes: 0);
    }
  }

  Future<void> clearCache() async {
    try {
      final dir = await _cacheDir();
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('AudioService clearCache error: $e');
    }
  }

  Map<String, String>? _findMatchingVoice(AccentOption accent) {
    if (_voices.isEmpty) return null;
    if (accent.id == 'en-GB-scotland') {
      for (final v in _voices) {
        final name = (v['name'] ?? '').toLowerCase();
        final locale = (v['locale'] ?? '').toLowerCase();
        if (name.contains('scot') || locale.contains('scot')) {
          return v;
        }
      }
    }
    final target = accent.locale.toLowerCase().replaceAll('_', '-');
    for (final v in _voices) {
      final locale = (v['locale'] ?? '').toLowerCase().replaceAll('_', '-');
      if (locale == target) return v;
    }
    final langPrefix = target.split('-').first;
    for (final v in _voices) {
      final locale = (v['locale'] ?? '').toLowerCase().replaceAll('_', '-');
      if (locale.startsWith(langPrefix)) return v;
    }
    return null;
  }

  Future<void> _playFileBoosted(
    File file, {
    required double playbackRate,
    required int reqSeq,
    required String pKey,
  }) async {
    if (reqSeq != _speakSeq) return;
    _setPlaybackState(AudioPlaybackState(phase: AudioPhase.playing, key: pKey));

    if (!kIsWeb && Platform.isAndroid) {
      _bindLoudChannel();
      try {
        await _loudChannel.invokeMethod('play', {
          'path': file.path,
          'rate': playbackRate.clamp(0.7, 1.4),
          'gainMb': _androidGainMb,
          'seq': reqSeq,
        });
        return;
      } catch (e) {
        debugPrint('Android loud_player fallback to audioplayers: $e');
      }
    }

    await _configurePlayer();
    await _player.setVolume(1.0);
    await _player.setPlaybackRate(playbackRate.clamp(0.75, 1.35));
    await _player.play(DeviceFileSource(file.path), volume: 1.0);
  }

  Future<String> speak(
    String text, {
    String? accentId,
    String? playbackKey,
  }) async {
    final content = text.trim();
    if (content.isEmpty) return '';

    final reqSeq = ++_speakSeq;
    final chosenAccent = accentId ?? _currentAccentId;
    final pKey = playbackKey ?? '$chosenAccent|$content';
    final resolvedVoice = voiceForAccent(chosenAccent);

    await stop(clearState: false);

    // 1. Check local MP3 cache first (instant replay even without network)
    final enabledCustom = _customProviders
        .where((p) => p.enabled && p.apiKey.trim().isNotEmpty)
        .toList();
    final hasOnlineEngine = !_preferOfflineTts &&
        ((_useCloudTts && cloudSynthesizer != null) ||
            enabledCustom.isNotEmpty);

    if (!kIsWeb && hasOnlineEngine) {
      try {
        final file = await _cacheFileFor(chosenAccent, content, resolvedVoice);
        if (file.existsSync() && (await file.length()) > 256) {
          await _playFileBoosted(
            file,
            playbackRate: (_speechRate / 0.48).clamp(0.75, 1.35),
            reqSeq: reqSeq,
            pKey: pKey,
          );
          _lastSource = '本地缓存秒播';
          return _lastSource;
        }

        // Network synthesis needed -> show loading spinner immediately
        _setPlaybackState(
          AudioPlaybackState(phase: AudioPhase.loading, key: pKey),
        );

        // 2. Priority 1: Server Diamond Cloud TTS (no proxy needed)
        if (_useCloudTts && cloudSynthesizer != null) {
          try {
            final bytes = await cloudSynthesizer!(
              text: content,
              accentId: chosenAccent,
              speechRate: _speechRate,
              voice: resolvedVoice,
            );
            if (reqSeq != _speakSeq) return _lastSource;
            if (bytes != null && bytes.isNotEmpty) {
              await _writeAndPlayCache(file, bytes, reqSeq, pKey);
              _lastSource = '云端语音引擎';
              return _lastSource;
            }
          } catch (e) {
            debugPrint('Cloud TTS failed, falling back: $e');
          }
        }

        // 3. Priority 2: User custom TTS providers in priority order
        for (final provider in enabledCustom) {
          if (reqSeq != _speakSeq) return _lastSource;
          if (provider.provider == 'google') {
            final providerModel =
                provider.model.isNotEmpty ? provider.model : _googleModel;
            final providerVoice = _accentVoices[chosenAccent]?.isNotEmpty == true
                ? _accentVoices[chosenAccent]!
                : (provider.voice.isNotEmpty ? provider.voice : resolvedVoice);
            final res = await GoogleTtsService.synthesizeMp3(
              text: content,
              accentId: chosenAccent,
              speechRate: _speechRate,
              apiKey: provider.apiKey,
              modelId: providerModel,
              voiceNameOverride: providerVoice,
              proxyUrl: _proxyUrl,
            );
            if (reqSeq != _speakSeq) return _lastSource;
            if (res.ok) {
              await _writeAndPlayCache(file, res.bytes!, reqSeq, pKey);
              _lastSource = '${provider.name} (${res.sourceLabel})';
              return _lastSource;
            }
          }
        }
      } catch (e) {
        debugPrint('Online TTS playback error, falling back to offline: $e');
      }
    }

    // 4. Priority 3: Built-in offline system TTS fallback
    if (reqSeq != _speakSeq) return _lastSource;
    _setPlaybackState(AudioPlaybackState(phase: AudioPhase.playing, key: pKey));
    await _speakOfflineFallback(content, chosenAccent);
    _lastSource = '离线系统语音';
    return _lastSource;
  }

  Future<void> _writeAndPlayCache(
    File file,
    Uint8List bytes,
    int reqSeq,
    String pKey,
  ) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
    if (reqSeq != _speakSeq) return;
    await _playFileBoosted(
      file,
      playbackRate: 1.0,
      reqSeq: reqSeq,
      pKey: pKey,
    );
  }

  Future<void> _speakOfflineFallback(String content, String accentId) async {
    await _initTts();
    final accent = AccentOption.byId(accentId);
    try {
      await _tts.stop();
      final matched = _findMatchingVoice(accent);
      if (matched != null &&
          matched['name'] != null &&
          matched['locale'] != null) {
        await _tts.setVoice({
          'name': matched['name']!,
          'locale': matched['locale']!,
        });
      } else {
        await _tts.setLanguage(accent.locale);
      }
      await _tts.setVolume(1.0);
      await _tts.setPitch(accent.pitch.clamp(0.75, 1.3));
      await _tts.setSpeechRate((_speechRate + accent.rateOffset).clamp(0.28, 0.75));
      await _tts.speak(content);
    } catch (e) {
      debugPrint('TTS fallback speak error: $e');
      _setPlaybackState(AudioPlaybackState.idle);
    }
  }

  Future<void> stop({bool clearState = true}) async {
    if (clearState) {
      _setPlaybackState(AudioPlaybackState.idle);
    }
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _loudChannel.invokeMethod('stop');
      } catch (_) {}
    }
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
