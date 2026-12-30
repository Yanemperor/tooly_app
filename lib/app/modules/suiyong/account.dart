import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AccountError implements Exception {
  const AccountError(this.message, [this.code]);
  final String message;
  final int? code;
}

class RyuAccount {
  RyuAccount({Dio? client})
    : _client =
          client ??
          Dio(
            BaseOptions(
              baseUrl: 'https://api.ryulink.xyz/app-api/ryulink/',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              followRedirects: false,
            ),
          );

  final Dio _client;
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'ryulink.session';
  // Public Logto Native application ID for both email challenge and session.
  static const _appId = 's2kwpnl37dcxld2wwnwvu';
  String? userId;
  Future<String> session(String expected) async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || userId != expected) {
      throw const AccountError('请重新登录', 401);
    }
    return token;
  }

  String? email;
  String? nickname;
  bool _loaded = false;
  bool get hasSnapshot => _loaded;
  Future<void>? _restoring;
  int _revision = 0;
  DateTime? resendAt;
  String? sentTo;
  int codeLength = 6;

  Future<Map> _request(
    String path, {
    Map? body,
    String? token,
    bool get = false,
  }) async {
    try {
      final response = await _client.request(
        path,
        data: body,
        options: Options(
          method: get ? 'GET' : 'POST',
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        ),
      );
      final result = response.data;
      if (result is Map) {
        final code = result['code'];
        if (code != 0) {
          final msg = result['msg'];
          throw AccountError(switch (code) {
            40032 => '验证码无效或已过期',
            40033 => '请输入正确的邮箱',
            42932 => '操作过于频繁，请稍后再试',
            401 => '登录已过期，请重新登录',
            _ =>
              msg is String && msg.isNotEmpty && msg.length < 80
                  ? msg
                  : '请求失败，请稍后重试',
          }, code is int ? code : null);
        }
        if (path == 'session/logout') return {};
        if (result['data'] is Map) return result['data'];
      }
      throw const AccountError('登录服务返回异常');
    } on DioException catch (e) {
      throw AccountError('无法连接龙联，请检查网络后重试', e.response?.statusCode);
    }
  }

  Future<void> send(String address) async {
    final data = await _request(
      'auth/email/send-code',
      body: {'email': address, 'appId': _appId},
    );
    if (data['success'] != true) throw const AccountError('验证码发送失败');
    final n = data['codeLength'];
    codeLength = n is int && n >= 4 && n <= 8 ? n : 6;
    sentTo = address;
    resendAt = DateTime.now().add(const Duration(seconds: 60));
  }

  Future<String> _installation() async {
    const key = 'ryulink.installation';
    final saved = await _storage.read(key: key);
    if (saved != null) return saved;
    final random = Random.secure();
    final suffix =
        List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
    final id = '$_appId.$suffix';
    await _storage.write(key: key, value: id);
    return id;
  }

  void _profile(Map data, [String? fallback]) {
    final user = data['user'];
    if (user is! Map) throw const AccountError('无法获取账号信息');
    userId = user['id']?.toString();
    email = user['email'] as String? ?? fallback ?? '';
    nickname = user['nickname'] as String?;
    _loaded = true;
  }

  Future<void> login(String address, String code) async {
    final data = await _request(
      'auth/email/login',
      body: {
        'email': address,
        'appId': _appId,
        'code': code,
        'installationId': await _installation(),
      },
    );
    final token = data['token'];
    if (token is! String || !token.startsWith('rys_') || data['user'] is! Map) {
      throw const AccountError('登录凭证无效');
    }
    _invalidateRestore();
    await _storage.write(key: _tokenKey, value: token);
    _profile(data, address);
    sentTo = null;
  }

  // Share the request across rapid tab switches. A login or logout supersedes it.
  Future<void> restore() {
    final revision = _revision;
    return _restoring ??= _restore(revision).whenComplete(() {
      if (revision == _revision) _restoring = null;
    });
  }

  void _invalidateRestore() {
    _revision++;
    _restoring = null;
  }

  Future<void> _restore(int revision) async {
    final token = await _storage.read(key: _tokenKey);
    if (revision != _revision) return;
    if (token == null) {
      _signedOut();
      return;
    }
    try {
      final data = await _request('auth/me', token: token, get: true);
      if (revision == _revision) _profile(data);
    } on AccountError catch (e) {
      if (revision != _revision) return;
      if (e.code != 401) rethrow;
      await _storage.delete(key: _tokenKey);
      if (revision == _revision) _signedOut();
    }
  }

  void _signedOut() {
    userId = email = nickname = null;
    _loaded = true;
  }

  Future<void> logout() async {
    _invalidateRestore();
    final token = await _storage.read(key: _tokenKey);
    await _storage.delete(key: _tokenKey);
    _signedOut();
    if (token != null) {
      try {
        await _request('session/logout', token: token);
      } on AccountError catch (e) {
        if (e.code != 401) throw const AccountError('已退出本机，未能确认服务器会话已注销');
      }
    }
  }
}
