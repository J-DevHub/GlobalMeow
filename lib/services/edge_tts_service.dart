import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Synthesizes high-clarity neural speech MP3 audio via Microsoft Edge Read Aloud WS
/// without requiring a backend server or API key.
class EdgeTtsService {
  static const String _trustedClientToken = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
  static const String _secMsGecVersion = '1-130.0.2849.68';
  static const String _wssBase =
      'wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1';

  /// Distinct neural voices for every accent option in GlobalMeow.
  static const Map<String, String> voiceByAccentId = {
    'en-GB': 'en-GB-SoniaNeural',
    'en-US': 'en-US-AriaNeural',
    'en-GB-scotland': 'en-GB-RyanNeural',
    'en-IN': 'en-IN-NeerjaNeural',
    'en-AU': 'en-AU-NatashaNeural',
    'ja-JP': 'ja-JP-NanamiNeural',
    'en-IE': 'en-IE-EmilyNeural',
    'en-SG': 'en-SG-LunaNeural',
    'en-ZA': 'en-ZA-LeahNeural',
  };

  static String voiceForAccent(String accentId) {
    return voiceByAccentId[accentId] ?? 'en-GB-SoniaNeural';
  }

  /// Generates the Edge Sec-MS-GEC anti-replay token derived from rounded Windows epoch ticks.
  static String generateSecMsGec() {
    const double winEpochOffset = 11644473600;
    double ticks = DateTime.now().toUtc().millisecondsSinceEpoch / 1000.0 + winEpochOffset;
    ticks -= ticks % 300;
    ticks *= 1e7;
    final strToHash = '${ticks.toInt()}$_trustedClientToken';
    return sha256.convert(utf8.encode(strToHash)).toString().toUpperCase();
  }

  static String _randomHex(int bytes) {
    final rng = Random.secure();
    return List.generate(bytes, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _formatRatePercent(double appSpeechRate) {
    // App speechRate default is 0.48 (~0%). Range 0.32..0.68 -> -30%..+40%.
    final pct = ((appSpeechRate - 0.48) * 180).round().clamp(-40, 50);
    return pct >= 0 ? '+$pct%' : '$pct%';
  }

  /// Synthesizes [text] into raw MP3 bytes for the given [accentId].
  /// Returns null on timeout or network/protocol failure so caller can fall back gracefully.
  static Future<Uint8List?> synthesizeMp3({
    required String text,
    required String accentId,
    required double speechRate,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return null;

    WebSocket? socket;
    try {
      final connectionId = _randomHex(16);
      final gec = generateSecMsGec();
      final uri =
          '$_wssBase?TrustedClientToken=$_trustedClientToken'
          '&Sec-MS-GEC=$gec'
          '&Sec-MS-GEC-Version=$_secMsGecVersion'
          '&ConnectionId=$connectionId';

      socket = await WebSocket.connect(
        uri,
        headers: const {
          'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36 Edg/130.0.0.0',
        },
      ).timeout(timeout);

      final timestamp = DateTime.now().toUtc().toIso8601String();
      final configMessage =
          'X-Timestamp:$timestamp\r\n'
          'Content-Type:application/json; charset=utf-8\r\n'
          'Path:speech.config\r\n\r\n'
          '{"context":{"synthesis":{"audio":{"metadataoptions":'
          '{"sentenceBoundaryEnabled":"false","wordBoundaryEnabled":"false"},'
          '"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}';
      socket.add(configMessage);

      final requestId = _randomHex(16);
      final voice = voiceForAccent(accentId);
      final langMatch = RegExp(r'^([a-z]{2}-[A-Z]{2})').firstMatch(voice);
      final xmlLang = langMatch?.group(1) ?? 'en-GB';
      final rateStr = _formatRatePercent(speechRate);
      final ssml =
          "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='$xmlLang'>"
          "<voice name='$voice'>"
          "<prosody pitch='+0Hz' rate='$rateStr' volume='+10%'>"
          '${_escapeXml(clean)}'
          '</prosody></voice></speak>';

      final ssmlMessage =
          'X-RequestId:$requestId\r\n'
          'Content-Type:application/ssml+xml\r\n'
          'X-Timestamp:$timestamp\r\n'
          'Path:ssml\r\n\r\n'
          '$ssml';
      socket.add(ssmlMessage);

      final audioBuilder = BytesBuilder(copy: false);
      final completer = Completer<Uint8List?>();

      final timer = Timer(timeout, () {
        if (!completer.isCompleted) completer.complete(null);
      });

      final sub = socket.listen(
        (dynamic event) {
          if (event is String) {
            if (event.contains('Path:turn.end')) {
              timer.cancel();
              if (!completer.isCompleted) {
                final bytes = audioBuilder.toBytes();
                completer.complete(bytes.isEmpty ? null : bytes);
              }
            }
          } else if (event is List<int>) {
            if (event.length <= 2) return;
            final headerLen = (event[0] << 8) | event[1];
            final payloadStart = 2 + headerLen;
            if (payloadStart >= event.length) return;
            final headerText = utf8.decode(
              event.sublist(2, payloadStart),
              allowMalformed: true,
            );
            if (headerText.contains('Path:audio')) {
              audioBuilder.add(event.sublist(payloadStart));
            }
          }
        },
        onError: (Object err) {
          timer.cancel();
          debugPrint('EdgeTTS stream error: $err');
          if (!completer.isCompleted) completer.complete(null);
        },
        onDone: () {
          timer.cancel();
          if (!completer.isCompleted) {
            final bytes = audioBuilder.toBytes();
            completer.complete(bytes.isEmpty ? null : bytes);
          }
        },
        cancelOnError: true,
      );

      final result = await completer.future;
      await sub.cancel();
      return result;
    } catch (e) {
      debugPrint('EdgeTTS synthesize failed: $e');
      return null;
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }
}
