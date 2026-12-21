import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class AzureTtsResult {
  final Uint8List? bytes;
  final String? error;
  final String sourceLabel;

  const AzureTtsResult({
    this.bytes,
    this.error,
    required this.sourceLabel,
  });

  bool get ok => bytes != null && bytes!.isNotEmpty;
}

class AzureRegionOption {
  final String id;
  final String label;
  final String subtitle;

  const AzureRegionOption({
    required this.id,
    required this.label,
    required this.subtitle,
  });

  static const String defaultRegion = 'eastasia';

  static const List<AzureRegionOption> all = [
    AzureRegionOption(
      id: 'eastasia',
      label: 'eastasia · 东亚（香港）',
      subtitle: '大陆直连延迟低（推荐）',
    ),
    AzureRegionOption(
      id: 'southeastasia',
      label: 'southeastasia · 东南亚',
      subtitle: '新加坡节点',
    ),
    AzureRegionOption(
      id: 'japaneast',
      label: 'japaneast · 日本东部',
      subtitle: '东京节点',
    ),
    AzureRegionOption(
      id: 'eastus',
      label: 'eastus · 美国东部',
      subtitle: 'Global 默认常用',
    ),
    AzureRegionOption(
      id: 'westus2',
      label: 'westus2 · 美国西部 2',
      subtitle: '俄勒冈节点',
    ),
    AzureRegionOption(
      id: 'chinaeast2',
      label: 'chinaeast2 · 中国东部 2',
      subtitle: 'Azure 中国（世纪互联）',
    ),
  ];
}

/// Official Microsoft Azure Speech REST TTS client.
/// Free F0 tier includes 500,000 neural characters/month with genuine global accents.
class AzureTtsService {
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

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _formatRatePercent(double appSpeechRate) {
    final pct = ((appSpeechRate - 0.48) * 180).round().clamp(-40, 50);
    return pct >= 0 ? '+$pct%' : '$pct%';
  }

  static Uri _endpointForRegion(String region) {
    final clean = region.trim().toLowerCase();
    final isChinaCloud = clean.startsWith('china');
    final host = isChinaCloud
        ? '$clean.tts.speech.azure.cn'
        : '$clean.tts.speech.microsoft.com';
    return Uri.https(host, '/cognitiveservices/v1');
  }

  static Future<AzureTtsResult> synthesizeMp3({
    required String text,
    required String accentId,
    required double speechRate,
    required String apiKey,
    required String region,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final cleanText = text.trim();
    final cleanKey = apiKey.trim();
    final cleanRegion = region.trim().isEmpty ? AzureRegionOption.defaultRegion : region.trim();

    if (cleanText.isEmpty) {
      return const AzureTtsResult(sourceLabel: '', error: '文本为空');
    }
    if (cleanKey.isEmpty) {
      return const AzureTtsResult(sourceLabel: '', error: 'MISSING_KEY');
    }

    final voice = voiceForAccent(accentId);
    final langMatch = RegExp(r'^([a-z]{2}-[A-Z]{2})').firstMatch(voice);
    final xmlLang = langMatch?.group(1) ?? 'en-GB';
    final rateStr = _formatRatePercent(speechRate);

    final ssml =
        "<speak version='1.0' xml:lang='$xmlLang'>"
        "<voice xml:lang='$xmlLang' name='$voice'>"
        "<prosody rate='$rateStr' volume='+10%'>"
        '${_escapeXml(cleanText)}'
        '</prosody></voice></speak>';

    try {
      final res = await http
          .post(
            _endpointForRegion(cleanRegion),
            headers: {
              'Ocp-Apim-Subscription-Key': cleanKey,
              'Content-Type': 'application/ssml+xml',
              'X-Microsoft-OutputFormat': 'audio-24khz-48kbitrate-mono-mp3',
              'User-Agent': 'GlobalMeow',
            },
            body: ssml,
          )
          .timeout(timeout);

      if (res.statusCode == 200 && res.bodyBytes.length > 256) {
        return AzureTtsResult(
          bytes: res.bodyBytes,
          sourceLabel: 'Azure 神经语音 ($voice)',
        );
      }

      if (res.statusCode == 401 || res.statusCode == 403) {
        return const AzureTtsResult(
          sourceLabel: '',
          error: 'Azure Key 无效或与区域不匹配',
        );
      }

      return AzureTtsResult(
        sourceLabel: '',
        error: 'Azure Speech 请求失败 (HTTP ${res.statusCode})',
      );
    } catch (e) {
      debugPrint('Azure TTS error: $e');
      return const AzureTtsResult(
        sourceLabel: '',
        error: '网络异常，请检查连接或区域设置',
      );
    }
  }
}
