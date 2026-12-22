import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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
    if (!isVip) return '免费版';
    switch (planCode) {
      case 'lifetime':
        return '永久 VIP';
      case 'vip_yearly':
        return '年度 VIP';
      case 'vip_monthly':
        return '月度 VIP';
      default:
        return 'VIP 会员';
    }
  }
}

class CloudUser {
  final String id;
  final String email;
  final String nickname;
  final String bio;
  final String avatarUrl;
  final String role;
  final bool leaderboardVisible;
  final CloudSubscription subscription;

  const CloudUser({
    required this.id,
    required this.email,
    required this.nickname,
    this.bio = '',
    this.avatarUrl = '',
    this.role = 'user',
    this.leaderboardVisible = true,
    this.subscription = const CloudSubscription(),
  });

  factory CloudUser.fromJson(Map<String, dynamic> json) {
    return CloudUser(
      id: (json['id'] ?? '').toString(),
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
  final String nickname;
  final String bio;
  final String avatarUrl;

  const SocialUser({
    required this.id,
    required this.nickname,
    this.bio = '',
    this.avatarUrl = '',
  });

  factory SocialUser.fromJson(Map<String, dynamic> json) {
    return SocialUser(
      id: (json['id'] ?? '').toString(),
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
  static const String defaultServerUrl = 'https://globalmeow.cccg.top';

  String _serverUrl = defaultServerUrl;
  String _accessToken = '';
  String _refreshToken = '';
  CloudUser? _user;
  int _syncCursor = 0;
  int _lastSyncAtMs = 0;
  bool _syncTtsKey = false;
  bool _autoSync = true;

  String get serverUrl => _serverUrl;
  String get accessToken => _accessToken;
  CloudUser? get user => _user;
  bool get isLoggedIn => _accessToken.isNotEmpty && _user != null;
  bool get isVip =>
      isLoggedIn && (_user!.subscription.isVip || _user!.role == 'admin');
  int get syncCursor => _syncCursor;
  int get lastSyncAtMs => _lastSyncAtMs;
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
    _accessToken = prefs.getString('cloud_access_token') ?? '';
    _refreshToken = prefs.getString('cloud_refresh_token') ?? '';
    _syncCursor = prefs.getInt('cloud_sync_cursor') ?? 0;
    _lastSyncAtMs = prefs.getInt('cloud_last_sync_ms') ?? 0;
    _syncTtsKey = prefs.getBool('cloud_sync_tts_key') ?? false;
    _autoSync = prefs.getBool('cloud_auto_sync') ?? true;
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cloud_access_token');
    await prefs.remove('cloud_refresh_token');
    await prefs.remove('cloud_user_json');
    await prefs.remove('cloud_sync_cursor');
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
        (data['error'] ?? '请求失败 (HTTP ${res.statusCode})').toString(),
        res.statusCode,
      );
    }
    return data;
  }

  Future<bool> _tryRefresh() async {
    try {
      final data = await _request(
        'POST',
        '/api/v1/auth/refresh',
        body: {'refreshToken': _refreshToken},
        auth: false,
      );
      final access = (data['accessToken'] ?? '').toString();
      final userJson = (data['user'] as Map?)?.cast<String, dynamic>();
      if (access.isNotEmpty && userJson != null) {
        await _saveSession(access, _refreshToken, userJson);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<String> sendEmailCode(String email, {String purpose = 'register'}) async {
    final data = await _request(
      'POST',
      '/api/v1/auth/send-code',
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
      '/api/v1/auth/register',
      body: {
        'email': email.trim(),
        'password': password,
        'code': code.trim(),
        'nickname': nickname.trim(),
        'deviceName': defaultTargetPlatform.name,
      },
    );
    final userJson = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(
      data['accessToken'].toString(),
      data['refreshToken'].toString(),
      userJson,
    );
    return _user!;
  }

  Future<CloudUser> login({required String email, required String password}) async {
    final data = await _request(
      'POST',
      '/api/v1/auth/login',
      body: {
        'email': email.trim(),
        'password': password,
        'deviceName': defaultTargetPlatform.name,
      },
    );
    final userJson = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(
      data['accessToken'].toString(),
      data['refreshToken'].toString(),
      userJson,
    );
    return _user!;
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _request(
      'POST',
      '/api/v1/auth/reset-password',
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
          '/api/v1/auth/logout',
          body: {'refreshToken': _refreshToken},
          auth: true,
        );
      }
    } catch (_) {}
    await _clearSession();
  }

  Future<CloudUser> fetchMe() async {
    final data = await _request('GET', '/api/v1/profile/me', auth: true);
    final userJson = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(_accessToken, _refreshToken, userJson);
    return _user!;
  }

  Future<int> redeemVipKey(String code) async {
    final data = await _request(
      'POST',
      '/api/v1/vip/redeem',
      body: {'code': code.trim().toUpperCase()},
      auth: true,
    );
    final userJson = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(_accessToken, _refreshToken, userJson);
    return (data['durationDays'] as num?)?.toInt() ?? 0;
  }

  Future<CloudUser> updateProfile({
    String? nickname,
    String? bio,
    bool? leaderboardVisible,
  }) async {
    final body = <String, dynamic>{};
    if (nickname != null) body['nickname'] = nickname.trim();
    if (bio != null) body['bio'] = bio.trim();
    if (leaderboardVisible != null) body['leaderboardVisible'] = leaderboardVisible;
    final data = await _request('PUT', '/api/v1/profile/me', body: body, auth: true);
    final userJson = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(_accessToken, _refreshToken, userJson);
    return _user!;
  }

  Future<CloudUser> uploadAvatar(Uint8List bytes, String filename) async {
    final uri = _uri('/api/v1/profile/avatar');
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
      throw CloudException((data['error'] ?? '上传头像失败').toString(), res.statusCode);
    }
    final userJson = (data['user'] as Map).cast<String, dynamic>();
    await _saveSession(_accessToken, _refreshToken, userJson);
    return _user!;
  }

  Future<Map<String, dynamic>> pushSync(List<Map<String, dynamic>> changes) {
    return _request(
      'POST',
      '/api/v1/sync/push',
      body: {
        'protocol_version': 1,
        'device_id': defaultTargetPlatform.name,
        'changes': changes,
      },
      auth: true,
    );
  }

  Future<Map<String, dynamic>> pullSync(int sinceSeq, {int limit = 500}) {
    return _request(
      'GET',
      '/api/v1/sync/pull',
      query: {'since_seq': '$sinceSeq', 'limit': '$limit'},
      auth: true,
    );
  }

  Future<List<SocialUser>> searchUsers(String query) async {
    final data = await _request(
      'GET',
      '/api/v1/social/search',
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
    final data = await _request('GET', '/api/v1/social/friends', auth: true);
    List<FriendshipItem> parse(String key) => ((data[key] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => FriendshipItem.fromJson(e.cast<String, dynamic>()))
        .toList();
    return (friends: parse('friends'), incoming: parse('incoming'), outgoing: parse('outgoing'));
  }

  Future<void> sendFriendRequest(String targetUserId) async {
    await _request(
      'POST',
      '/api/v1/social/friends/request',
      body: {'targetUserId': targetUserId},
      auth: true,
    );
  }

  Future<void> respondFriendRequest(String friendshipId, {required bool accept}) async {
    await _request(
      'POST',
      '/api/v1/social/friends/$friendshipId/respond',
      body: {'accept': accept},
      auth: true,
    );
  }

  Future<void> deleteFriend(String friendshipId) async {
    await _request('DELETE', '/api/v1/social/friends/$friendshipId', auth: true);
  }

  Future<List<LeaderboardEntry>> fetchLeaderboard({
    required String scope, // all | friends
    required String period, // daily | weekly | streak
    String langCode = 'en',
  }) async {
    final data = await _request(
      'GET',
      '/api/v1/social/leaderboard',
      query: {'scope': scope, 'period': period, 'lang_code': langCode},
      auth: true,
    );
    return ((data['items'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => LeaderboardEntry.fromJson(e.cast<String, dynamic>()))
        .toList();
  }
}
