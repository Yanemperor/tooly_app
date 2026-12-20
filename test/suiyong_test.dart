import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:tooly_app/app/modules/suiyong/data.dart';
import 'package:tooly_app/app/modules/suiyong/home.dart';
import 'package:tooly_app/app/modules/suiyong/storage.dart';

RowData friend(int m, int d) =>
    fresh(2)
      ..addAll({'name': '甲', 'birthday': true, 'month': '$m', 'day': '$d'});

class Memory extends Storage {
  Memory() : super(Directory.systemTemp);
  List<RowData> saved = [];
  @override
  Future<void> commit(List<RowData> rows, List<RowData> old) async {
    saved = rows;
  }
}

class TestShelf extends ShelfController {
  @override
  Future<void> load() async {
    store = Memory();
    ready = true;
    update();
  }
}

void main() {
  test('续签估算与生日共用调度，过期不补发', () {
    final signed = DateTime(2026, 12, 28);
    final schedule = reminders(
      [friend(1, 4)],
      DateTime(2027, 1, 1),
      signed: signed,
    );
    expect(schedule.first['id'], 'signature');
    expect(
      schedule.first['at'],
      DateTime(2027, 1, 3, 9).millisecondsSinceEpoch,
    );
    expect(reminders([], DateTime(2027, 1, 3, 10), signed: signed), isEmpty);
  });
  test('跨夏令时仍按当地上午九点安排', () {
    final times = reminders([friend(3, 10)], DateTime(2026, 3, 1));
    expect(times.first['at'], DateTime(2026, 3, 3, 9).millisecondsSinceEpoch);
    expect(times[1]['at'], DateTime(2026, 3, 10, 9).millisecondsSinceEpoch);
  });
  test('闰日、跨年、自然月、当天过时', () {
    expect(birthday(friend(2, 29), 2025), DateTime.utc(2025, 2, 28));
    expect(
      upcoming(friend(1, 2), DateTime(2025, 12, 31, 23)).first,
      DateTime.utc(2026, 1, 2),
    );
    expect(
      reminders([friend(3, 31)], DateTime(2024, 1, 1)).first['at'],
      DateTime(2024, 2, 29, 9).millisecondsSinceEpoch,
    );
    expect(
      reminders([friend(1, 2)], DateTime(2025, 1, 2, 10)).first['at'],
      DateTime(2025, 12, 2, 9).millisecondsSinceEpoch,
    );
    expect(
      dateOnly(
        DateTime(2026, 3, 9),
      ).difference(dateOnly(DateTime(2026, 3, 8))).inDays,
      1,
    );
  });
  test('农历跨年、闰六月及缺闰回退、小月', () {
    final r =
        friend(6, 1)
          ..['lunar'] = true
          ..['leap'] = true;
    expect(birthday(r, 2025), DateTime.utc(2025, 7, 25));
    expect(birthday(r, 2026), DateTime.utc(2026, 7, 14));
    expect(invalid({...r, 'year': '2026'}), isNotNull);
    final eve = friend(12, 30)..['lunar'] = true;
    expect(
      upcoming(eve, DateTime(2025, 1, 1)).first,
      DateTime.utc(2025, 1, 28),
    );
  });
  test('同日多人保留最近 64 个不同提醒', () {
    final all = reminders(
      List.generate(70, (_) => friend(7, 1)),
      DateTime(2026, 1, 1),
    ).take(64);
    expect(all.map((e) => e['id']).toSet(), hasLength(64));
    expect(all.last['at'], DateTime(2026, 6, 1, 9).millisecondsSinceEpoch);
  });
  test('禁止直接打开专属付款协议，拒绝损坏记录', () {
    expect(webLink('weixin://x'), false);
    expect(webLink('https://example.com'), true);
    expect(webLink('javascript:foo'), false);
    expect(
      () => validate({
        'version': 1,
        'rows': [fresh(0)],
      }),
      throwsFormatException,
    );
  });
  test('完整备份恢复、取消、损坏文件和共享照片清理', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final s = Storage(dir);
    final key = newId();
    final photo = fresh(1)..addAll({'name': '停车', 'image': key, 'text': 'abc'});
    await s.image(key).writeAsString('photo');
    final rows = [
      photo,
      {...photo, 'id': newId()},
      friend(2, 29),
    ];
    final file = File('${dir.path}/test');
    await s.export(file, rows);
    await s.commit(rows, []);
    await s.commit(rows.sublist(1), rows);
    expect(await s.image(key).exists(), true);
    final current = await s.load();
    expect(
      await s.restore(file, current, (_) async {}, (_) async => false),
      false,
    );
    expect(current, hasLength(2));
    expect(
      await s.restore(
        file,
        current,
        (f) async => expect(await f.readAsString(), 'photo'),
        (_) async => true,
      ),
      true,
    );
    expect(await s.load(), hasLength(3));
    expect(await s.image(key).exists(), false);
    await file.writeAsString('broken');
    await expectLater(
      s.restore(file, current, (_) async {}, (_) async => true),
      throwsA(anything),
    );
    expect(await s.load(), current);
  });
  testWidgets('新建一次性文案，失败保留，复制成功只消耗一次', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    String? copied;
    bool fail = true;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          if (fail) throw PlatformException(code: 'failed');
          copied = call.arguments['text'];
        }
        return null;
      },
    );
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    await t.tap(find.text('新增文案'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, '标题');
    await t.enterText(find.byType(TextFormField).last, '  A\n中 ');
    await t.tap(find.text('一次性使用'));
    await t.pumpAndSettle();
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(c.rows, hasLength(1));
    await t.tap(find.text('复制'));
    await t.pumpAndSettle();
    expect(c.rows, hasLength(1));
    fail = false;
    await t.tap(find.text('复制'));
    await t.pumpAndSettle();
    expect(copied, '  A\n中 ');
    expect(c.rows, isEmpty);
    expect((c.store as Memory).saved, isEmpty);
    await t.pump(const Duration(seconds: 3));
  });
}
