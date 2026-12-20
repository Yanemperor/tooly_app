import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'data.dart';

class Storage {
  Storage(this.dir);
  final Directory dir;
  File get index => File('${dir.path}/suiyong.json');
  File image(String id) => File('${dir.path}/$id.jpg');
  Set<String> images(List<RowData> rows) =>
      rows.where((r) => r['kind'] == 1).map<String>((r) => r['image']).toSet();
  Future<List<RowData>> load() async {
    if (!await index.exists()) return [];
    final rows = validate(jsonDecode(await index.readAsString()));
    for (final id in images(rows)) {
      if (!await image(id).exists()) throw const FormatException();
    }
    return rows;
  }

  Future<void> commit(List<RowData> rows, List<RowData> old) async {
    final tmp = File('${index.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({'version': 1, 'rows': rows}),
      flush: true,
    );
    await tmp.rename(index.path);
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
        if (r['kind'] == 1) r['image'] = staged[r['image']]!;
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
