import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class CloudLegalDocs {
  final String privacyPolicy;
  final String accountDeletion;
  final String updatedAt;

  const CloudLegalDocs({
    required this.privacyPolicy,
    required this.accountDeletion,
    this.updatedAt = '',
  });

  factory CloudLegalDocs.fromJson(Map<String, dynamic> json) {
    return CloudLegalDocs(
      privacyPolicy: (json['privacyPolicy'] ?? '').toString(),
      accountDeletion: (json['accountDeletion'] ?? '').toString(),
      updatedAt: (json['updatedAt'] ?? '').toString(),
    );
  }
}

class CloudSubscription {
  final String planCode;
  final String status;
  final bool isVip;
  final int? expiresAtMs;

  const CloudSubscription({
    this.planCode = 'free',
    this.status = 'none',
    this.isVip = false,
    this.expiresAtMs,
  });

  factory CloudSubscription.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CloudSubscription();
    return CloudSubscription(
      planCode: (json['planCode'] ?? 'free').toString(),
      status: (json['status'] ?? 'none').toString(),
      isVip: json['isVip'] == true,
      expiresAtMs: (json['expiresAt'] is num) ? (json['expiresAt'] as num).toInt() : null,
    );
  }

  String get displayLabel {
    if (!isVip) return '普通用户';
    switch (planCode) {
      case 'lifetime':
        return '永久钻石';
      case 'vip_yearly':
        return '年度钻石';
      case 'vip_monthly':
        return '月度钻石';
      default:
        return '钻石会员';
    }
  }
}

class CloudUser {
  final String id;
  final String publicId;
  final String email;
  final String nickname;
  final String bio;
  final String avatarUrl;
  final String role;
  final bool leaderboardVisible;
  final CloudSubscription subscription;

  const CloudUser({
    required this.id,
    this.publicId = '',
    required this.email,
    required this.nickname,
    this.bio = '',
    this.avatarUrl = '',
    this.role = 'user',
    this.leaderboardVisible = true,
    this.subscription = const CloudSubscription(),
  });

  /// 优先展示服务端分配的 8 位纯数字 ID，兼容未升级服务端时回退到内部 id。
  String get displayId => publicId.isNotEmpty ? publicId : id;

  factory CloudUser.fromJson(Map<String, dynamic> json) {
    return CloudUser(
      id: (json['id'] ?? '').toString(),
      publicId: (json['publicId'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      nickname: (json['nickname'] ?? '').toString(),
      bio: (json['bio'] ?? '').toString(),
      avatarUrl: (json['avatarUrl'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      leaderboardVisible: json['leaderboardVisible'] != false,
      subscription: CloudSubscription.fromJson(
        json['subscription'] is Map<String, dynamic>
            ? json['subscription'] as Map<String, dynamic>
            : null,
      ),
    );
  }
}

class SocialUser {
  final String id;
  final String publicId;
  final String nickname;
  final String bio;
  final String avatarUrl;

  const SocialUser({
    required this.id,
    this.publicId = '',
    required this.nickname,
    this.bio = '',
    this.avatarUrl = '',
  });

  /// 优先展示 8 位纯数字 ID，方便加好友。
  String get displayId => publicId.isNotEmpty ? publicId : id;

  factory SocialUser.fromJson(Map<String, dynamic> json) {
    return SocialUser(
      id: (json['id'] ?? '').toString(),
      publicId: (json['publicId'] ?? '').toString(),
      nickname: (json['nickname'] ?? '').toString(),
      bio: (json['bio'] ?? '').toString(),
      avatarUrl: (json['avatarUrl'] ?? '').toString(),
    );
  }
}

class FriendshipItem {
  final String friendshipId;
  final String status;
  final SocialUser user;

  const FriendshipItem({
    required this.friendshipId,
    required this.status,
    required this.user,
  });

  factory FriendshipItem.fromJson(Map<String, dynamic> json) {
    return FriendshipItem(
      friendshipId: (json['friendshipId'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      user: SocialUser.fromJson((json['user'] as Map?)?.cast<String, dynamic>() ?? const {}),
    );
  }
}

class LeaderboardEntry {
  final int rank;
  final String userId;
  final String nickname;
  final String avatarUrl;
  final int score;
  final bool isVip;
  final bool isMe;

  const LeaderboardEntry({
    required this.rank,
    required this.userId,
    required this.nickname,
    this.avatarUrl = '',
    required this.score,
    this.isVip = false,
    this.isMe = false,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      rank: (json['rank'] is num) ? (json['rank'] as num).toInt() : 0,
      userId: (json['userId'] ?? '').toString(),
      nickname: (json['nickname'] ?? '').toString(),
      avatarUrl: (json['avatarUrl'] ?? '').toString(),
      score: (json['score'] is num) ? (json['score'] as num).toInt() : 0,
      isVip: json['isVip'] == true,
      isMe: json['isMe'] == true,
    );
  }
}

class CloudException implements Exception {
  final String message;
  final int statusCode;
  const CloudException(this.message, [this.statusCode = 0]);
  @override
  String toString() => message;
}

class CloudService {
  static const String defaultServerUrl = 'https://jdevhub.cccg.top';
  static const String appPrefix = '/api/v1/apps/globalmeow';

  String _serverUrl = defaultServerUrl;
  String _accessToken = '';
  String _refreshToken = '';
  CloudUser? _user;
  String _deviceId = '';
  int _syncCursor = 0;
  int _lastSyncAtMs = 0;
  int _lastPushAtMs = 0;
  bool _syncTtsKey = true;
  bool _autoSync = true;

  String get serverUrl => _serverUrl;
  String get accessToken => _accessToken;
  CloudUser? get user => _user;
  String get deviceId => _deviceId;
  bool get isLoggedIn => _accessToken.isNotEmpty && _user != null;
  bool get isVip =>
      isLoggedIn && (_user!.subscription.isVip || _user!.role == 'admin');
  int get syncCursor => _syncCursor;
  int get lastSyncAtMs => _lastSyncAtMs;
  int get lastPushAtMs => _lastPushAtMs;
  bool get syncTtsKey => _syncTtsKey;
  bool get autoSync => _autoSync;

  String fullAvatarUrl(String relativeOrAbs) {
    if (relativeOrAbs.isEmpty) return '';
    if (relativeOrAbs.startsWith('http://') || relativeOrAbs.startsWith('https://')) {
      return relativeOrAbs;
    }
    final base = _normalizeUrl(_serverUrl);
    if (base.isEmpty) return '';
    return '$base$relativeOrAbs';
  }

  static String _normalizeUrl(String raw) {
    var u = raw.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (u.isNotEmpty && !u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://$u';
    }
    return u;
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _serverUrl = defaultServerUrl;
    _deviceId = prefs.getString('cloud_device_id') ?? '';
    if (_deviceId.isEmpty) {
      final now = DateTime.now().microsecondsSinceEpoch;
      _deviceId = 'dev_${now.toRadixString(36)}_${(now ^ 0x5f3759df).toRadixString(36)}';
      await prefs.setString('cloud_device_id', _deviceId);
    }
    _accessToken = prefs.getString('cloud_access_token') ?? '';
    _refreshToken = prefs.getString('cloud_refresh_token') ?? '';
    _syncCursor = prefs.getInt('cloud_sync_cursor') ?? 0;
    _lastSyncAtMs = prefs.getInt('cloud_last_sync_ms') ?? 0;
    _lastPushAtMs = prefs.getInt('cloud_last_push_ms') ?? 0;
    _syncTtsKey = true;
    _autoSync = true;
    final cachedUser = prefs.getString('cloud_user_json');
    if (cachedUser != null && cachedUser.isNotEmpty) {
      try {
        _user = CloudUser.fromJson(jsonDecode(cachedUser) as Map<String, dynamic>);
      } catch (_) {}
    }
  }

  Future<void> setServerUrl(String url) async {
    _serverUrl = _normalizeUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cloud_server_url', _serverUrl);
  }

  Future<void> setSyncPreferences({bool? autoSync, bool? syncTtsKey}) async {
    final prefs = await SharedPreferences.getInstance();
    if (autoSync != null) {
      _autoSync = autoSync;
      await prefs.setBool('cloud_auto_sync', autoSync);
    }
    if (syncTtsKey != null) {
      _syncTtsKey = syncTtsKey;
      await prefs.setBool('cloud_sync_tts_key', syncTtsKey);
    }
  }

  Future<void> updateSyncCursor(int cursor) async {
    _syncCursor = cursor;
    _lastSyncAtMs = DateTime.now().millisecondsSinceEpoch;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('cloud_sync_cursor', _syncCursor);
    await prefs.setInt('cloud_last_sync_ms', _lastSyncAtMs);
  }

  Future<void> updateLastPushAt(int ms) async {
    _lastPushAtMs = ms;
    _lastSyncAtMs = ms;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('cloud_last_push_ms', _lastPushAtMs);
    await prefs.setInt('cloud_last_sync_ms', _lastSyncAtMs);
  }

  Future<void> _saveSession(String access, String refresh, Map<String, dynamic> userJson) async {
    _accessToken = access;
    if (refresh.isNotEmpty) _refreshToken = refresh;
    _user = CloudUser.fromJson(userJson);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cloud_access_token', _accessToken);
    await prefs.setString('cloud_refresh_token', _refreshToken);
    await prefs.setString('cloud_user_json', jsonEncode(userJson));
  }

  Future<void> _clearSession() async {
    _accessToken = '';
    _refreshToken = '';
    _user = null;
    _syncCursor = 0;
    _lastSyncAtMs = 0;
    _lastPushAtMs = 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cloud_access_token');
    await prefs.remove('cloud_refresh_token');
    await prefs.remove('cloud_user_json');
    await prefs.remove('cloud_sync_cursor');
    await prefs.remove('cloud_last_sync_ms');
    await prefs.remove('cloud_last_push_ms');
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = _normalizeUrl(_serverUrl);
    if (base.isEmpty) {
      throw const CloudException('请先填写同步服务器地址');
    }
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool auth = false,
    bool retried = false,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (auth && _accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_accessToken';
    }
    final uri = _uri(path, query);
    http.Response res;
    try {
      final encoded = body != null ? jsonEncode(body) : null;
      switch (method) {
        case 'POST':
          res = await http.post(uri, headers: headers, body: encoded).timeout(const Duration(seconds: 15));
          break;
        case 'PUT':
          res = await http.put(uri, headers: headers, body: encoded).timeout(const Duration(seconds: 15));
          break;
        case 'DELETE':
          res = await http.delete(uri, headers: headers, body: encoded).timeout(const Duration(seconds: 15));
          break;
        default:
          res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      }
    } catch (e) {
      throw CloudException('连接服务器失败，请检查地址与网络 ($e)');
    }

    if (res.statusCode == 401 && auth && !retried && _refreshToken.isNotEmpty) {
      final ok = await _tryRefresh();
      if (ok) {
        return _request(method, path, body: body, query: query, auth: true, retried: true);
      }
    }

    Map<String, dynamic> data = const {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {}

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw CloudException(
        (data['message'] ?? data['error'] ?? '请求失败 (HTTP ${res.statusCode})').toString(),
        res.statusCode,
      );
    }
    return data;
  }

  Map<String, dynamic> _normalizeUserJson(
    Map<String, dynamic> rawUser, {
    List<dynamic>? entitlements,
    Map<String, dynamic>? extProfile,
  }) {
    final avatarKey = (rawUser['avatarKey'] ?? '').toString();
    final avatarUrl = (rawUser['avatarUrl'] ?? '').toString().isNotEmpty
        ? rawUser['avatarUrl'].toString()
        : (avatarKey.isNotEmpty ? '/api/v1/media/$avatarKey' : '');

    Map<String, dynamic> sub = {
      'planCode': 'free',
      'status': 'none',
      'isVip': false,
      'expiresAt': null,
    };
    if (entitlements != null) {
      for (final item in entitlements.whereType<Map>()) {
        if (item['entitlementKey'] == 'vip' && item['status'] == 'active') {
          final expRaw = item['expiresAt'];
          int? expMs;
          bool active = true;
          if (expRaw != null && expRaw.toString().isNotEmpty) {
            final dt = DateTime.tryParse(expRaw.toString());
            if (dt != null) {
              expMs = dt.millisecondsSinceEpoch;
              active = dt.isAfter(DateTime.now().toUtc());
            }
          }
          sub = {
            'planCode': expMs == null ? 'lifetime' : (item['planCode'] ?? 'vip').toString(),
            'status': active ? 'active' : 'expired',
            'isVip': active,
            'expiresAt': expMs,
          };
          break;
        }
      }
    } else if (_user != null && _user!.id == rawUser['id']?.toString()) {
      sub = {
        'planCode': _user!.subscription.planCode,
        'status': _user!.subscription.status,
        'isVip': _user!.subscription.isVip,
        'expiresAt': _user!.subscription.expiresAtMs,
      };
    }

    return {
      'id': rawUser['id'] ?? '',
      'publicId': rawUser['publicId'] ?? '',
      'email': rawUser['email'] ?? '',
      'nickname': rawUser['nickname'] ?? '',
      'bio': extProfile?['bio'] ?? _user?.bio ?? '',
      'avatarUrl': avatarUrl,
      'role': 'user',
      'leaderboardVisible': extProfile?['leaderboardVisible'] ?? _user?.leaderboardVisible ?? true,
      'subscription': sub,
    };
  }

  Future<bool> _tryRefresh() async {
    try {
      final data = await _request(
        'POST',
        '$appPrefix/auth/refresh',
        body: {'refreshToken': _refreshToken},
        auth: false,
      );
      final access = (data['accessToken'] ?? '').toString();
      final nextRefresh = (data['refreshToken'] ?? _refreshToken).toString();
      if (access.isNotEmpty) {
        _accessToken = access;
        _refreshToken = nextRefresh;
        await fetchMe();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<String> sendEmailCode(String email, {String purpose = 'register'}) async {
    final data = await _request(
      'POST',
      '$appPrefix/auth/send-code',
      body: {'email': email.trim(), 'purpose': purpose},
    );
    return (data['message'] ?? '验证码已发送').toString();
  }

  Future<CloudUser> register({
    required String email,
    required String password,
    required String code,
    required String nickname,
  }) async {
    final data = await _request(
      'POST',
      '$appPrefix/auth/register',
      body: {
        'email': email.trim(),
        'password': password,
        'code': code.trim(),
        'nickname': nickname.trim(),
        'deviceName': defaultTargetPlatform.name,
      },
    );
    final rawUser = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(
      data['accessToken'].toString(),
      data['refreshToken'].toString(),
      _normalizeUserJson(rawUser, entitlements: const []),
    );
    return _user!;
  }

  Future<CloudUser> login({required String email, required String password}) async {
    final data = await _request(
      'POST',
      '$appPrefix/auth/login',
      body: {
        'email': email.trim(),
        'password': password,
        'deviceName': defaultTargetPlatform.name,
      },
    );
    final rawUser = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(
      data['accessToken'].toString(),
      data['refreshToken'].toString(),
      _normalizeUserJson(rawUser),
    );
    try {
      return await fetchMe();
    } catch (_) {
      return _user!;
    }
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _request(
      'POST',
      '$appPrefix/auth/reset-password',
      body: {
        'email': email.trim(),
        'code': code.trim(),
        'newPassword': newPassword,
      },
    );
  }

  Future<void> logout() async {
    try {
      if (_accessToken.isNotEmpty) {
        await _request(
          'POST',
          '$appPrefix/auth/logout',
          body: {'refreshToken': _refreshToken},
          auth: true,
        );
      }
    } catch (_) {}
    await _clearSession();
  }

  /// 永久删除当前账号及服务端全部关联数据（账号信息、云端同步进度、会员权益等）。
  Future<void> deleteAccount() async {
    await _request('DELETE', '$appPrefix/me', auth: true);
    await _clearSession();
  }

  /// 从服务端动态拉取本应用的《隐私政策》与《账号删除说明》。
  Future<CloudLegalDocs> fetchLegalDocs() async {
    final data = await _request('GET', '$appPrefix/legal', auth: false);
    return CloudLegalDocs.fromJson(data);
  }

  Future<CloudUser> fetchMe() async {
    final data = await _request('GET', '$appPrefix/me', auth: true);
    Map<String, dynamic>? extProfile;
    try {
      extProfile = await _request('GET', '$appPrefix/ext/profile', auth: true);
    } catch (_) {}
    final rawUser = (data['user'] as Map).cast<String, dynamic>();
    final entitlements = (data['entitlements'] as List?) ?? const [];
    final normalized = _normalizeUserJson(
      rawUser,
      entitlements: entitlements,
      extProfile: extProfile,
    );
    await _saveSession(_accessToken, _refreshToken, normalized);
    return _user!;
  }

  Future<int> redeemVipKey(String code) async {
    await _request(
      'POST',
      '$appPrefix/license/redeem',
      body: {'code': code.trim().toUpperCase()},
      auth: true,
    );
    await fetchMe();
    return 0;
  }

  Future<CloudUser> updateProfile({
    String? nickname,
    String? bio,
    bool? leaderboardVisible,
  }) async {
    if (nickname != null && nickname.trim().isNotEmpty) {
      await _request(
        'PUT',
        '$appPrefix/me',
        body: {'nickname': nickname.trim()},
        auth: true,
      );
    }
    if (bio != null || leaderboardVisible != null) {
      final extBody = <String, dynamic>{};
      if (bio != null) extBody['bio'] = bio.trim();
      if (leaderboardVisible != null) extBody['leaderboardVisible'] = leaderboardVisible;
      await _request(
        'PUT',
        '$appPrefix/ext/profile',
        body: extBody,
        auth: true,
      );
    }
    return fetchMe();
  }

  Future<CloudUser> uploadAvatar(Uint8List bytes, String filename) async {
    final uri = _uri('$appPrefix/me/avatar');
    final req = http.MultipartRequest('POST', uri);
    req.headers['Authorization'] = 'Bearer $_accessToken';
    req.files.add(http.MultipartFile.fromBytes('avatar', bytes, filename: filename));
    final streamed = await req.send().timeout(const Duration(seconds: 20));
    final res = await http.Response.fromStream(streamed);
    Map<String, dynamic> data = const {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {}
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw CloudException((data['message'] ?? data['error'] ?? '上传头像失败').toString(), res.statusCode);
    }
    return fetchMe();
  }

  Future<Map<String, dynamic>> pushSync(List<Map<String, dynamic>> changes) async {
    final records = changes.map((ch) {
      final ns = (ch['namespace'] ?? 'default').toString();
      final lang = (ch['lang_code'] ?? 'global').toString();
      final mergedNs = (lang.isNotEmpty && lang != 'global') ? '$ns:$lang' : ns;
      final payloadObj = ch['payload'];
      return {
        'namespace': mergedNs,
        'entityId': (ch['entity_id'] ?? '').toString(),
        'schemaVersion': (ch['schema_version'] as num?)?.toInt() ?? 1,
        'encryptionMode': 'server_v2',
        'payload': payloadObj is String ? payloadObj : jsonEncode(payloadObj ?? const {}),
        'meta': {'langCode': lang, 'legacyNamespace': ns},
        'deleted': ch['deleted'] == true,
      };
    }).toList();

    final res = await _request(
      'POST',
      '$appPrefix/sync/push',
      body: {'records': records},
      auth: true,
    );
    return {
      'ok': true,
      'accepted': res['accepted'] ?? records.length,
      'cursor': res['latestSeq'] ?? 0,
    };
  }

  Future<Map<String, dynamic>> pullSync(int sinceSeq, {int limit = 500}) async {
    final res = await _request(
      'GET',
      '$appPrefix/sync/pull',
      query: {'since': '$sinceSeq', 'limit': '$limit'},
      auth: true,
    );
    final rawRecords = (res['records'] as List?) ?? const [];
    final changes = rawRecords.whereType<Map>().map((rec) {
      final meta = (rec['meta'] as Map?)?.cast<String, dynamic>() ?? const {};
      final fullNs = (rec['namespace'] ?? '').toString();
      var ns = (meta['legacyNamespace'] ?? fullNs).toString();
      var lang = (meta['langCode'] ?? 'global').toString();
      if (!meta.containsKey('legacyNamespace') && fullNs.contains(':')) {
        final idx = fullNs.lastIndexOf(':');
        ns = fullNs.substring(0, idx);
        lang = fullNs.substring(idx + 1);
      }
      dynamic decodedPayload = const <String, dynamic>{};
      final rawPayload = (rec['payload'] ?? '').toString();
      if (rawPayload.isNotEmpty) {
        try {
          decodedPayload = jsonDecode(rawPayload);
        } catch (_) {
          decodedPayload = rawPayload;
        }
      }
      final updatedDt = DateTime.tryParse((rec['updatedAt'] ?? '').toString());
      return {
        'seq': rec['seq'] ?? 0,
        'namespace': ns,
        'lang_code': lang,
        'entity_id': rec['entityId'] ?? '',
        'updated_at': updatedDt?.millisecondsSinceEpoch ?? 0,
        'deleted': rec['deleted'] == true,
        'schema_version': rec['schemaVersion'] ?? 1,
        'payload': decodedPayload,
      };
    }).toList();

    return {
      'ok': true,
      'changes': changes,
      'cursor': res['nextSince'] ?? sinceSeq,
      'has_more': res['hasMore'] == true,
    };
  }

  /// Synthesizes MP3 audio via J-DevHub Server's VIP Cloud TTS proxy (no client proxy needed).
  Future<Uint8List> synthesizeCloudTts({
    required String text,
    required String accentId,
    required double speechRate,
    String voice = '',
    String model = '',
    bool retried = false,
  }) async {
    if (_accessToken.isEmpty) {
      throw const CloudException('请先登录账号', 401);
    }
    final uri = _uri('$appPrefix/tts/synthesize');
    final resp = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $_accessToken',
          },
          body: jsonEncode({
            'text': text,
            'accentId': accentId,
            'speechRate': speechRate,
            if (voice.isNotEmpty) 'voice': voice,
            if (model.isNotEmpty) 'model': model,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (resp.statusCode == 401 && !retried && _refreshToken.isNotEmpty) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        return synthesizeCloudTts(
          text: text,
          accentId: accentId,
          speechRate: speechRate,
          voice: voice,
          model: model,
          retried: true,
        );
      }
    }

    if (resp.statusCode >= 200 && resp.statusCode < 300 && resp.bodyBytes.isNotEmpty) {
      return resp.bodyBytes;
    }

    String msg = '云端语音合成失败 (${resp.statusCode})';
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map && decoded['message'] != null) {
        msg = decoded['message'].toString();
      }
    } catch (_) {}
    throw CloudException(msg, resp.statusCode);
  }

  Future<List<SocialUser>> searchUsers(String query) async {
    final data = await _request(
      'GET',
      '$appPrefix/ext/social/search',
      query: {'q': query.trim()},
      auth: true,
    );
    return ((data['users'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => SocialUser.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<({List<FriendshipItem> friends, List<FriendshipItem> incoming, List<FriendshipItem> outgoing})>
      listFriends() async {
    final data = await _request('GET', '$appPrefix/ext/social/friends', auth: true);
    List<FriendshipItem> parse(String key) => ((data[key] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => FriendshipItem.fromJson(e.cast<String, dynamic>()))
        .toList();
    return (friends: parse('friends'), incoming: parse('incoming'), outgoing: parse('outgoing'));
  }

  Future<void> sendFriendRequest(String targetUserId) async {
    await _request(
      'POST',
      '$appPrefix/ext/social/friends/request',
      body: {'targetUserId': targetUserId},
      auth: true,
    );
  }

  Future<void> respondFriendRequest(String friendshipId, {required bool accept}) async {
    await _request(
      'POST',
      '$appPrefix/ext/social/friends/$friendshipId/respond',
      body: {'action': accept ? 'accept' : 'reject'},
      auth: true,
    );
  }

  Future<void> deleteFriend(String friendshipId) async {
    await _request('DELETE', '$appPrefix/ext/social/friends/$friendshipId', auth: true);
  }

  Future<List<LeaderboardEntry>> fetchLeaderboard({
    required String scope, // all | friends
    required String period, // daily | weekly | streak
    String langCode = 'en',
  }) async {
    final data = await _request(
      'GET',
      '$appPrefix/ext/social/leaderboard',
      query: {'scope': scope, 'period': period, 'lang': langCode},
      auth: true,
    );
    final list = (data['entries'] as List?) ?? (data['items'] as List?) ?? const [];
    final myId = _user?.id ?? '';
    return list.whereType<Map>().map((raw) {
      final m = raw.cast<String, dynamic>();
      final score = (m['score'] is num)
          ? (m['score'] as num).toInt()
          : ((m['correctCount'] is num) ? (m['correctCount'] as num).toInt() : 0);
      return LeaderboardEntry.fromJson({
        ...m,
        'score': score,
        'isMe': m['isMe'] == true || m['userId']?.toString() == myId,
      });
    }).toList();
  }
}
