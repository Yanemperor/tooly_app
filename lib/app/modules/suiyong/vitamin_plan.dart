part of 'data.dart';

const vitaminKind = 6;

enum Vitamin {
  ad('维生素 AD 滴剂', 40),
  d2('维生素 D2 软胶囊', 30);

  const Vitamin(this.label, this.capacity);
  final String label;
  final int capacity;
  Vitamin get other => this == ad ? d2 : ad;
}

bool validPlan(RowData row) {
  bool date(dynamic s) {
    if (s is! String || s.length != 10) return false;
    final d = DateTime.tryParse('${s}T00:00:00Z');
    return d != null && ymd(d) == s;
  }

  bool drug(dynamic v) => Vitamin.values.any((e) => e.name == v);
  final history = row['history'];
  return row['id'] is String &&
      validId(row['id']) &&
      row['updated'] is int &&
      row['order'] is int &&
      date(row['birth']) &&
      date(row['start']) &&
      drug(row['first']) &&
      Vitamin.values.every(
        (v) =>
            row[v.name] is int && row[v.name] >= 0 && row[v.name] <= v.capacity,
      ) &&
      history is RowData &&
      history.entries.every((e) => date(e.key) && drug(e.value));
}

class VitaminPlan {
  VitaminPlan(this.row);
  factory VitaminPlan.create(DateTime birth, DateTime start, Vitamin first) =>
      VitaminPlan({
        'kind': vitaminKind,
        'id': newId(),
        'updated': 0,
        'order': 0,
        'birth': ymd(birth),
        'start': ymd(start),
        'first': first.name,
        for (final v in Vitamin.values) v.name: v.capacity,
        'history': <String, dynamic>{},
      });

  final RowData row;
  DateTime get birth => DateTime.parse("${row['birth']}T00:00:00Z");
  DateTime get end => clamped(birth.year + 2, birth.month, birth.day);
  RowData get history => row['history'];
  int stock(Vitamin v) => row[v.name];
  bool active(DateTime t) =>
      !dateOnly(t).isBefore(birth) && dateOnly(t).isBefore(end);
  Vitamin scheduled(DateTime t) {
    final first = Vitamin.values.byName(row['first']);
    final start = DateTime.parse("${row['start']}T00:00:00Z");
    return dateOnly(t).difference(start).inDays.isEven ? first : first.other;
  }

  VitaminPlan? confirm(DateTime t) {
    final v = scheduled(t);
    if (!active(t) || history.containsKey(ymd(t)) || stock(v) == 0) return null;
    return VitaminPlan({
      ...row,
      v.name: stock(v) - 1,
      'history': <String, dynamic>{...history, ymd(t): v.name},
    });
  }

  RowData? milestone(DateTime now) {
    final at = DateTime(end.year, end.month, end.day, 9);
    if (!at.isAfter(now)) return null;
    return {
      'id': 'vitamin.end',
      'at': at.millisecondsSinceEpoch,
      'body': '宝宝满两岁啦，维生素记录计划已结束。',
    };
  }

  Iterable<RowData> evenings(DateTime now) sync* {
    // Keep dated, non-repeating alerts so they stop even if the app is closed.
    for (int i = 0; i < 28; i++) {
      final day = DateTime.utc(now.year, now.month, now.day + i);
      if (!day.isBefore(end)) break;
      if (!active(day) || history.containsKey(ymd(day))) continue;
      final v = scheduled(day);
      for (final hour in [20, 22]) {
        final at = DateTime(day.year, day.month, day.day, hour);
        if (at.isAfter(now)) {
          yield {
            'id': 'vitamin.${ymd(day)}.$hour',
            'at': at.millisecondsSinceEpoch,
            'body': '今日计划 · ${v.label} 尚未确认，请核对实际服用情况，避免重复服用。',
          };
        }
      }
    }
  }
}
