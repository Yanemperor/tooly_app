import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:io';
import 'data.dart';
import 'account.dart';
import 'storage.dart';

class ShareError implements Exception {
  const ShareError(this.message, [this.code]);
  final String message;
  final int? code;
}

Future<RowData> snapshot(
  Storage store,
  List<RowData> rows,
  RowData settings,
) async {
  final photos = <String, String>{};
  for (final id in store.images(rows)) {
    photos[id] = base64Encode(await store.image(id).readAsBytes());
  }
  return {'version': 1, 'rows': rows, 'photos': photos, 'settings': settings};
}

// Never reuse a remote image name as a local path or overwrite an active photo.
Future<List<RowData>> installSnapshot(
  Storage store,
  RowData doc,
  List<RowData> old,
  Future<void> Function(File) check,
) async {
  final staged = <File>[];
  final ids = <String, String>{};
  try {
    final rows = validate(doc);
    final photos = doc['photos'] as RowData;
    for (final id in store.images(rows)) {
      final file = store.image(ids[id] = newId());
      staged.add(file);
      await file.writeAsBytes(base64Decode(photos[id] as String), flush: true);
      await check(file);
    }
    for (final row in rows) {
      if (row['kind'] == 1 && row['image'] != '') {
        row['image'] = ids[row['image']];
      }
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
  ]) async {
    if (!kDebugMode && !client.options.baseUrl.startsWith('https://')) {
      throw const ShareError('共享服务需要 HTTPS');
    }
    try {
      final token = await account.session(viewer!);
      final res = await client.post(
        action,
        data: {...body, 'viewer': viewer, if (link != null) 'id': link.id},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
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
            : (rows, prefs) async {
              if (prefs['id'] != link.id) throw const ShareError('请先刷新共享数据');
              final result = await request('write', {
                'revision': prefs['revision'],
                'data': await snapshot(store, rows, prefs),
              }, link);
              return {...prefs, 'revision': result['revision'] as int};
            };
  }
}
