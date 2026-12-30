import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:tooly_app/app/modules/suiyong/data.dart';
import 'package:tooly_app/app/modules/suiyong/home.dart';
import 'suiyong_test.dart' show TestShelf;

void main() {
  final now = DateTime(2026, 2, 26, 19);
  VitaminPlan plan() =>
      VitaminPlan.create(DateTime(2024, 2, 29), now, Vitamin.ad);
  test('按自然日交替，确认仅扣一颗，闰日生日到龄停止', () {
    final p = plan();
    expect(p.stock(Vitamin.ad), 40);
    expect(p.stock(Vitamin.d2), 30);
    expect(p.evenings(now).map((e) => e['id']), [
      'vitamin.2026-02-26.20',
      'vitamin.2026-02-26.22',
      'vitamin.2026-02-27.20',
      'vitamin.2026-02-27.22',
    ]);
    expect(p.evenings(DateTime(2026, 2, 26, 21)).length, 3);
    final q = p.confirm(now)!;
    expect(q.stock(Vitamin.ad), 39);
    expect(q.confirm(now), isNull);
    expect(q.evenings(now).length, 2);
    expect(q.evenings(now).first['body'], contains('D2'));
    expect(p.scheduled(DateTime(2026, 2, 27)), Vitamin.d2);
    expect(
      q.milestone(now)!['at'],
      DateTime(2026, 2, 28, 9).millisecondsSinceEpoch,
    );
    expect(q.confirm(DateTime(2026, 2, 28)), isNull);
    expect(q.evenings(DateTime(2026, 2, 28)), isEmpty);
    expect(VitaminPlan({...p.row, 'ad': 0}).confirm(now), isNull);
  });
  test('备份恢复库存和历史，拒绝非法数量和重复计划', () {
    final p = plan().confirm(now)!;
    List<RowData> restore(List<RowData> rows) =>
        validate(jsonDecode(jsonEncode({'version': 1, 'rows': rows})));
    expect(restore([p.row]).single, p.row);
    expect(
      () => restore([
        {...p.row, 'd2': 31},
      ]),
      throwsFormatException,
    );
    expect(() => restore([p.row, plan().row]), throwsFormatException);
  });
  testWidgets('小屏首次设置、库存通知、补货与当晚取消', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final alerts = <String>[];
    List scheduled = [];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ios, (
      call,
    ) async {
      if (call.method == 'authorize') return true;
      if (call.method == 'vitaminStock') {
        alerts.add(call.arguments);
        return true;
      }
      if (call.method == 'schedule') {
        scheduled = call.arguments;
        return {'status': '已授权', 'count': scheduled.length};
      }
      return null;
    });
    addTearDown(
      () =>
          t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ios, null),
    );
    final c = TestShelf()..testTime = now;
    Get.put<ShelfController>(c);
    addTearDown(Get.reset);
    await t.pumpWidget(const GetMaterialApp(home: VitaminPage()));
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      await t.ensureVisible(find.text(text));
      await t.tap(find.text(text));
      await t.pumpAndSettle();
    }

    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tap('宝宝出生日期');
    await tap('OK');
    await tap('保存并开始记录');
    expect(c.vitaminPlan!.stock(Vitamin.ad), 40);
    await c.savePlan(VitaminPlan({...c.vitaminPlan!.row, 'ad': 5, 'd2': 1}));
    await t.pumpAndSettle();
    expect(alerts.single, contains('D2'));
    expect(alerts.single, isNot(contains('AD')));
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(find.widgetWithText(OutlinedButton, '点击确认已服用'), findsOneWidget);
    await tap('点击确认已服用');
    expect(find.text('今日已服用'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.text('点击确认已服用'), findsNothing);
    await tap('今日已服用');
    expect(alerts.last, contains('AD'));
    expect(c.vitaminPlan!.stock(Vitamin.ad), 4);
    expect(scheduled.any((e) => e['id'].contains('2026-02-26')), isFalse);
    c.testTime = DateTime(2026, 2, 27);
    c.syncReminders();
    await t.pumpAndSettle();
    expect(find.text('今日已服用'), findsNothing);
    await tap('点击确认已服用');
    expect(c.vitaminPlan!.stock(Vitamin.d2), 0);
    await tap('已买新药');
    expect(c.vitaminPlan!.stock(Vitamin.d2), 30);
    expect(c.vitaminPlan!.stock(Vitamin.ad), 4);
    expect(c.vitaminPlan!.history.length, 2);
  });
}
