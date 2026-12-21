import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../domain/models.dart';
import 'edge_tts_service.dart';

class AudioCacheStats {
  final int fileCount;
  final int totalBytes;

  const AudioCacheStats({
    required this.fileCount,
    required this.totalBytes,
  });

  String get formattedSize {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(totalBytes / 1024 / 1024).toStringAsFixed(2)} MB';
  }
}

/// Unified multi-accent audio engine:
/// 1) Primary: Microsoft Edge Neural TTS MP3 cached on disk and played via AudioPlayer (loud, crisp, real accents).
/// 2) Fallback: Offline system flutter_tts forced to STREAM_MUSIC media channel at volume 1.0.
class AudioService {
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();

  bool _ttsInitialized = false;
  bool _playerConfigured = false;
  List<Map<String, String>> _voices = const [];

  double _speechRate = 0.48;
  String _currentAccentId = AccentOption.defaultAccentId;
  bool _preferOfflineTts = false;
  int _speakSeq = 0;

  String get currentAccentId => _currentAccentId;
  double get speechRate => _speechRate;
  bool get preferOfflineTts => _preferOfflineTts;

  Future<void> init({
    String? accentId,
    double? speechRate,
    bool? preferOfflineTts,
  }) async {
    if (accentId != null) _currentAccentId = accentId;
    if (speechRate != null) _speechRate = speechRate;
    if (preferOfflineTts != null) _preferOfflineTts = preferOfflineTts;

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
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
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

  Future<Directory> _cacheDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'tts_cache'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _cacheKey(String accentId, String text) {
    final normalized = '$accentId|${text.trim().toLowerCase()}';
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

  Future<void> speak(String text, {String? accentId}) async {
    final content = text.trim();
    if (content.isEmpty) return;

    final reqSeq = ++_speakSeq;
    final chosenAccent = accentId ?? _currentAccentId;

    await stop();

    // 1. Primary: Edge Neural TTS MP3 + local disk cache (loud & distinct accents)
    if (!_preferOfflineTts && !kIsWeb) {
      try {
        await _configurePlayer();
        final file = await _cacheFileFor(chosenAccent, content);
        if (!file.existsSync() || (await file.length()) == 0) {
          final bytes = await EdgeTtsService.synthesizeMp3(
            text: content,
            accentId: chosenAccent,
            speechRate: _speechRate,
          );
          if (reqSeq != _speakSeq) return;
          if (bytes != null && bytes.isNotEmpty) {
            final tmp = File('${file.path}.tmp');
            await tmp.writeAsBytes(bytes, flush: true);
            await tmp.rename(file.path);
          }
        }
        if (reqSeq != _speakSeq) return;
        if (file.existsSync() && (await file.length()) > 0) {
          await _player.setVolume(1.0);
          await _player.setPlaybackRate((_speechRate / 0.48).clamp(0.7, 1.4));
          await _player.play(DeviceFileSource(file.path), volume: 1.0);
          return;
        }
      } catch (e) {
        debugPrint('Edge neural playback failed, falling back to offline TTS: $e');
      }
    }

    if (reqSeq != _speakSeq) return;
    await _speakOfflineFallback(content, chosenAccent);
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
      // Force max volume on every speak call (some OEM ROMs reset TTS volume silently).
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
