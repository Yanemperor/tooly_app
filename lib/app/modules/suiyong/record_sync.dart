part of 'share_data.dart';

const _resources = [
  'texts',
  'photos',
  'friends',
  'feedings',
  'pumpings',
  'pumpings',
  'vitamin-plans',
];
const _milk = ['feedingSettings', 'pumpingSettings'];

// Local paths, photo bytes and synchronization metadata never enter the API.
RowData _flatten(List<RowData> rows, RowData prefs) {
  final result = <String, dynamic>{};
  for (final source in snapshot(rows, {})['rows']) {
    final row = RowData.of(source);
    final id = row['id'];
    if (row['kind'] == vitaminKind) {
      final history = row.remove('history') as RowData;
      for (final entry in history.entries) {
        result['vitamin-records:${id}_${entry.key}'] = entry.value;
      }
    }
    result['${_resources[row['kind']]}:$id'] = row;
  }
  for (final name in _milk) {
    if (prefs[name] != null) result['settings:$name'] = prefs[name];
  }
  final permissions = prefs['permissions'] as RowData?;
  permissions?.forEach((key, value) {
    if (key == 'excluded') {
      for (final id in value) {
        result['item-permissions:$id'] = true;
      }
    } else {
      result['permissions:$key'] = value;
    }
  });
  return result;
}

List<RowData> _diff(RowData before, RowData after) => [
  for (final key in {...before.keys, ...after.keys})
    if (before[key] is Map && after[key] is Map
        ? !mapEquals(before[key] as Map, after[key] as Map)
        : before[key] != after[key])
      {
        'resource': key.split(':').first,
        'id': key.split(':').last,
        'value': after[key],
      },
];

String _key(RowData row) => "${row['resource']}:${row['id']}";

List<RowData> initialOperations(List<RowData> rows, RowData prefs) => [
  for (final item in _diff({}, _flatten(rows, prefs))) {...item, 'version': 0},
];

RowData initialSettings(
  List<RowData> operations,
  RowData prefs,
  String id,
  String viewer,
) => {
  ...prefs,
  'id': id,
  'revision': 1,
  'syncViewer': viewer,
  'versions': <String, dynamic>{for (final op in operations) _key(op): 1},
};

extension RecordSync on Shares {
  bool initialized(RowData prefs, ShareLink link) =>
      prefs['id'] == link.id &&
      prefs['syncViewer'] == viewer &&
      prefs['versions'] is RowData;

  Future<RowData> changes(
    ShareLink link,
    RowData prefs, {
    bool reset = false,
  }) => request(
    'v2/sync/changes',
    {'after': !reset && initialized(prefs, link) ? prefs['revision'] : 0},
    link,
    'GET',
  );

  Future<void> flush(Storage store, List<RowData> rows, ShareLink link) async {
    if (!initialized(store.settings, link)) return;
    final pending = List<RowData>.from(store.settings['pending'] ?? []);
    final versions = RowData.of(store.settings['versions']);
    while (pending.isNotEmpty) {
      final job = pending.first;
      final operations = <RowData>[
        for (final item in job['items'])
          {...item as RowData, 'version': versions[_key(item)] ?? 0},
      ];
      final first = operations.first;
      final batch = operations.length > 1;
      final method =
          batch
              ? 'POST'
              : first['value'] == null
              ? 'DELETE'
              : first['version'] == 0
              ? 'POST'
              : 'PUT';
      final path =
          batch
              ? 'sync/batch'
              : method == 'POST'
              ? first['resource']
              : "${first['resource']}/${first['id']}";
      final result = await request(
        'v2/$path',
        batch ? {'operations': operations} : first,
        link,
        method,
        job['op'],
      );
      final seq = result['changeSeq'] as int;
      for (final item in operations) {
        if (item['value'] == null) {
          versions.remove(_key(item));
        } else {
          versions[_key(item)] = seq;
        }
      }
      pending.removeAt(0);
      // Only a pull may advance the cursor. Other writers may have committed
      // between our last pull and this acknowledgement.
      await store.checkpoint(rows, {
        ...store.settings,
        'versions': RowData.of(versions),
        'pending': pending.toList(),
      });
    }
  }

  Future<void> saveChanges(
    Storage store,
    ShareLink link,
    List<RowData> rows,
    List<RowData> old,
    RowData prefs,
  ) async {
    final prior = store.settings;
    if (!initialized(prior, link)) throw const ShareError('请先刷新共享数据');
    final items = _diff(_flatten(old, prior), _flatten(rows, prefs));
    final queue = List<RowData>.from(prior['pending'] ?? []);
    if (items.isNotEmpty) queue.add({'op': newId(), 'items': items});
    final staged = {...prior, ...prefs, 'pending': queue};
    await store.checkpoint(rows, staged);
    if (queue.length == 1 && items.isNotEmpty) {
      try {
        await flush(store, rows, link);
      } on ShareError catch (e) {
        if ([400, 401, 403, 409, 413, 422].contains(e.code)) {
          await store.checkpoint(old, prior);
          rethrow;
        }
        // Timeout or uncertain delivery. Replay the same operation ID.
      }
    }
    await store.finishInstall(rows, old);
  }

  Future<RowData?> download(
    Storage target,
    List<RowData> old,
    ShareLink link,
    RowData? page, {
    bool reset = false,
  }) async {
    if (!reset && target.hasPending && initialized(target.settings, link)) {
      await flush(target, old, link);
      page = null;
    }
    final prefs = target.settings;
    var result = page ?? await changes(link, prefs, reset: reset);
    if (result['reset'] == false &&
        result['nextCursor'] == prefs['revision'] &&
        result['hasMore'] == false) {
      return null;
    }
    final values = _flatten(old, prefs);
    final versions = RowData.of(prefs['versions'] ?? <String, dynamic>{});
    var cursor = prefs['revision'] as int? ?? 0;
    while (true) {
      if (result['reset'] == true) {
        versions.clear();
        values.clear();
        (result['permissions'] as RowData?)?.forEach(
          (k, v) => values['permissions:$k'] = v,
        );
      }
      for (final entry in result['changes']) {
        final key = _key(entry);
        if (entry['value'] == null) {
          values.remove(key);
          versions.remove(key);
        } else {
          values[key] = entry['value'];
          versions[key] = entry['version'] as int;
        }
      }
      final next = result['nextCursor'] as int;
      if (next <= cursor && result['reset'] != true) {
        throw const FormatException();
      }
      cursor = next;
      if (result['hasMore'] == false) break;
      result = await changes(link, {
        ...prefs,
        'revision': cursor,
        'versions': versions,
        'id': link.id,
        'syncViewer': viewer,
      });
    }
    final permissions = <String, dynamic>{};
    final excluded = <String>[];
    final rows = <String, RowData>{};
    final settings = <String, dynamic>{
      'id': link.id,
      'revision': cursor,
      'versions': versions,
      'syncViewer': viewer,
      for (final name in _milk) name: {'since': 0, 'minutes': 180},
    };
    values.forEach((key, value) {
      final parts = key.split(':');
      final id = parts.last;
      switch (parts.first) {
        case 'permissions':
          permissions[id] = value;
        case 'item-permissions':
          excluded.add(id);
        case 'settings':
          settings[id] = value;
        case 'vitamin-records':
          break;
        case 'vitamin-plans':
          rows[id] = {...value as RowData, 'history': <String, dynamic>{}};
        default:
          rows[id] = value as RowData;
      }
    });
    if (permissions.isNotEmpty) {
      settings['permissions'] = {...permissions, 'excluded': excluded};
    }
    values.forEach((key, value) {
      if (key.startsWith('vitamin-records:')) {
        final pair = key.split(':').last.split('_');
        rows[pair.first]!['history'][pair.last] = value;
      }
    });
    return {'version': 1, 'rows': rows.values.toList(), 'settings': settings};
  }
}
