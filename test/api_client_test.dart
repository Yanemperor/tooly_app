import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tooly_app/services/api_client.dart';

class _Adapter implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  int status = 200;
  void Function()? beforeResponse;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    beforeResponse?.call();
    return ResponseBody.fromString(
      '[]',
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Adapter adapter;
  late ApiClient client;
  String? token;
  var unauthorized = 0;

  setUp(() {
    adapter = _Adapter();
    token = 'first';
    unauthorized = 0;
    client = ApiClient(
      baseUrl: 'https://example.test',
      adapter: adapter,
      token: () => token,
      onUnauthorized: () {
        unauthorized++;
        token = null;
      },
    );
  });
  tearDown(() => client.close());

  test('临时请求头和旧凭证不会污染后续请求', () async {
    await client.request('/one', headers: {'X-Test': 'once'}, decode: (v) => v);
    token = null;
    final data = await client.request('/two', decode: (v) => v);
    expect(data, isEmpty);
    expect(adapter.calls.first.headers['Authorization'], 'Bearer first');
    expect(adapter.calls.first.headers['X-Test'], 'once');
    expect(adapter.calls.last.headers.containsKey('X-Test'), isFalse);
    expect(adapter.calls.last.headers.containsKey('Authorization'), isFalse);
  });

  test('绝对地址与跨域路径在发送之前拒绝', () async {
    for (final path in [
      'https://other.test',
      '//other.test',
      r'/\other.test',
    ]) {
      await expectLater(
        client.request(path, decode: (v) => v),
        throwsArgumentError,
      );
    }
    expect(adapter.calls, isEmpty);
  });

  test('HTTP 错误和业务解析错误保留原异常', () async {
    adapter.status = 500;
    await expectLater(
      client.request('/', decode: (v) => v),
      throwsA(isA<DioException>()),
    );
    adapter.status = 200;
    await expectLater(
      client.request<int>('/', decode: (_) => throw const FormatException()),
      throwsFormatException,
    );
  });

  test('旧请求的 401 不会清除新凭证，当前请求的 401 通知调用方', () async {
    adapter.status = 401;
    adapter.beforeResponse = () => token = 'new';
    await expectLater(
      client.request('/', decode: (v) => v),
      throwsA(isA<DioException>()),
    );
    expect(unauthorized, 0);
    adapter.beforeResponse = null;
    await expectLater(
      client.request('/', decode: (v) => v),
      throwsA(isA<DioException>()),
    );
    expect(unauthorized, 1);
    expect(token, isNull);
  });
}
