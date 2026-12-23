import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class GoogleTtsResult {
  final Uint8List? bytes;
  final String? error;
  final String sourceLabel;

  const GoogleTtsResult({
    this.bytes,
    this.error,
    required this.sourceLabel,
  });

  bool get ok => bytes != null && bytes!.isNotEmpty;
}

class GoogleTtsModelOption {
  final String id;
  final String label;
  final String subtitle;

  const GoogleTtsModelOption({
    required this.id,
    required this.label,
    required this.subtitle,
  });

  static const String defaultModel = 'wavenet';

  static const List<GoogleTtsModelOption> all = [
    GoogleTtsModelOption(
      id: 'wavenet',
      label: 'WaveNet（默认）',
      subtitle: '每月 400 万字符免费 · 自然流畅',
    ),
    GoogleTtsModelOption(
      id: 'neural2',
      label: 'Neural2（高清）',
      subtitle: '每月 100 万字符免费 · 更拟真',
    ),
  ];
}

class GoogleTtsVoiceOption {
  final String id;
  final String label;
  final String gender;

  const GoogleTtsVoiceOption({
    required this.id,
    required this.label,
    required this.gender,
  });
}

/// Official Google Cloud Text-to-Speech REST API client with HTTP proxy support.
/// Uses free-tier WaveNet (4M chars/month) and Neural2 (1M chars/month) English voices.
class GoogleTtsService {
  static const List<GoogleTtsVoiceOption> _gbWavenetVoices = [
    GoogleTtsVoiceOption(id: 'en-GB-Wavenet-A', label: '英式女声 A', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-GB-Wavenet-B', label: '英式男声 B', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-GB-Wavenet-C', label: '英式女声 C', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-GB-Wavenet-D', label: '英式男声 D', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-GB-Wavenet-F', label: '英式女声 F', gender: '女'),
  ];

  static const List<GoogleTtsVoiceOption> _usWavenetVoices = [
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-F', label: '美式女声 F', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-A', label: '美式男声 A', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-B', label: '美式男声 B', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-C', label: '美式女声 C', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-D', label: '美式男声 D', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-E', label: '美式女声 E', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-G', label: '美式女声 G', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-H', label: '美式女声 H', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-I', label: '美式男声 I', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-US-Wavenet-J', label: '美式男声 J', gender: '男'),
  ];

  static const List<GoogleTtsVoiceOption> _auWavenetVoices = [
    GoogleTtsVoiceOption(id: 'en-AU-Wavenet-A', label: '澳式女声 A', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-AU-Wavenet-B', label: '澳式男声 B', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-AU-Wavenet-C', label: '澳式女声 C', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-AU-Wavenet-D', label: '澳式男声 D', gender: '男'),
  ];

  static const List<GoogleTtsVoiceOption> _inWavenetVoices = [
    GoogleTtsVoiceOption(id: 'en-IN-Wavenet-A', label: '印式女声 A', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-IN-Wavenet-B', label: '印式男声 B', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-IN-Wavenet-C', label: '印式男声 C', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-IN-Wavenet-D', label: '印式女声 D', gender: '女'),
  ];

  static const List<GoogleTtsVoiceOption> _gbNeural2Voices = [
    GoogleTtsVoiceOption(id: 'en-GB-Neural2-A', label: '英式女声 A', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-GB-Neural2-B', label: '英式男声 B', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-GB-Neural2-C', label: '英式女声 C', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-GB-Neural2-D', label: '英式男声 D', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-GB-Neural2-F', label: '英式女声 F', gender: '女'),
  ];

  static const List<GoogleTtsVoiceOption> _usNeural2Voices = [
    GoogleTtsVoiceOption(id: 'en-US-Neural2-F', label: '美式女声 F', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-A', label: '美式男声 A', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-C', label: '美式女声 C', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-D', label: '美式男声 D', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-E', label: '美式女声 E', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-G', label: '美式女声 G', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-H', label: '美式女声 H', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-I', label: '美式男声 I', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-US-Neural2-J', label: '美式男声 J', gender: '男'),
  ];

  static const List<GoogleTtsVoiceOption> _auNeural2Voices = [
    GoogleTtsVoiceOption(id: 'en-AU-Neural2-A', label: '澳式女声 A', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-AU-Neural2-B', label: '澳式男声 B', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-AU-Neural2-C', label: '澳式女声 C', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-AU-Neural2-D', label: '澳式男声 D', gender: '男'),
  ];

  static const List<GoogleTtsVoiceOption> _inNeural2Voices = [
    GoogleTtsVoiceOption(id: 'en-IN-Neural2-A', label: '印式女声 A', gender: '女'),
    GoogleTtsVoiceOption(id: 'en-IN-Neural2-B', label: '印式男声 B', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-IN-Neural2-C', label: '印式男声 C', gender: '男'),
    GoogleTtsVoiceOption(id: 'en-IN-Neural2-D', label: '印式女声 D', gender: '女'),
  ];

  static List<GoogleTtsVoiceOption> voicesFor(String accentId, String modelId) {
    final isNeural2 = modelId == 'neural2';
    switch (accentId) {
      case 'en-US':
        return isNeural2 ? _usNeural2Voices : _usWavenetVoices;
      case 'en-AU':
        return isNeural2 ? _auNeural2Voices : _auWavenetVoices;
      case 'en-IN':
        return isNeural2 ? _inNeural2Voices : _inWavenetVoices;
      case 'en-GB':
      case 'en-GB-scotland':
      case 'en-IE':
      case 'en-SG':
      case 'en-ZA':
      default:
        return isNeural2 ? _gbNeural2Voices : _gbWavenetVoices;
    }
  }

  static String defaultVoiceForAccent(String accentId, String modelId) {
    final isNeural2 = modelId == 'neural2';
    switch (accentId) {
      case 'en-US':
        return isNeural2 ? 'en-US-Neural2-F' : 'en-US-Wavenet-F';
      case 'en-AU':
        return isNeural2 ? 'en-AU-Neural2-A' : 'en-AU-Wavenet-A';
      case 'en-IN':
        return isNeural2 ? 'en-IN-Neural2-A' : 'en-IN-Wavenet-A';
      case 'en-GB-scotland':
        return isNeural2 ? 'en-GB-Neural2-D' : 'en-GB-Wavenet-D';
      case 'en-IE':
        return isNeural2 ? 'en-GB-Neural2-C' : 'en-GB-Wavenet-C';
      case 'en-SG':
        return isNeural2 ? 'en-GB-Neural2-F' : 'en-GB-Wavenet-F';
      case 'en-ZA':
        return isNeural2 ? 'en-GB-Neural2-B' : 'en-GB-Wavenet-B';
      case 'en-GB':
      default:
        return isNeural2 ? 'en-GB-Neural2-A' : 'en-GB-Wavenet-A';
    }
  }

  static String resolveVoice(String accentId, String modelId, String? selectedVoice) {
    final list = voicesFor(accentId, modelId);
    if (selectedVoice != null && list.any((v) => v.id == selectedVoice)) {
      return selectedVoice;
    }
    return defaultVoiceForAccent(accentId, modelId);
  }

  static String _languageCodeFromVoice(String voiceName) {
    final match = RegExp(r'^([a-z]{2,3}-[A-Z]{2})').firstMatch(voiceName);
    return match?.group(1) ?? 'en-GB';
  }

  static double _speakingRate(double appSpeechRate) {
    return (appSpeechRate / 0.48).clamp(0.65, 1.45);
  }

  /// Normalizes user-entered HTTP proxy string (e.g. "http://127.0.0.1:10809" or "127.0.0.1:7890")
  /// into Dart HttpClient `PROXY host:port` directive.
  /// Returns null when blank (use system/VPN routing).
  static String? validateProxy(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('vless://') ||
        lower.startsWith('vmess://') ||
        lower.startsWith('trojan://') ||
        lower.startsWith('ss://')) {
      return 'UNSUPPORTED_NODE_URI';
    }
    if (lower.startsWith('socks5://') || lower.startsWith('socks://')) {
      return 'UNSUPPORTED_SOCKS';
    }
    final normalized = lower.startsWith('http://') || lower.startsWith('https://')
        ? trimmed
        : 'http://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty || uri.port <= 0) {
      return 'INVALID_PROXY';
    }
    return '${uri.host}:${uri.port}';
  }

  static Future<GoogleTtsResult> synthesizeMp3({
    required String text,
    required String accentId,
    required double speechRate,
    required String apiKey,
    String modelId = GoogleTtsModelOption.defaultModel,
    String? voiceNameOverride,
    String proxyUrl = '',
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final cleanText = text.trim();
    final cleanKey = apiKey.trim();
    if (cleanText.isEmpty) {
      return const GoogleTtsResult(sourceLabel: '', error: '文本为空');
    }
    if (cleanKey.isEmpty) {
      return const GoogleTtsResult(sourceLabel: '', error: 'MISSING_KEY');
    }

    final proxyHostPort = validateProxy(proxyUrl);
    if (proxyHostPort == 'UNSUPPORTED_NODE_URI') {
      return const GoogleTtsResult(
        sourceLabel: '',
        error: '请先在 v2rayNG/NekoBox 启动节点，此处填写本地 HTTP 代理（如 127.0.0.1:10809）或留空走系统 VPN',
      );
    }
    if (proxyHostPort == 'UNSUPPORTED_SOCKS') {
      return const GoogleTtsResult(
        sourceLabel: '',
        error: '暂请填写 HTTP 代理端口（如 v2rayNG 的 10809 或 Clash 的 7890），或留空走系统 VPN',
      );
    }
    if (proxyHostPort == 'INVALID_PROXY') {
      return const GoogleTtsResult(
        sourceLabel: '',
        error: '代理地址格式无效，示例：127.0.0.1:10809',
      );
    }

    final voiceName = resolveVoice(accentId, modelId, voiceNameOverride);
    final languageCode = _languageCodeFromVoice(voiceName);
    final url = Uri.https(
      'texttospeech.googleapis.com',
      '/v1/text:synthesize',
      {'key': cleanKey},
    );

    final payload = jsonEncode({
      'input': {'text': cleanText},
      'voice': {
        'languageCode': languageCode,
        'name': voiceName,
      },
      'audioConfig': {
        'audioEncoding': 'MP3',
        'speakingRate': _speakingRate(speechRate),
        'volumeGainDb': 14.0,
      },
    });

    final client = HttpClient()..connectionTimeout = timeout;
    if (proxyHostPort != null) {
      client.findProxy = (_) => 'PROXY $proxyHostPort';
    }

    try {
      final request = await client.postUrl(url).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.write(payload);
      final response = await request.close().timeout(timeout);
      final body = await response.transform(utf8.decoder).join().timeout(timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(body);
        if (decoded is Map && decoded['audioContent'] is String) {
          final bytes = base64Decode(decoded['audioContent'] as String);
          if (bytes.length > 256) {
            return GoogleTtsResult(
              bytes: bytes,
              sourceLabel: 'Google TTS ($voiceName)',
            );
          }
        }
        return const GoogleTtsResult(
          sourceLabel: '',
          error: 'Google TTS 返回音频数据为空',
        );
      }

      if (response.statusCode == 400 ||
          response.statusCode == 401 ||
          response.statusCode == 403) {
        return GoogleTtsResult(
          sourceLabel: '',
          error: 'API Key 无效或未启用 Text-to-Speech API (HTTP ${response.statusCode})',
        );
      }

      return GoogleTtsResult(
        sourceLabel: '',
        error: 'Google TTS 请求失败 (HTTP ${response.statusCode})',
      );
    } on TimeoutException {
      return const GoogleTtsResult(
        sourceLabel: '',
        error: '连接 Google 超时，请检查代理或开启系统 VPN',
      );
    } catch (e) {
      debugPrint('Google TTS error: $e');
      return const GoogleTtsResult(
        sourceLabel: '',
        error: '网络异常，请检查代理设置或系统 VPN',
      );
    } finally {
      client.close(force: true);
    }
  }
}
