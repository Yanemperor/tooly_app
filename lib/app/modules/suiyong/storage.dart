import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'data.dart';

class Storage {
  Storage(this.dir, {this.channel});
  final Directory dir;
  File get index => File('${dir.path}/suiyong.json');
  File image(String id) => File('${dir.path}/$id.jpg');
  Set<String> images(List<RowData> rows) =>
      rows
          .where((r) => r['kind'] == 1 && r['image'] != '')
          .map<String>((r) => r['image'])
          .toSet();
  final MethodChannel? channel;
  RowData settings = {};
  Future<RowData> Function(List<RowData>, RowData)? upload;
  String signature = '';
  String backupStatus = '暂无备份';
  bool backupFailed = false;

  Future<List<RowData>> load() async {
    if (await index.exists()) {
      final doc = jsonDecode(await index.readAsString());
      final rows = validate(doc);
      settings = doc['settings'] as RowData? ?? {};
      for (final id in images(rows)) {
        if (!await image(id).exists()) throw const FormatException();
      }
      // An explicit clear must win even if the last Keychain write failed.
      if (rows.isNotEmpty || doc['cleared'] == true || channel == null) {
        await backup(rows);
        return rows;
      }
    }
    final bytes = await channel?.invokeMethod<Uint8List>('readBackup');
    if (bytes == null) return [];
    final doc = jsonDecode(utf8.decode(gzip.decode(bytes)));
    final rows = validate(doc);
    final saved = doc['signature'] as String;
    final staged = <File>[];
    try {
      for (final r in rows.where((r) => r['kind'] == 1)) {
        r['rebuilt'] = true;
        r['image'] = '';
        if (r['text'] == '') continue;
        final jpg = await channel!.invokeMethod<Uint8List>('makeQR', r['text']);
        if (jpg == null || jpg.isEmpty) continue;
        final file = image(r['image'] = newId());
        staged.add(file);
        await file.writeAsBytes(jpg, flush: true);
      }
      if (signature.isEmpty && saved.isNotEmpty) {
        await channel!.invokeMethod('signed', saved);
        signature = saved;
      }
      await _saveIndex(rows);
      backupStatus = '已从钥匙串恢复';
      return rows;
    } catch (_) {
      for (final file in staged) {
        await discard(file);
      }
      rethrow;
    }
  }

  Future<void> backup(List<RowData> rows) async {
    if (channel == null) return;
    try {
      final json = jsonEncode({
        'version': 1,
        'rows': rows,
        'signature': signature,
      });
      final bytes = Uint8List.fromList(gzip.encode(utf8.encode(json)));
      await channel!.invokeMethod<void>('writeBackup', bytes);
      backupFailed = false;
      backupStatus = '已备份到本机钥匙串';
    } catch (_) {
      backupFailed = true;
      backupStatus = '本机已保存，钥匙串备份失败，点按重试';
    }
  }

  Future<void> _saveIndex(List<RowData> rows, [RowData? prefs]) async {
    final tmp = File('${index.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 1,
        'rows': rows,
        'cleared': rows.isEmpty,
        'settings': prefs ?? settings,
      }),
      flush: true,
    );
    await tmp.rename(index.path);
  }

  Future<void> commit(List<RowData> rows, List<RowData> old) async {
    await save(rows, old, settings);
  }

  Future<void> save(
    List<RowData> rows,
    List<RowData> old,
    RowData prefs,
  ) async {
    final confirmed = await upload?.call(rows, prefs);
    await install(rows, old, confirmed ?? prefs);
  }

  Future<void> install(
    List<RowData> rows,
    List<RowData> old,
    RowData prefs,
  ) async {
    await _saveIndex(rows, prefs);
    settings = prefs;
    await backup(rows);
    for (final id in images(old).difference(images(rows))) {
      await discard(image(id));
    }
  }

  // A length-prefixed manifest followed by original files, one at a time.
  Future<void> export(File out, List<RowData> rows) async {
    final sizes = {for (final id in images(rows)) id: await image(id).length()};
    final bytes = utf8.encode(
      jsonEncode({'version': 1, 'rows': rows, 'sizes': sizes}),
    );
    if (bytes.length > 64 * 1024 * 1024) throw const FormatException();
    final sink = out.openWrite();
    try {
      sink.add((ByteData(8)..setUint64(0, bytes.length)).buffer.asUint8List());
      sink.add(bytes);
      for (final id in sizes.keys) {
        await sink.addStream(image(id).openRead());
      }
    } finally {
      await sink.close();
    }
  }

  Future<bool> restore(
    File src,
    List<RowData> old,
    Future<void> Function(File) check,
    Future<bool> Function(int) confirm,
  ) async {
    final input = await src.open();
    final staged = <String, String>{};
    var accepted = false;
    try {
      final len = ByteData.sublistView(await input.read(8)).getUint64(0);
      if (len < 1 || len > await input.length() || len > 64 * 1024 * 1024) {
        throw const FormatException();
      }
      final doc = jsonDecode(utf8.decode(await input.read(len)));
      final rows = validate(doc);
      final sizes = doc['sizes'] as RowData;
      final keys = images(rows);
      if (keys.length != sizes.length || !keys.containsAll(sizes.keys)) {
        throw const FormatException();
      }
      var pos = 8 + len;
      for (final key in sizes.keys) {
        final size = sizes[key] as int;
        if (size <= 0 || pos + size > await input.length()) {
          throw const FormatException();
        }
        final file = image(staged[key] = newId());
        await src.openRead(pos, pos + size).pipe(file.openWrite());
        await check(file);
        pos += size;
      }
      if (pos != await input.length()) throw const FormatException();
      for (final r in rows) {
        if (r['kind'] == 1 && r['image'] != '') {
          r['image'] = staged[r['image']]!;
        }
      }
      if (!await confirm(rows.length)) return false;
      await commit(rows, old);
      accepted = true;
      old
        ..clear()
        ..addAll(rows);
      return true;
    } finally {
      await input.close();
      if (!accepted) {
        for (final id in staged.values) {
          await discard(image(id));
        }
      }
    }
  }
}

Future<void> discard(File f) async {
  try {
    await f.delete();
  } on FileSystemException {
    /* already removed or unavailable */
  }
}
