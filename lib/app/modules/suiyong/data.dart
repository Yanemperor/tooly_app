import 'dart:math';
import 'package:lunar/lunar.dart';

part 'vitamin_plan.dart';

typedef RowData = Map<String, dynamic>;
const targets = ['不打开', '闲鱼', '微信', '支付宝', '自定义'];
const methods = ['自动', '微信', '支付宝', '浏览器'];
const schemes = {'闲鱼': 'fleamarket://', '微信': 'weixin://', '支付宝': 'alipay://'};
const nodes = ['提前一个月', '提前一周', '生日当天'];
const tabs = ['文案', '照片', '朋友', '记录'];
const feedingKind = 3;
const leftPumpKind = 4;
const rightPumpKind = 5;
bool isPumpKind(int kind) => kind == leftPumpKind || kind == rightPumpKind;
const defaultMilkMl = 30;
int milkStep(int kind) => isPumpKind(kind) ? 1 : 10;
String newId() =>
    List.generate(
      16,
      (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
final _rng = Random.secure();
RowData fresh(int kind) => {
  'kind': kind,
  if (kind == feedingKind || isPumpKind(kind)) 'milkMl': defaultMilkMl,
  'id': newId(),
  'name': '',
  'updated': 0,
  'order': 0,
  'pin': false,
  'text': '',
  'once': false,
  'target': targets.first,
  'url': '',
  'image': '',
  'rebuilt': false,
  'method': methods.first,
  'note': '',
  'birthday': false,
  'lunar': false,
  'leap': false,
  'year': '',
  'month': '',
  'day': '',
  'notify': true,
  for (final n in nodes) n: true,
  'minute': 540,
};

bool photoUrl(String value) {
  final text = value.trim();
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !uri.hasScheme ||
      uri.userInfo.isNotEmpty ||
      uri.scheme == 'data' ||
      RegExp(r'\s').hasMatch(text)) {
    return false;
  }
  if (['http', 'https'].contains(uri.scheme)) return webLink(text);
  return text.contains('://') &&
      uri.hasAuthority &&
      uri.host.isNotEmpty &&
      custom(text);
}

bool webLink(String s) {
  final u = Uri.tryParse(s);
  return u != null &&
      ['https', 'http'].contains(u.scheme) &&
      u.host.isNotEmpty &&
      u.userInfo.isEmpty &&
      !s.contains(RegExp(r'[\s\\]'));
}

bool custom(String s) {
  final u = Uri.tryParse(s);
  return u != null &&
      u.hasScheme &&
      !s.contains(RegExp(r'\s')) &&
      !['file', 'data', 'javascript', 'blob', 'about'].contains(u.scheme) &&
      (['http', 'https'].contains(u.scheme)
          ? webLink(s)
          : s.length > u.scheme.length + 1);
}

String? invalid(RowData r) {
  if (r['name'].trim().isEmpty) return '请填写标题或姓名';
  switch (r['kind']) {
    case 0:
      if (r['text'].trim().isEmpty) return '请填写文案内容';
      if (!targets.contains(r['target']) ||
          r['target'] == '自定义' && !custom(r['url'])) {
        return '请填写有效的跳转地址';
      }
    case 1:
      if (!(r['rebuilt'] && r['image'] == '') && !validId(r['image']) ||
          !methods.contains(r['method'])) {
        return '请选择照片和打开方式';
      }
    case 2:
      if (r['minute'] < 0 || r['minute'] >= 1440) return '提醒时间无效';
      if (!r['birthday']) return null;
      final y = int.tryParse(r['year']),
          m = int.tryParse(r['month']),
          d = int.tryParse(r['day']);
      if (r['year'] != '' && (y == null || y < 1 || y > DateTime.now().year)) {
        return '出生年份无效';
      }
      if (m == null || m < 1 || m > 12 || d == null || d < 1) return '请检查生日月日';
      if (r['lunar']) {
        if (d > 30 ||
            y != null &&
                (LunarYear.fromYear(
                          y,
                        ).getMonth(r['leap'] ? -m : m)?.getDayCount() ??
                        0) <
                    d) {
          return '该农历日期不存在';
        }
      } else if (d > DateTime.utc(y ?? 2000, m + 1, 0).day) {
        return '该公历日期不存在';
      }
    case feedingKind:
    case leftPumpKind:
    case rightPumpKind:
      final step = milkStep(r['kind']);
      if (r['milkMl'] < step || r['milkMl'] % step != 0) {
        return '奶量无效';
      }
      if (r['updated'] <= 0 || r['updated'] > 8640000000000000000) {
        return '记录时间无效';
      }
    default:
      return '未知类别';
  }
  return null;
}

bool validId(String s) => RegExp(r'^[0-9a-f]{32}$').hasMatch(s);
List<RowData> validate(dynamic doc) {
  if (doc is! RowData || doc['version'] != 1 || doc['rows'] is! List) {
    throw const FormatException();
  }
  final ids = <String>{};
  bool hasPlan = false;
  final base = fresh(0);
  final feeding = fresh(feedingKind);
  return (doc['rows'] as List).map((r) {
    if (r is RowData && r['kind'] == vitaminKind) {
      if (hasPlan || !validPlan(r) || !ids.add(r['id'])) {
        throw const FormatException();
      }
      hasPlan = true;
      return r;
    }
    final isFeeding = r is RowData && r['kind'] == feedingKind;
    final isPump = r is RowData && r['kind'] is int && isPumpKind(r['kind']);
    final schema = isFeeding || isPump ? feeding : base;
    if (isFeeding) r.putIfAbsent('milkMl', () => defaultMilkMl);
    // Older backups used the edit time as the only sort key.
    if (r is RowData) r.putIfAbsent('rebuilt', () => false);
    if (r is RowData && !r.containsKey('order')) {
      r['order'] = r['updated'];
    }
    if (r is! RowData ||
        r.length != schema.length ||
        schema.keys.any((k) => r[k].runtimeType != schema[k].runtimeType) ||
        !validId(r['id']) ||
        !ids.add(r['id']) ||
        invalid(r) != null) {
      throw const FormatException();
    }
    return r;
  }).toList();
}

// UTC represents calendar dates only. Build local wall times at scheduling time.
DateTime dateOnly(DateTime t) => DateTime.utc(t.year, t.month, t.day);
String ymd(DateTime d) => d.toIso8601String().split('T').first;
DateTime clamped(int y, int m, int d) =>
    DateTime.utc(y, m, min(d, DateTime.utc(y, m + 1, 0).day));
DateTime birthday(RowData r, int year) {
  final m = int.parse(r['month']), d = int.parse(r['day']);
  if (!r['lunar']) return clamped(year, m, d);
  final ly = LunarYear.fromYear(year);
  final month = (r['leap'] ? ly.getMonth(-m) : null) ?? ly.getMonth(m)!;
  final s = Solar.fromJulianDay(
    month.getFirstJulianDay() + min(d, month.getDayCount()) - 1,
  );
  return DateTime.utc(s.getYear(), s.getMonth(), s.getDay());
}

class BirthDates {
  final DateTime solar;
  final Lunar lunar;

  BirthDates.fromSolar(this.solar)
    : lunar = Solar.fromYmd(solar.year, solar.month, solar.day).getLunar();

  static BirthDates? fromRow(RowData row) {
    if (!row['birthday'] || row['year'] == '') return null;
    final y = int.tryParse(row['year']);
    final m = int.tryParse(row['month']);
    final d = int.tryParse(row['day']);
    if (y == null ||
        y < 1 ||
        y > DateTime.now().year ||
        m == null ||
        m < 1 ||
        m > 12 ||
        d == null ||
        d < 1 ||
        d > 31) {
      return null;
    }
    if (row['lunar']) {
      final month = LunarYear.fromYear(y).getMonth(row['leap'] ? -m : m);
      if (month == null || d > month.getDayCount()) return null;
      return BirthDates.fromSolar(birthday(row, y));
    }
    final date = DateTime.utc(y, m, d);
    return date.month == m ? BirthDates.fromSolar(date) : null;
  }

  String get label =>
      '公历 ${ymd(solar)}\n农历 ${lunar.getYear()}年${lunar.getMonthInChinese()}月${lunar.getDayInChinese()}';

  void apply(RowData row, {required bool useLunar}) {
    row.addAll({
      'birthday': true,
      'lunar': useLunar,
      'leap': useLunar && lunar.getMonth() < 0,
      'year': (useLunar ? lunar.getYear() : solar.year).toString(),
      'month': (useLunar ? lunar.getMonth().abs() : solar.month).toString(),
      'day': (useLunar ? lunar.getDay() : solar.day).toString(),
    });
  }
}

Iterable<DateTime> upcoming(RowData r, DateTime now) sync* {
  if (!r['birthday']) return;
  final today = dateOnly(now);
  for (int y = now.year - (r['lunar'] ? 1 : 0); y <= now.year + 2; y++) {
    final b = birthday(r, y);
    if (!b.isBefore(today)) yield b;
  }
}

List<RowData> reminders(List<RowData> rows, DateTime now, {DateTime? signed}) {
  final results = <RowData>[];
  if (signed != null) {
    final at = DateTime(signed.year, signed.month, signed.day + 6, 9);
    if (at.isAfter(now)) {
      results.add({
        'id': 'signature',
        'at': at.millisecondsSinceEpoch,
        'body': '按记录日期估算，明天可能需要续签。请备份并检查签名。',
      });
    }
  }
  for (final r in rows) {
    if (r['kind'] != 2 || !r['notify']) continue;
    for (final b in upcoming(r, now).take(2)) {
      final dates = [
        clamped(b.year, b.month - 1, b.day),
        b.subtract(const Duration(days: 7)),
        b,
      ];
      for (int i = 0; i < 3; i++) {
        if (!r[nodes[i]]) continue;
        final d = dates[i];
        final int t = r['minute'];
        final at = DateTime(d.year, d.month, d.day, t ~/ 60, t % 60);
        if (at.isAfter(now)) {
          results.add({
            'id': '${r['id']}.${ymd(b)}.$i',
            'at': at.millisecondsSinceEpoch,
            'body': '${['一个月后', '下周', '今天'][i]}是${r['name']}的生日（${ymd(b)}）',
          });
        }
      }
    }
  }
  results.sort((a, b) {
    final c = a['at'].compareTo(b['at']);
    return c == 0 ? a['id'].compareTo(b['id']) : c;
  });
  return results;
}
