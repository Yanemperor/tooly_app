import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:io';
import 'data.dart';
import 'account.dart';
import 'storage.dart';

part 'record_sync.dart';

class ShareError implements Exception {
  const ShareError(this.message, [this.code]);
  final String message;
  final int? code;
}

// Preserve the v1 envelope for older clients, but never send local files.
RowData snapshot(List<RowData> rows, RowData settings) => {
  'version': 1,
  'photos': <String, String>{},
  'settings': settings,
  'rows': [
    for (final row in rows)
      if (row['kind'] != 1)
        row
      else if (photoUrl(row['text']))
        {
          ...fresh(1),
          for (final key in ['id', 'name', 'updated', 'order', 'pin', 'method'])
            key: row[key],
          'text': (row['text'] as String).trim(),
          'rebuilt': true,
        },
  ],
};

Future<List<RowData>> installSnapshot(
  Storage store,
  RowData doc,
  List<RowData> old, {
  bool keepLocalPhotos = true,
}) async {
  final staged = <File>[];
  try {
    final rows = validate(doc);
    final local = {
      for (final r in old)
        if (r['kind'] == 1) r['id']: r,
    };
    final incoming = {for (final r in rows) r['id']};
    // Ignore legacy photo blobs and remote filenames. Only trust files
    // already associated with this record in the active local directory.
    for (final row in rows.where((r) => r['kind'] == 1)) {
      final prior = local[row['id']];
      if (prior != null &&
          prior['text'].trim() == row['text'].trim() &&
          prior['image'] != '' &&
          await store.image(prior['image']).exists()) {
        row['image'] = prior['image'];
        row['rebuilt'] = prior['rebuilt'];
      } else {
        row['image'] = '';
        row['rebuilt'] = true;
        if (photoUrl(row['text'])) await store.rebuildQr(row, staged);
      }
    }
    if (keepLocalPhotos) {
      rows.addAll(
        local.values.where(
          (r) => !photoUrl(r['text']) && !incoming.contains(r['id']),
        ),
      );
    }
    await store.install(rows, old, doc['settings'] as RowData);
    return rows;
  } catch (_) {
    for (final file in staged) {
      await discard(file);
    }
    rethrow;
  }
}

class ShareLink {
  ShareLink(this.id, this.email, {this.code});
  final String id, email;
  final String? code;
  factory ShareLink.from(Map m) {
    if (!validId(m['id'])) throw const FormatException();
    return ShareLink(m['id'], m['email'], code: m['code']);
  }
  RowData toJson() => {'id': id, 'email': email, 'code': code};
}

class Shares {
  Shares(this.account, {Dio? client})
    : client =
          client ??
          Dio(
            BaseOptions(
              baseUrl: const String.fromEnvironment(
                'SHARE_API_URL',
                defaultValue: 'https://api.ryulink.xyz/app-api/suiyong/',
              ),
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 30),
              followRedirects: false,
            ),
          );
  final RyuAccount account;
  String? viewer;
  final Dio client;
  static const vault = FlutterSecureStorage();
  static const key = 'suiyong.sharing.v1';
  ShareLink? mine;
  List<ShareLink> received = [];
  String? selected;
  ShareLink? get active =>
      selected == null ? mine : received.firstWhere((l) => l.id == selected);
  Future<void> restore() async {
    final raw = await vault.read(key: key);
    if (raw == null) return;
    final data = jsonDecode(raw);
    viewer = data['viewer'];
    mine = data['mine'] == null ? null : ShareLink.from(data['mine']);
    received =
        (data['received'] as List).map((m) => ShareLink.from(m)).toList();
    selected = data['selected'];
  }

  Future<void> persist(
    ShareLink? owner,
    List<ShareLink> links,
    String? selection,
  ) async {
    await vault.write(
      key: key,
      value: jsonEncode({
        'viewer': viewer,
        'mine': owner,
        'received': links,
        'selected': selection,
      }),
    );
    mine = owner;
    received = links;
    selected = selection;
  }

  Future<RowData> request(
    String action,
    RowData body, [
    ShareLink? link,
    String method = 'POST',
    String? op,
  ]) async {
    if (!kDebugMode && !client.options.baseUrl.startsWith('https://')) {
      throw const ShareError('共享服务需要 HTTPS');
    }
    try {
      final token = await account.session(viewer!);
      final api = action.startsWith('v2/');
      final res = await client.request(
        action,
        queryParameters: method == 'GET' ? body : null,
        data:
            method == 'GET'
                ? null
                : api
                ? body
                : {...body, 'viewer': viewer, if (link != null) 'id': link.id},
        options: Options(
          method: method,
          headers: {
            'Authorization': 'Bearer $token',
            if (api) 'X-Space-Id': link!.id,
            if (op != null) 'Idempotency-Key': op,
          },
        ),
      );
      if (res.data is! RowData) throw const ShareError('共享服务响应异常');
      return res.data as RowData;
    } on AccountError {
      throw const ShareError('请重新登录', 401);
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      throw ShareError(switch (code) {
        401 => '请重新登录',
        403 => '共享已关闭或访问权限已失效',
        404 => '共享码无效或已过期',
        409 => '其他人已修改数据，本次未保存。请回到首页刷新后重试',
        422 => '共享权限已变更，请返回首页刷新',
        413 => '共享数据超过服务容量限制',
        400 => '请检查邮箱、共享码或数据格式',
        _ => '共享同步未确认，请检查网络后刷新',
      }, code);
    }
  }

  void bind(Storage store, ShareLink? link) {
    store.upload =
        link == null
            ? null
            : (rows, old, prefs) => saveChanges(store, link, rows, old, prefs);
  }
}
