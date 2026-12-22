import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import '../domain/models.dart';

class UpdaterService {
  static const String githubRepo = String.fromEnvironment(
    'GITHUB_REPO',
    defaultValue: 'J-DevHub/GlobalMeow',
  );

  static const String releaseServerEndpoint =
      'https://jdevhub.cccg.top/api/v1/apps/globalmeow/releases/latest?platform=android&channel=stable';

  /// Toggleable at build time so Play Store / App Store builds comply with store policy.
  static const bool enableSelfUpdate = bool.fromEnvironment(
    'ENABLE_SELF_UPDATE',
    defaultValue: true,
  );

  static const MethodChannel _methodChannel = MethodChannel('app.globalmeow/updater');
  static const EventChannel _progressChannel =
      EventChannel('app.globalmeow/updater_progress');

  static Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) return info.version;
    } catch (_) {}
    return '0.0.1';
  }

  static int compareSemver(String a, String b) {
    List<int> parse(String v) => v
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('-')
        .first
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();

    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static Future<UpdateCheckResult> checkLatestRelease() async {
    final current = await getCurrentVersion();
    final repoUrl = 'https://github.com/$githubRepo/releases';

    // 1. Prefer J-DevHub unified server endpoint (auto-synced with GitHub Releases, fast in China)
    try {
      final srvRes = await http
          .get(Uri.parse(releaseServerEndpoint))
          .timeout(const Duration(seconds: 8));
      if (srvRes.statusCode >= 200 && srvRes.statusCode < 300) {
        final data = jsonDecode(srvRes.body) as Map<String, dynamic>;
        final rel = data['release'];
        if (data['hasRelease'] == true && rel is Map<String, dynamic>) {
          final latest = (rel['version'] ?? '').toString().replaceFirst(RegExp(r'^[vV]'), '');
          final dlUrl = (rel['downloadUrl'] ?? '').toString();
          if (latest.isNotEmpty) {
            return UpdateCheckResult(
              hasRelease: true,
              hasUpdate: compareSemver(latest, current) > 0,
              currentVersion: current,
              latestVersion: latest,
              tagName: 'v$latest',
              notes: (rel['changelog'] ?? '').toString(),
              publishedAt: (rel['publishedAt'] ?? '').toString(),
              htmlUrl: repoUrl,
              assets: dlUrl.isNotEmpty
                  ? [
                      ReleaseAssetInfo(
                        name: 'GlobalMeow-v$latest-android.apk',
                        downloadUrl: dlUrl,
                        size: 0,
                      ),
                    ]
                  : const [],
            );
          }
        }
      }
    } catch (_) {
      // Fallback directly to GitHub Releases API below
    }

    final uri = Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest');

    final res = await http
        .get(
          uri,
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'GlobalMeow-App',
          },
        )
        .timeout(const Duration(seconds: 15));

    if (res.statusCode == 404) {
      return UpdateCheckResult(
        hasRelease: false,
        hasUpdate: false,
        currentVersion: current,
        latestVersion: current,
        tagName: 'v$current',
        notes: '',
        publishedAt: '',
        htmlUrl: repoUrl,
        assets: const [],
      );
    }

    if (res.statusCode == 403 || res.statusCode == 429) {
      // GitHub API unauthenticated IP rate limit (60 req/hr) is common on shared Wi-Fi/proxies.
      // Fallback to the public web redirect `/releases/latest` -> `/releases/tag/vX.Y.Z`.
      return _checkLatestReleaseViaWebRedirect(current, repoUrl);
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('检查更新失败 (HTTP ${res.statusCode})');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final tagName = (data['tag_name'] ?? '').toString();
    final latest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
    final assetsRaw = (data['assets'] as List?) ?? const [];
    final assets = assetsRaw
        .whereType<Map>()
        .map(
          (a) => ReleaseAssetInfo(
            name: (a['name'] ?? '').toString(),
            downloadUrl: (a['browser_download_url'] ?? '').toString(),
            size: (a['size'] is num) ? (a['size'] as num).toInt() : 0,
          ),
        )
        .toList();

    return UpdateCheckResult(
      hasRelease: true,
      hasUpdate: latest.isNotEmpty && compareSemver(latest, current) > 0,
      currentVersion: current,
      latestVersion: latest.isNotEmpty ? latest : current,
      tagName: tagName,
      notes: (data['body'] ?? '').toString(),
      publishedAt: (data['published_at'] ?? '').toString(),
      htmlUrl: (data['html_url'] ?? repoUrl).toString(),
      assets: assets,
    );
  }

  static Future<UpdateCheckResult> _checkLatestReleaseViaWebRedirect(
    String current,
    String repoUrl,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final uri = Uri.parse('https://github.com/$githubRepo/releases/latest');
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 15));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.userAgentHeader, 'GlobalMeow-App');
      final resp = await req.close().timeout(const Duration(seconds: 15));
      await resp.drain<void>();

      final location = resp.headers.value(HttpHeaders.locationHeader) ?? '';
      final match = RegExp(r'/releases/tag/([^/?#]+)').firstMatch(location);
      if (match != null) {
        final tagName = Uri.decodeComponent(match.group(1)!);
        final latest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
        final apkName = 'GlobalMeow_${tagName}_android.apk';
        final apkUrl =
            'https://github.com/$githubRepo/releases/download/$tagName/$apkName';
        return UpdateCheckResult(
          hasRelease: true,
          hasUpdate: latest.isNotEmpty && compareSemver(latest, current) > 0,
          currentVersion: current,
          latestVersion: latest.isNotEmpty ? latest : current,
          tagName: tagName,
          notes: '（GitHub API 限流，已通过备用通道检测到最新版本）',
          publishedAt: '',
          htmlUrl: 'https://github.com/$githubRepo/releases/tag/$tagName',
          assets: [
            ReleaseAssetInfo(
              name: apkName,
              downloadUrl: apkUrl,
              size: 0,
            ),
          ],
        );
      }

      if (resp.statusCode == 404) {
        return UpdateCheckResult(
          hasRelease: false,
          hasUpdate: false,
          currentVersion: current,
          latestVersion: current,
          tagName: 'v$current',
          notes: '',
          publishedAt: '',
          htmlUrl: repoUrl,
          assets: const [],
        );
      }

      throw Exception('检查更新失败 (HTTP 403，GitHub API 限流)');
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> downloadAndInstallApk(
    String apkUrl, {
    required void Function(int percent, String phase) onProgress,
  }) async {
    if (!Platform.isAndroid || !enableSelfUpdate) {
      throw Exception('当前平台或版本不支持应用内直接安装 APK');
    }

    final completer = Completer<void>();
    late StreamSubscription<dynamic> sub;
    sub = _progressChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Map) {
          final pct = (event['percent'] is num) ? (event['percent'] as num).toInt() : 0;
          final phase = (event['phase'] ?? 'downloading').toString();
          final error = event['error']?.toString();
          if (phase == 'error') {
            sub.cancel();
            if (!completer.isCompleted) {
              completer.completeError(Exception(error ?? '下载或安装失败'));
            }
            return;
          }
          onProgress(pct, phase);
          if (phase == 'installing') {
            sub.cancel();
            if (!completer.isCompleted) completer.complete();
          }
        }
      },
      onError: (Object err) {
        sub.cancel();
        if (!completer.isCompleted) completer.completeError(err);
      },
    );

    try {
      await _methodChannel.invokeMethod<void>('downloadAndInstall', {'url': apkUrl});
    } catch (e) {
      await sub.cancel();
      rethrow;
    }

    return completer.future;
  }
}
