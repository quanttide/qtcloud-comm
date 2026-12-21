// 身份云客户端：账号密码换令牌。
//
// 端点（qtcloud-auth，OAuth2 password 模式）：
//   GET  /healthz       预热账号系统，冷启动先在这里发生
//   POST /oauth/token  form: grant_type=password&username=&password=
//   → {"access_token": "...", "token_type": "Bearer", ...}
// 返回的 token 用于访问 provider 的写接口（Authorization: Bearer）。
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// 登录失败：把人话文案带出来，页面直接显示。
class AuthException implements Exception {
  /// 构造错误。
  const AuthException(this.message);

  /// 给人看的错误文案。
  final String message;

  @override
  String toString() => message;
}

/// 身份云客户端：只管登录换令牌，不存状态。
class AuthClient {
  /// 构造客户端。
  ///
  /// `retryDelays` 是临时失败后的等待序列；不传用默认值，测试传空列表或
  /// `Duration.zero` 避免真等。
  AuthClient({
    required this.baseUrl,
    http.Client? client,
    this.retryDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 3),
      Duration(seconds: 5),
      Duration(seconds: 8),
    ],
    this.requestTimeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  /// 身份云基址，形如 `https://api.quanttide.com/qtcloud-auth`。
  final String baseUrl;

  /// 临时失败后的等待序列。
  final List<Duration> retryDelays;

  /// 单次请求超时。
  final Duration requestTimeout;

  final http.Client _client;

  String get _base => baseUrl.replaceAll(RegExp(r'/+$'), '');

  /// 预热账号系统：登录页打开就调一次，把冷启动挡在用户提交之前。
  ///
  /// 尽力而为，不抛错；失败由登录时的重试兜着。
  Future<void> warmUp() async {
    final uri = Uri.parse('$_base/healthz');
    for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
      try {
        final res = await _client.get(uri).timeout(requestTimeout);
        if (res.statusCode == 200 || !_isTransient(res.statusCode)) {
          return;
        }
      } on TimeoutException {
        // 冷启动还没完，继续等下一轮。
      } on http.ClientException {
        // 网络抖动，继续等下一轮。
      }
      if (attempt < retryDelays.length) {
        await Future<void>.delayed(retryDelays[attempt]);
      }
    }
  }

  /// 账号密码登录，返回 access token。
  ///
  /// 账号系统冷启动时会先回 502/503/504 或超时：自动重试并回调
  /// `onStatus` 给页面提示；重试用完才报「暂时不可用」，不把 504 露给用户。
  Future<String> login({
    required String username,
    required String password,
    void Function(String status)? onStatus,
  }) async {
    final uri = Uri.parse('$_base/oauth/token');
    for (var attempt = 0; ; attempt++) {
      http.Response? res;
      try {
        res = await _client
            .post(
              uri,
              body: {
                'grant_type': 'password',
                'username': username,
                'password': password,
              },
              headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            )
            .timeout(requestTimeout);
      } on TimeoutException {
        // 超时同样按临时失败处理。
      } on http.ClientException {
        // 网络失败同样按临时失败处理。
      }

      if (res != null) {
        if (res.statusCode == 200) {
          return _parseToken(res.body);
        }
        if (!_isTransient(res.statusCode)) {
          throw AuthException('登录失败（${res.statusCode}）：${_message(res.body)}');
        }
      }

      if (attempt >= retryDelays.length) {
        throw const AuthException('账号系统暂时不可用，请稍后重试');
      }
      onStatus?.call('账号系统正在唤醒，请稍候…');
      await Future<void>.delayed(retryDelays[attempt]);
    }
  }

  String _parseToken(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const AuthException('登录响应不是对象');
    }
    final token = decoded['access_token'];
    if (token is! String || token.isEmpty) {
      throw const AuthException('登录响应缺少 access_token');
    }
    return token;
  }

  bool _isTransient(int status) => status == 429 || status >= 500;

  /// 从错误体里取 `error_description` 或 `error`，取不到给原文。
  String _message(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        for (final key in const ['error_description', 'error', 'message']) {
          final value = decoded[key];
          if (value is String && value.isNotEmpty) {
            return value;
          }
        }
      }
    } on FormatException {
      // 不是 JSON 就给原文，不掩盖服务端的说法。
    }
    return body.isEmpty ? '无响应体' : body;
  }
}
