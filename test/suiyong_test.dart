import 'dart:async';
import 'dart:io';
import 'package:tooly_app/common/suiyong_theme.dart';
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
  bool failCommit = false;
  @override
  Future<void> commit(List<RowData> rows, List<RowData> old) async {
    if (failCommit) throw PlatformException(code: 'write', message: '保存失败');
    saved = rows;
  }
}

class TestShelf extends ShelfController {
  DateTime? testTime;
  @override
  DateTime get currentTime => testTime ?? super.currentTime;

  @override
  Future<void> load() async {
    store = Memory();
    ready = true;
    update();
  }
}

class ExportShelf extends TestShelf {
  final share = Completer<void>();

  @override
  Future<void> exportBackup() => share.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('吸奶记录左右独立计时，奶量每格 1 ml，按侧继承并可恢复', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final start = DateTime(2026, 12, 28, 10);
    final c = TestShelf()..testTime = start;
    Get.put<ShelfController>(c);
    addTearDown(Get.reset);
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.light),
        home: const Scaffold(body: RecordsTab()),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await tap(find.text('吸奶记录'));
    expect(
      t.getCenter(find.text('左侧')).dx,
      lessThan(t.getCenter(find.text('右侧')).dx),
    );
    final add = find.text('新增吸奶');
    await tap(add.first);
    expect(find.text('创建成功'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    await tap(add.first);
    await tap(find.text('取消'));
    expect(find.text('创建成功'), findsNothing);
    await tap(find.text('30 ml'));
    expect(find.text('设置左侧吸奶量'), findsOneWidget);
    await t.timedDrag(
      find.byType(ListWheelScrollView),
      const Offset(0, -44),
      const Duration(milliseconds: 600),
    );
    await t.pumpAndSettle();
    await tap(find.text('完成'));
    c.testTime = start.add(const Duration(seconds: 20));
    await tap(add.last);
    expect(find.text('创建成功'), findsOneWidget);
    await tap(find.text('30 ml'));
    expect(find.text('设置右侧吸奶量'), findsOneWidget);
    expect(find.text('29 ml'), findsOneWidget);
    await tap(find.text('完成'));
    final buttons = find.ancestor(
      of: add,
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    for (final width in [320.0, 390.0]) {
      await t.binding.setSurfaceSize(Size(width, 844));
      await t.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        final button = t.getRect(buttons.at(i));
        final card = find.byType(Card).at(i);
        final surface = t.getRect(
          find.descendant(
            of: card,
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.type == MaterialType.card,
            ),
          ),
        );
        expect(surface.left, button.left);
        expect(surface.right, button.right);
        final clock = find.text(i == 0 ? '10:00:00' : '10:00:20');
        expect(t.widget<Text>(clock).style?.fontSize, 16);
        expect(t.getCenter(clock).dx, button.center.dx);
      }
    }
    expect(find.text('距上次吸奶\n00:00:20'), findsOneWidget);
    expect(find.text('距上次吸奶\n00:00:00'), findsOneWidget);
    c.testTime = start.add(const Duration(minutes: 2));
    await tap(add.first);
    expect(find.text('间隔 00:02:00'), findsOneWidget);
    final restored =
        TestShelf()
          ..rows.addAll(
            validate({'version': 1, 'rows': (c.store as Memory).saved}),
          );
    expect(restored.list(leftPumpKind).map((r) => r['milkMl']), [31, 31]);
    expect(restored.list(rightPumpKind).single['milkMl'], 30);
    expect(restored.list(feedingKind), isEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('吸奶器提醒默认三小时，按侧重排、恢复设置并独立关闭', (t) async {
    final start = DateTime(2026, 12, 28, 22);
    final c = TestShelf()..testTime = start;
    Get.put<ShelfController>(c);
    addTearDown(Get.reset);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(ios, null));
    List scheduled = [];
    Object? prefs;
    messenger.setMockMethodCallHandler(ios, (call) async {
      if (call.method == 'authorize') return true;
      if (call.method == 'pumpingSettings') {
        prefs = call.arguments ?? prefs;
        return prefs;
      }
      if (call.method == 'schedule') {
        scheduled = call.arguments;
        return {'status': '已授权', 'count': scheduled.length};
      }
      return null;
    });
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('我的');
    await tap('设置');
    await tap('吸奶器提醒');
    expect(c.pumpingSince, isNull);
    await tap('吸奶器提醒');
    expect(find.text('每 3 小时'), findsOneWidget);
    expect(scheduled, hasLength(16));
    DateTime next(String side) => DateTime.fromMillisecondsSinceEpoch(
      scheduled.firstWhere((r) => r['id'] == 'pumping.$side.0')['at'],
    );
    c.testTime = start.add(const Duration(minutes: 15));
    await c.change({...fresh(leftPumpKind), 'name': '左侧吸奶'});
    await t.pumpAndSettle();
    expect(next('left'), DateTime(2026, 12, 29, 1, 15));
    expect(next('right'), DateTime(2026, 12, 29, 1));
    await c.change(c.rows.single, remove: true);
    await t.pumpAndSettle();
    expect(next('left'), next('right'));
    await tap('提醒间隔');
    await tap('1 小时');
    expect(scheduled, hasLength(2));
    expect(scheduled.every((r) => r['hourly'] == true), isTrue);
    final restored = TestShelf();
    await restored.loadMilkSettings();
    expect(restored.pumpingSince, start);
    expect(restored.pumpingMinutes, 60);
    expect(restored.feedingSince, isNull);
    c.feedingSince = start;
    await tap('吸奶器提醒');
    expect(scheduled, hasLength(8));
    expect(scheduled.first['id'], 'feeding.0');
  });

  test('喂奶提醒按开启时间或最近记录跨天循环，跳过已过期的时段', () {
    final now = DateTime(2026, 12, 25, 23, 20, 15);
    final c = TestShelf();
    expect(c.feedingReminders(now), isEmpty);
    c.feedingSince = now;
    DateTime next() => DateTime.fromMillisecondsSinceEpoch(
      c.feedingReminders(now).first['at'],
    );
    expect(c.feedingReminders(now), hasLength(8));
    expect(next(), DateTime(2026, 12, 26, 2, 20, 15));
    for (final hour in [19, 12]) {
      c.rows.add({
        ...fresh(feedingKind),
        'updated': DateTime(2026, 12, 25, hour, 10).microsecondsSinceEpoch,
      });
    }
    expect(next(), DateTime(2026, 12, 26, 1, 10));
    c.rows.first['updated'] =
        now.subtract(const Duration(hours: 3)).microsecondsSinceEpoch;
    expect(next(), now.add(const Duration(hours: 3)));
    c.rows.removeAt(0);
    expect(next(), DateTime(2026, 12, 26, 0, 10));
  });

  testWidgets('导出完整备份时显示加载状态，分享结束后恢复', (t) async {
    final shelf = ExportShelf();
    Get.put<ShelfController>(shelf);
    addTearDown(Get.reset);
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, '我的'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, '设置'));
    await t.pumpAndSettle();
    final export = find.text('导出完整备份');
    await t.ensureVisible(export);
    await t.tap(export);
    await t.pump();
    final tile = find.widgetWithText(ListTile, '正在导出完整备份…');
    expect(t.widget<ListTile>(tile).onTap, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    shelf.share.complete();
    await t.pumpAndSettle();
    expect(export, findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('喂奶设置默认关闭，授权后可修改间隔，关闭后取消调度', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(ios, null));
    List scheduled = [];
    bool allowed = false;
    messenger.setMockMethodCallHandler(ios, (call) async {
      if (call.method == 'authorize') return allowed;
      if (call.method == 'schedule') {
        scheduled = call.arguments;
        return {'status': allowed ? '已授权' : '未授权', 'count': scheduled.length};
      }
      return null;
    });
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await t.tap(find.widgetWithText(NavigationDestination, '我的'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, '设置'));
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(find.text('功能设置')).dy,
      lessThan(t.getTopLeft(find.text('系统设置')).dy),
    );
    await tap('喂奶设置');
    expect(find.text('提醒间隔'), findsNothing);
    await tap('喂奶提醒');
    expect(c.feedingSince, isNull);
    allowed = true;
    await tap('喂奶提醒');
    expect(find.text('每 3 小时'), findsOneWidget);
    expect(scheduled, hasLength(8));
    final since = c.feedingSince;
    await tap('提醒间隔');
    await tap('2 小时');
    expect(c.feedingSince, since);
    expect(scheduled, hasLength(12));
    await c.change(fresh(feedingKind));
    await t.pumpAndSettle();
    expect(
      scheduled.first['at'],
      c.rows.single['updated'] ~/ 1000000 * 1000 + 7200000,
    );
    await tap('喂奶提醒');
    expect(find.text('提醒间隔'), findsNothing);
    expect(scheduled, isEmpty);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
  });

  test('喂奶记录本地重载后保留时间，间隔可超过一天', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final start = DateTime(2026, 12, 24, 23, 59, 58);
    final c = TestShelf()..store = Storage(dir);
    for (final time in [
      start,
      start.add(const Duration(hours: 25, minutes: 2, seconds: 3)),
    ]) {
      c.rows.add({
        ...fresh(feedingKind),
        'name': '喂奶',
        'updated': time.microsecondsSinceEpoch,
      });
    }
    c.rows.first.remove('milkMl');
    c.rows.last['milkMl'] = 40;
    await c.store.commit(c.rows, []);
    final restored = TestShelf()..rows.addAll(await Storage(dir).load());
    final rows = restored.list(feedingKind);
    expect(rows.last['milkMl'], 30);
    expect(rows.first['milkMl'], 40);
    expect(rows.last['updated'], start.microsecondsSinceEpoch);
    expect(
      feedingInterval(
        Duration(microseconds: rows.first['updated'] - rows.last['updated']),
      ),
      '25:02:03',
    );
  });

  testWidgets('喂奶历史按本地自然日统计，支持滑动、箭头和日历选日', (t) async {
    t.view.physicalSize = const Size(375, 812);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final shelf = TestShelf()..testTime = DateTime(2026, 1, 1, 9);
    Get.put<ShelfController>(shelf);
    addTearDown(Get.reset);
    for (final (time, ml) in [
      (DateTime(2026, 1, 1, 8, 30, 15), 120),
      (DateTime(2025, 12, 31, 23, 59, 59), 60),
      (DateTime(2026, 1, 1), 90),
    ]) {
      shelf.rows.add({
        ...fresh(feedingKind),
        'updated': time.microsecondsSinceEpoch,
        'milkMl': ml,
      });
    }
    shelf.rows.add({
      ...fresh(0),
      'updated': shelf.testTime!.microsecondsSinceEpoch,
    });
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.light),
        home: const FeedingPage(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('喂奶历史'));
    await t.pumpAndSettle();
    expect(find.text('2026-01-01'), findsOneWidget);
    expect(find.text('2 次'), findsOneWidget);
    expect(find.text('210 ml'), findsOneWidget);
    expect(find.text('奶量变化 (ml)'), findsOneWidget);
    expect(find.text('08:30:15'), findsNWidgets(2));
    expect(find.text('23:59:59'), findsNothing);
    final latest = t.getCenter(find.text('120'));
    expect(latest.dy, lessThan(t.getCenter(find.text('90')).dy));
    expect(latest.dy, t.getCenter(find.text('08:30:15').last).dy);
    await t.drag(find.text('奶量变化 (ml)'), const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(find.text('2025-12-31'), findsOneWidget);
    expect(find.text('60 ml'), findsOneWidget);
    expect(find.text('23:59:59'), findsOneWidget);
    await t.drag(find.text('23:59:59'), const Offset(300, 0));
    await t.pumpAndSettle();
    expect(find.text('210 ml'), findsOneWidget);
    await t.tap(find.byTooltip('后一天'));
    await t.pumpAndSettle();
    expect(find.text('0 次'), findsOneWidget);
    expect(find.text('0 ml'), findsOneWidget);
    expect(find.text('当天暂无喂奶记录'), findsOneWidget);
    await t.tap(find.text('2026-01-02'));
    await t.pumpAndSettle();
    await t.tap(find.text('1').last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('210 ml'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('新增记录'), findsOneWidget);
  });

  for (final (name, page, button) in const [
    ('喂奶', FeedingPage(), '新增记录'),
    ('吸奶', PumpingPage(), '新增吸奶'),
  ]) {
    testWidgets('$name保存失败时只提示错误', (t) async {
      final shelf = Get.put<ShelfController>(TestShelf());
      addTearDown(Get.reset);
      await t.pumpWidget(GetMaterialApp(home: page));
      await t.pumpAndSettle();
      (shelf.store as Memory).failCommit = true;
      await t.tap(find.text(button).first);
      await t.pumpAndSettle();
      expect(shelf.rows, isEmpty);
      expect(find.text('保存失败'), findsOneWidget);
      expect(find.text('创建成功'), findsNothing);
    });
  }

  testWidgets('喂奶计时每秒刷新，重复新增可以取消，满一分钟直接创建', (t) async {
    final start = DateTime(2026, 12, 27, 23, 59, 30);
    final shelf = TestShelf()..testTime = start;
    Get.put<ShelfController>(shelf);
    addTearDown(Get.reset);
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.light),
        home: const FeedingPage(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('--:--:--'), findsOneWidget);
    final add = find.text('新增记录');
    await t.tap(add);
    await t.pumpAndSettle();
    expect(find.text('创建成功'), findsOneWidget);
    expect(find.textContaining('距上次喂奶  00:00:00'), findsOneWidget);
    shelf.testTime = start.add(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('距上次喂奶  00:00:01'), findsOneWidget);
    shelf.rows.single['updated'] =
        start.subtract(const Duration(hours: 2)).microsecondsSinceEpoch;
    shelf.update();
    shelf.testTime = start.add(const Duration(seconds: 59));
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.textContaining('距上次喂奶  02:00:59'), findsOneWidget);
    await t.tap(add);
    await t.pumpAndSettle();
    expect(find.text('一分钟内已创建过记录'), findsOneWidget);
    expect(
      t.getCenter(find.text('取消')).dx,
      lessThan(t.getCenter(find.text('继续')).dx),
    );
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(shelf.rows, hasLength(1));
    expect(find.text('创建成功'), findsNothing);
    shelf.testTime = start.add(const Duration(minutes: 1));
    await t.tap(add);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(shelf.rows, hasLength(2));
    expect(find.text('创建成功'), findsOneWidget);
    expect(find.textContaining('距上次喂奶  00:00:00'), findsOneWidget);
    await shelf.change(shelf.rows.last, remove: true);
    await t.pumpAndSettle();
    expect(find.textContaining('距上次喂奶  02:01:00'), findsOneWidget);
  });

  testWidgets('奶量滚轮每格 10 ml，触发轻震，新增继承且独立保存', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    final feedback = <dynamic>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          feedback.add(call.arguments);
        }
        return null;
      },
    );
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.light),
        home: const FeedingPage(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> add() async {
      final repeated = c.rows.isNotEmpty;
      await t.tap(find.text('新增记录'));
      await t.pumpAndSettle();
      if (repeated) {
        await t.tap(find.text('继续'));
        await t.pumpAndSettle();
      }
    }

    await add();
    expect(c.rows.single['milkMl'], 30);
    final stamp = c.rows.single['updated'];
    final wheels = find.byType(ListWheelScrollView);
    Future<void> adjustWheel(Finder button, double delta, String action) async {
      expect(wheels, findsNothing);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('调整奶量'), findsOneWidget);
      expect(
        t.getCenter(find.text('取消')).dx,
        lessThan(t.getCenter(find.text('完成')).dx),
      );
      await t.timedDrag(
        wheels,
        Offset(0, delta),
        const Duration(milliseconds: 600),
      );
      await t.pumpAndSettle();
      await t.tap(find.text(action));
      await t.pumpAndSettle();
    }

    await adjustWheel(find.text('30 ml'), -44, '取消');
    expect(c.rows.single['milkMl'], 30);
    expect((c.store as Memory).saved.single['milkMl'], 30);
    feedback.clear();
    await adjustWheel(find.text('30 ml'), -44, '完成');
    expect(feedback, ['HapticFeedbackType.selectionClick']);
    expect(find.text('40 ml'), findsOneWidget);
    await add();
    expect(c.list(feedingKind).map((r) => r['milkMl']), [40, 40]);
    await adjustWheel(find.text('40 ml').last, 44, '完成');
    expect(c.list(feedingKind).map((r) => r['milkMl']), [40, 30]);
    expect(c.list(feedingKind).last['updated'], stamp);
    expect((c.store as Memory).saved.first['milkMl'], 30);
    expect(feedback, List.filled(2, 'HapticFeedbackType.selectionClick'));
    await add();
    expect(c.list(feedingKind).first['milkMl'], 40);
    await t.tap(find.text('喂奶历史'));
    await t.pumpAndSettle();
    expect(find.text('110 ml'), findsOneWidget);
  }, variant: TargetPlatformVariant.mobile());

  testWidgets('在奶量按钮上滑动只滚动列表，不打开弹窗或修改奶量', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    for (var i = 0; i < 8; i++) {
      c.rows.add({
        ...fresh(feedingKind),
        'name': '喂奶',
        'updated': DateTime(2026, 12, 27, 12 - i).microsecondsSinceEpoch,
      });
    }
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.light),
        home: const FeedingPage(),
      ),
    );
    await t.pumpAndSettle();
    final clock = find.text('11:00:00');
    final before = t.getCenter(clock).dy;
    await t.timedDrag(
      find.text('30 ml').at(1),
      const Offset(0, -80),
      const Duration(milliseconds: 500),
    );
    await t.pumpAndSettle();
    expect(t.getCenter(clock).dy, lessThan(before));
    expect(find.byType(BottomSheet), findsNothing);
    expect(c.rows.every((r) => r['milkMl'] == 30), isTrue);
  });

  testWidgets('跨天调整日期、小时和分钟，取消保留原值，完成后按新时间排序并刷新间隔', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    final original = DateTime(2026, 12, 27, 11, 24, 37);
    for (final time in [original, DateTime(2026, 12, 27, 11, 26)]) {
      c.rows.add({
        ...fresh(feedingKind),
        'name': '喂奶',
        'updated': time.microsecondsSinceEpoch,
        'milkMl': time == original ? 80 : 30,
      });
    }
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.light),
        home: const FeedingPage(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> adjust() async {
      await t.drag(find.text('11:24:37'), const Offset(-380, 0));
      await t.pumpAndSettle();
      expect(
        t.getCenter(find.text('删除')).dx,
        lessThan(t.getCenter(find.text('调整时间')).dx),
      );
      await t.tap(find.text('调整时间'));
      await t.pumpAndSettle();
      final wheel = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(ListWheelScrollView),
      );
      expect(wheel, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        await t.timedDrag(
          wheel.at(i),
          const Offset(0, -46),
          const Duration(milliseconds: 600),
        );
        await t.pumpAndSettle();
      }
    }

    await adjust();
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(find.text('间隔 00:01:23'), findsOneWidget);
    await adjust();
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(find.text('12:30:00'), findsOneWidget);
    expect(find.text('间隔 25:04:00'), findsOneWidget);
    expect(c.list(feedingKind).first['milkMl'], 80);
    expect(
      (c.store as Memory).saved.first['updated'],
      DateTime(2026, 12, 28, 12, 30).microsecondsSinceEpoch,
    );
  });

  testWidgets('喂奶记录左滑删除需确认，取消保留，确认后重新计算间隔', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    for (final hour in [9, 11, 14]) {
      c.rows.add({
        ...fresh(feedingKind),
        'name': '喂奶',
        'updated': DateTime(2026, 12, 27, hour).microsecondsSinceEpoch,
      });
    }
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.light),
        home: const FeedingPage(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> swipeAndDelete() async {
      await t.drag(find.text('11:00:00'), const Offset(-300, 0));
      await t.pumpAndSettle();
      await t.tap(find.text('删除'));
      await t.pumpAndSettle();
      expect(find.text('2026-12-27 11:00:00'), findsOneWidget);
      expect(c.rows, hasLength(3));
    }

    await swipeAndDelete();
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(c.rows, hasLength(3));
    await swipeAndDelete();
    await t.tap(find.widgetWithText(FilledButton, '删除'));
    await t.pumpAndSettle();
    expect((c.store as Memory).saved, hasLength(2));
    expect(find.text('11:00:00'), findsNothing);
    expect(find.text('间隔 05:00:00'), findsOneWidget);
  });

  testWidgets('首页按列表顺序显示四个标题，复制与打开列表互不干扰', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    for (final kind in [0, 1]) {
      for (var i = 0; i < 5; i++) {
        c.rows.add({
          ...fresh(kind),
          'name': '${tabs[kind]}$i',
          'text': '正文$kind$i',
          'updated': i,
          'pin': i == 0,
        });
      }
    }
    c.rows.last['name'] = '地铁乘车二维码';
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      },
    );
    await t.pumpWidget(
      GetMaterialApp(theme: suiyongTheme(Brightness.light), home: const Home()),
    );
    await t.pumpAndSettle();
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.widgetWithText(NavigationDestination, '文案'), findsNothing);
    expect(find.text('朋友'), findsNothing);
    expect(find.textContaining('正文'), findsNothing);
    expect(find.text('复制'), findsNWidgets(4));
    expect(find.text('文案1'), findsNothing);
    expect(find.text('照片1'), findsNothing);
    Offset center(String name) => t.getCenter(find.text(name));
    expect(center('文案0').dy, center('文案2').dy);
    expect(center('照片0').dy, center('地铁乘车二维').dy);
    expect(center('照片3').dy, center('照片2').dy);
    expect(center('照片3').dy, greaterThan(center('照片0').dy));
    expect(center('照片3').dx, center('照片0').dx);
    await t.tap(find.text('复制').first);
    await t.pumpAndSettle();
    expect(copied, '正文00');
    expect(find.text('地铁乘车二维码'), findsNothing);
    await t.tap(find.text('地铁乘车二维'));
    await t.pumpAndSettle();
    expect(find.textContaining('正文14'), findsOneWidget);
    expect(find.text('编辑照片'), findsOneWidget);
    expect(find.text('照片1'), findsNothing);
    Get.back();
    await t.pumpAndSettle();
    await t.tap(find.text('照片'));
    await t.pumpAndSettle();
    expect(find.text('地铁乘车二维码'), findsOneWidget);
    expect(find.text('照片1'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('文案0'));
    await t.pumpAndSettle();
    expect(find.text('正文00'), findsOneWidget);
    expect(copied, '正文00');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('照片0'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('功能页包含全部入口，朋友搜索返回后可重新进入', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    c.rows.add({...fresh(2), 'name': '小李'});
    await t.pumpWidget(
      GetMaterialApp(theme: suiyongTheme(Brightness.light), home: const Home()),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('功能'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(ListTile, '设置'), findsNothing);
    expect(find.widgetWithText(NavigationDestination, '设置'), findsNothing);
    expect(find.widgetWithText(NavigationDestination, '我的'), findsOneWidget);
    for (final title in ['文案', '照片', '朋友', '记录']) {
      expect(find.widgetWithText(ListTile, title), findsOneWidget);
    }
    await t.tap(find.text('朋友'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(SearchBar), '小王');
    await t.pumpAndSettle();
    expect(find.text('没有匹配的朋友'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('朋友'));
    await t.pumpAndSettle();
    expect(find.text('小李'), findsOneWidget);
  });

  testWidgets('记录入口打开喂奶页，确认连续新增后相邻记录之间显示间隔', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    await t.pumpWidget(
      GetMaterialApp(theme: suiyongTheme(Brightness.light), home: const Home()),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('功能'));
    await t.pumpAndSettle();
    await t.tap(find.text('记录'));
    await t.pumpAndSettle();
    await t.tap(find.text('喂奶记录'));
    await t.pumpAndSettle();
    expect(find.text('暂无喂奶记录'), findsOneWidget);
    final before = DateTime.now().microsecondsSinceEpoch;
    for (var i = 1; i <= 3; i++) {
      await t.tap(find.text('新增记录'));
      await t.pumpAndSettle();
      if (i > 1) {
        expect(c.rows, hasLength(i - 1));
        await t.tap(find.text('继续'));
        await t.pumpAndSettle();
      }
      final saved = (c.store as Memory).saved;
      expect(saved, hasLength(i));
      expect(
        saved.last['updated'],
        inInclusiveRange(before, DateTime.now().microsecondsSinceEpoch),
      );
      expect(
        find.textContaining(RegExp(r'^间隔 [0-9]{2}:[0-9]{2}:[0-9]{2}$')),
        findsNWidgets(i - 1),
      );
    }
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, '我的'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, '设置'));
    await t.pumpAndSettle();
    expect(find.text('本机数据'), findsOneWidget);
  });

  test('出生日期换算保留闰月、跨年和公历闰日，缺年份时不猜测', () {
    final r = friend(7, 25);
    expect(BirthDates.fromRow(r), isNull);
    r['year'] = '2025';
    final dates = BirthDates.fromRow(r)!;
    expect(dates.label, contains('闰六月初一'));
    dates.apply(r, useLunar: true);
    expect(r['leap'], true);
    expect(birthday(r, 2026), DateTime.utc(2026, 7, 14));
    for (final day in [
      DateTime.utc(2024, 2, 9),
      DateTime.utc(2000, 2, 29),
      DateTime.utc(2025, 7, 25),
    ]) {
      BirthDates.fromSolar(day).apply(r, useLunar: true);
      if (day.year == 2024) expect(r['year'], '2023');
      final back = BirthDates.fromRow(r)!;
      expect(back.solar, day);
      back.apply(r, useLunar: false);
      expect(r['leap'], false);
      expect(BirthDates.fromRow(r)!.solar, day);
    }
    r.addAll({'year': '2001', 'month': '2', 'day': '29'});
    expect(BirthDates.fromRow(r), isNull);
  });

  testWidgets('新增朋友可选择出生日期、切换历法并清除', (t) async {
    Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    await t.pumpWidget(
      GetMaterialApp(
        theme: suiyongTheme(Brightness.dark),
        home: Editor(row: fresh(2)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('出生年月日（选填）'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    final label = BirthDates.fromSolar(DateTime.now()).label;
    expect(find.text(label), findsOneWidget);
    await t.tap(find.text('农历'));
    await t.pumpAndSettle();
    expect(find.text(label), findsOneWidget);
    await t.tap(find.byTooltip('清除出生日期'));
    await t.pumpAndSettle();
    expect(find.text(label), findsNothing);
    expect(find.text('生日提醒'), findsNothing);
  });

  test('钥匙串不含图片，重装重建二维码，清空后不会恢复旧记录', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final store = Storage(dir, channel: ios)..signature = '2026-12-01';
    Uint8List? vault;
    var fail = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ios, (call) async {
      switch (call.method) {
        case 'writeBackup':
          if (fail) throw PlatformException(code: 'locked');
          vault = call.arguments;
          return null;
        case 'readBackup':
          return vault;
        case 'makeQR':
          expect(call.arguments, 'https://example.com/中文');
          return Uint8List.fromList([1, 2, 3]);
        case 'signed':
          return null;
        default:
          throw StateError(call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ios, null));
    final id = newId();
    final rows = [
      {...fresh(0), 'name': '文字', 'text': '内容', 'order': 8},
      {
        ...fresh(1),
        'name': '码',
        'image': id,
        'method': '支付宝',
        'text': 'https://example.com/中文',
      },
      {...fresh(1), 'name': '无内容', 'image': id},
      friend(1, 2),
    ];
    await store.image(id).writeAsBytes(List.filled(100000, 42));
    await store.commit(rows, []);
    expect(gzip.decode(vault!).length, lessThan(5000));
    await store.index.delete();
    await store.image(id).delete();
    final restored = Storage(dir, channel: ios);
    final loaded = await restored.load();
    expect(restored.signature, '2026-12-01');
    expect(loaded.first['order'], 8);
    expect(loaded[1]['method'], '支付宝');
    expect(await restored.image(loaded[1]['image']).readAsBytes(), [1, 2, 3]);
    expect(loaded[2]['image'], '');
    expect(loaded.last['birthday'], true);
    expect(await restored.load(), loaded);
    fail = true;
    await restored.commit([], loaded);
    expect(restored.backupFailed, isTrue);
    expect(await restored.load(), isEmpty);
    fail = false;
    expect(await restored.load(), isEmpty);
    await restored.index.delete();
    expect(await restored.load(), isEmpty);
  });

  testWidgets('长按文案拖动后编辑并重新加载，保留顺序', (t) async {
    final c = Get.put<ShelfController>(TestShelf());
    addTearDown(Get.reset);
    await t.pumpWidget(
      GetMaterialApp(theme: suiyongTheme(Brightness.light), home: const Home()),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('文案'));
    await t.pumpAndSettle();
    for (final name in ['甲', '乙', '丙']) {
      await c.change({...fresh(0), 'name': name, 'text': '内容'});
      await t.pump(const Duration(milliseconds: 10));
    }
    final distance =
        t.getCenter(find.text('甲')).dy - t.getCenter(find.text('丙')).dy;
    final drag = await t.startGesture(t.getCenter(find.text('丙')));
    await t.pump(const Duration(milliseconds: 600));
    for (var step = 0; step < 12; step++) {
      await drag.moveBy(Offset(0, distance / 12));
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.pumpAndSettle();
    await drag.up();
    await t.pumpAndSettle();
    expect(c.list(0).map((r) => r['name']), ['乙', '甲', '丙']);
    await c.change({...c.list(0).last, 'text': '修改'});
    final restored =
        ShelfController()
          ..rows.addAll(
            validate({'version': 1, 'rows': (c.store as Memory).saved}),
          );
    expect(restored.list(0).map((r) => r['name']), ['乙', '甲', '丙']);
  });

  testWidgets('支付宝直接接收完整二维码网址', (t) async {
    final c = TestShelf()..store = Memory();
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ios, (
      call,
    ) async {
      calls.add(call);
      return true;
    });
    const link = 'https://example.com/停车?a=1&b=x+y%2Fz#入口';
    await c.openPhoto({...fresh(1), 'method': '支付宝', 'text': link});
    expect(calls.single.method, 'open');
    final uri = Uri.parse(calls.single.arguments);
    expect(uri.scheme, 'alipays');
    expect(uri.queryParameters, {'appId': '20000067', 'url': link});
  });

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
    await t.pumpWidget(
      GetMaterialApp(theme: suiyongTheme(Brightness.light), home: const Home()),
    );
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
