import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../domain/models.dart';

class AudioService {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  List<Map<String, String>> _voices = const [];

  double _speechRate = 0.48;
  String _currentAccentId = AccentOption.defaultAccentId;

  String get currentAccentId => _currentAccentId;
  double get speechRate => _speechRate;

  Future<void> init({String? accentId, double? speechRate}) async {
    if (accentId != null) _currentAccentId = accentId;
    if (speechRate != null) _speechRate = speechRate;
    if (_initialized) return;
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
      _initialized = true;
    } catch (e) {
      debugPrint('AudioService init warning: $e');
    }
  }

  Future<void> setAccent(String accentId) async {
    _currentAccentId = accentId;
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.3, 0.72);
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
    await init();
    final accent = AccentOption.byId(accentId ?? _currentAccentId);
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
      await _tts.setPitch(accent.pitch.clamp(0.75, 1.3));
      await _tts.setSpeechRate((_speechRate + accent.rateOffset).clamp(0.28, 0.75));
      await _tts.speak(content);
    } catch (e) {
      debugPrint('TTS speak error: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
