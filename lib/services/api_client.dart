import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 不绑定后端响应结构。decode 负责校验业务状态和解析数据，失败时抛出异常。
class ApiClient {
  ApiClient({
    String baseUrl = const String.fromEnvironment('API_BASE_URL'),
    this.token,
    this.onUnauthorized,
    HttpClientAdapter? adapter,
  }) {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !(uri.scheme == 'https' || (kDebugMode && uri.scheme == 'http'))) {
      throw ArgumentError('请配置有效的 API_BASE_URL，正式环境必须使用 HTTPS');
    }
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
        followRedirects: false,
      ),
    );
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  final String? Function()? token;
  final void Function()? onUnauthorized;
  late final Dio _dio;

  Future<T> request<T>(
    String path, {
    String method = 'GET',
    required T Function(Object? data) decode,
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    Object? body,
    CancelToken? cancelToken,
  }) async {
    final uri = Uri.parse(path);
    if (uri.hasScheme ||
        uri.hasAuthority ||
        !path.startsWith('/') ||
        path.contains(r'\') ||
        uri.hasFragment) {
      throw ArgumentError('仅支持以 / 开头的站内路径');
    }
    final accessToken = token?.call();
    final requestHeaders = <String, dynamic>{
      ...?headers,
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };
    late final Response<Object?> response;
    try {
      response = await _dio.request<Object?>(
        path,
        queryParameters: query,
        data: body,
        cancelToken: cancelToken,
        options: Options(method: method, headers: requestHeaders),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 &&
          accessToken != null &&
          accessToken.isNotEmpty &&
          accessToken == token?.call()) {
        onUnauthorized?.call();
      }
      rethrow;
    }
    return decode(response.data);
  }

  void close() => _dio.close(force: true);
}
