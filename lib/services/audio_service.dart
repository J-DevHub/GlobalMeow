import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../domain/models.dart';
import 'google_tts_service.dart';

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

/// Multi-accent audio engine backed by official Google Cloud Text-to-Speech REST API:
/// 1) Local MP3 cache first (instant replay, full STREAM_MUSIC media volume).
/// 2) Google Cloud TTS synthesis (WaveNet 4M / Neural2 1M chars/month free) with optional HTTP proxy.
/// 3) Prompts user clearly to configure API Key when missing (unless offline-only mode is enabled).
class AudioService {
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();

  bool _ttsInitialized = false;
  bool _playerConfigured = false;
  List<Map<String, String>> _voices = const [];

  double _speechRate = 0.48;
  String _currentAccentId = AccentOption.defaultAccentId;
  bool _preferOfflineTts = false;
  String _googleKey = '';
  String _googleModel = GoogleTtsModelOption.defaultModel;
  String _googleVoice = '';
  String _proxyUrl = '';
  int _speakSeq = 0;
  String _lastSource = '';

  /// Optional UI callback wired at app root to surface missing-key / error notices globally.
  void Function(String message)? onNotice;

  String get currentAccentId => _currentAccentId;
  double get speechRate => _speechRate;
  bool get preferOfflineTts => _preferOfflineTts;
  String get googleKey => _googleKey;
  String get googleModel => _googleModel;
  String get googleVoice => _googleVoice;
  String get proxyUrl => _proxyUrl;
  String get lastSource => _lastSource;
  bool get hasGoogleKey => _googleKey.trim().isNotEmpty;

  Future<void> init({
    String? accentId,
    double? speechRate,
    bool? preferOfflineTts,
    String? googleKey,
    String? googleModel,
    String? googleVoice,
    String? proxyUrl,
  }) async {
    if (accentId != null) _currentAccentId = accentId;
    if (speechRate != null) _speechRate = speechRate;
    if (preferOfflineTts != null) _preferOfflineTts = preferOfflineTts;
    if (googleKey != null) _googleKey = googleKey.trim();
    if (googleModel != null && googleModel.trim().isNotEmpty) {
      _googleModel = googleModel.trim();
    }
    if (googleVoice != null) _googleVoice = googleVoice.trim();
    if (proxyUrl != null) _proxyUrl = proxyUrl.trim();

    await _configurePlayer();
    await _initTts();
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
        ),
      );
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

  void setGoogleConfig({
    required String key,
    required String modelId,
    String? voiceName,
    required String proxyUrl,
  }) {
    _googleKey = key.trim();
    _googleModel =
        modelId.trim().isEmpty ? GoogleTtsModelOption.defaultModel : modelId.trim();
    if (voiceName != null) _googleVoice = voiceName.trim();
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

  String _cacheKey(String accentId, String text) {
    final resolvedVoice =
        GoogleTtsService.resolveVoice(accentId, _googleModel, _googleVoice);
    final normalized =
        'gcloud|$_googleModel|$resolvedVoice|$accentId|${text.trim().toLowerCase()}';
    final digest = sha1.convert(utf8.encode(normalized)).toString();
    final safeAccent = accentId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${safeAccent}_$digest.mp3';
  }

  Future<File> _cacheFileFor(String accentId, String text) async {
    final dir = await _cacheDir();
    return File(p.join(dir.path, _cacheKey(accentId, text)));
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

  Future<String> speak(String text, {String? accentId}) async {
    final content = text.trim();
    if (content.isEmpty) return '';

    final reqSeq = ++_speakSeq;
    final chosenAccent = accentId ?? _currentAccentId;

    await stop();

    // Offline-only mode explicitly selected by user
    if (_preferOfflineTts) {
      await _speakOfflineFallback(content, chosenAccent);
      _lastSource = '离线系统语音';
      return _lastSource;
    }

    // 1. Check local MP3 cache first (instant replay even without network)
    if (!kIsWeb) {
      try {
        await _configurePlayer();
        final file = await _cacheFileFor(chosenAccent, content);
        if (file.existsSync() && (await file.length()) > 256) {
          await _player.setVolume(1.0);
          await _player.setPlaybackRate((_speechRate / 0.48).clamp(0.75, 1.35));
          await _player.play(DeviceFileSource(file.path), volume: 1.0);
          _lastSource = '本地缓存秒播';
          return _lastSource;
        }

        // 2. Prompt clearly if Google Cloud TTS Key is not configured yet
        if (!hasGoogleKey) {
          const msg = '请先在「设置 → 语音与口音」配置 Google Cloud TTS Key';
          onNotice?.call(msg);
          _lastSource = '未配置 Google TTS Key';
          return _lastSource;
        }

        // 3. Synthesize via official Google Cloud TTS REST API
        final res = await GoogleTtsService.synthesizeMp3(
          text: content,
          accentId: chosenAccent,
          speechRate: _speechRate,
          apiKey: _googleKey,
          modelId: _googleModel,
          voiceNameOverride: _googleVoice,
          proxyUrl: _proxyUrl,
        );
        if (reqSeq != _speakSeq) return _lastSource;

        if (res.ok) {
          final tmp = File('${file.path}.tmp');
          await tmp.writeAsBytes(res.bytes!, flush: true);
          await tmp.rename(file.path);
          if (reqSeq != _speakSeq) return _lastSource;

          await _player.setVolume(1.0);
          await _player.setPlaybackRate(1.0); // Rate already applied in audioConfig
          await _player.play(DeviceFileSource(file.path), volume: 1.0);
          _lastSource = res.sourceLabel;
          return _lastSource;
        }

        final errMsg = res.error ?? 'Google TTS 语音合成失败';
        onNotice?.call(errMsg);
        _lastSource = errMsg;
        return _lastSource;
      } catch (e) {
        debugPrint('Google TTS playback error: $e');
        const msg = '语音播放失败，请检查代理或 Google 配置';
        onNotice?.call(msg);
        _lastSource = msg;
        return _lastSource;
      }
    }

    await _speakOfflineFallback(content, chosenAccent);
    _lastSource = '离线系统语音';
    return _lastSource;
  }

  Future<void> _speakOfflineFallback(String content, String accentId) async {
    await _initTts();
    final accent = AccentOption.byId(accentId);
    try {
      await _tts.stop();
      final matched = _findMatchingVoice(accent);
      if (matched != null && matched['name'] != null && matched['locale'] != null) {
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
    }
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
