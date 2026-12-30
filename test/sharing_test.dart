import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide Response;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tooly_app/app/modules/suiyong/account.dart';
import 'package:tooly_app/app/modules/suiyong/data.dart';
import 'package:tooly_app/app/modules/suiyong/home.dart';
import 'package:tooly_app/app/modules/suiyong/share_data.dart';
import 'package:tooly_app/app/modules/suiyong/storage.dart';

class Viewer extends RyuAccount {
  @override
  Future<void> restore() async {
    userId = '2';
    email = 'me@example.org';
  }

  @override
  Future<String> session(String expected) async {
    expect(expected, userId);
    return 'rys_viewer';
  }
}

class Shelf extends ShelfController {
  final viewer = Viewer();
  @override
  RyuAccount get account => viewer;
  @override
  Future<void> load() async {
    ready = true;
    update();
  }

  @override
  void syncReminders() {
    scheduled = feedingReminders(DateTime.now());
  }

  List<RowData> scheduled = [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp();
  });
  tearDown(() async => dir.delete(recursive: true));
  testWidgets('共享页先打开，加载和失败重试只在页内显示，返回后忽略迟到的结果', (t) async {
    final c = Shelf();
    final pending = Completer<void>();
    var calls = 0;
    c.shares.client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) async {
          if (++calls == 1) {
            h.reject(DioException(requestOptions: r));
            return;
          }
          await pending.future;
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: {
                'mine': null,
                'received': [ShareLink(newId(), 'late@example.org').toJson()],
              },
            ),
          );
        },
      ),
    );
    Get.put<ShelfController>(c);
    addTearDown(Get.reset);
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    await t.tap(find.text('我的'));
    await t.pumpAndSettle();
    await t.tap(find.text('数据共享'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppBar, '数据共享'), findsOneWidget);
    await t.tap(find.text('重试'));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      find.byType(LinearProgressIndicator, skipOffstage: false),
      findsNothing,
    );
    expect(c.switching, isFalse);
    await t.pageBack();
    await t.pumpAndSettle();
    pending.complete();
    await t.pumpAndSettle();
    expect(c.shares.received, isEmpty);
    expect(find.text('设置'), findsOneWidget);
  });
  testWidgets('共享码默认隐藏、可切换，收到共享后显示首页入口', (t) async {
    final c = Shelf();
    c.personal = c.store = Storage(dir);
    final id = newId();
    c.store.settings = {'id': id};
    const code = '0123456789abcdef01234567';
    final owner = ShareLink(newId(), 'owner@example.org');
    c.shares.client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: {
                'mine': ShareLink(id, 'me@example.org', code: code).toJson(),
                'received': [if (r.path == 'join') owner.toJson()],
              },
            ),
          );
        },
      ),
    );
    Get.put<ShelfController>(c);
    addTearDown(Get.reset);
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    expect(find.textContaining(owner.email), findsNothing);
    await tap('我的');
    await tap('数据共享');
    expect(find.text('****'), findsOneWidget);
    expect(find.text(code), findsNothing);
    await t.tap(find.byTooltip('显示共享码'));
    await t.pumpAndSettle();
    expect(find.text(code), findsOneWidget);
    expect(find.byTooltip('复制共享码'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'example');
    await tap('接收');
    expect(find.text(owner.email), findsOneWidget);
    Get.back();
    await t.pumpAndSettle();
    await tap('首页');
    expect(find.textContaining(owner.email), findsOneWidget);
    expect(c.guest, isFalse);
  });
  test('独立登录、跨启动切换、共享回写、提醒隔离和冲突保护', () async {
    final owner = ShareLink(newId(), 'owner@example.org');
    var rev = 1;
    var requests = 0;
    final own = {...fresh(0), 'name': '自己', 'text': '私有'};
    final mine = Storage(dir);
    final prefs = Shelf().milkSettings;
    await mine.install([own], [], prefs);
    RowData cloud = {
      'version': 1,
      'rows': [
        {...fresh(0), 'name': '共享', 'text': '原文'},
      ],
      'photos': {},
      'settings': {
        ...prefs,
        'feedingSettings': {
          'minutes': 180,
          'since': DateTime.now().millisecondsSinceEpoch,
        },
      },
    };
    Future<Shelf> launch() async {
      final c = Shelf();
      c.personal = c.store = Storage(dir);
      c.rows.addAll(await c.store.load());
      await c.account.restore();
      c.shares.client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, h) {
            requests++;
            expect(r.headers['Authorization'], 'Bearer rys_viewer');
            expect(r.data['id'], owner.id);
            expect(r.data['viewer'], '2');
            if (r.path == 'write') {
              if (r.data['revision'] != rev) {
                h.reject(
                  DioException(
                    requestOptions: r,
                    response: Response(requestOptions: r, statusCode: 409),
                  ),
                );
                return;
              }
              rev++;
              cloud = jsonDecode(jsonEncode(r.data['data']));
            }
            h.resolve(
              Response(
                requestOptions: r,
                statusCode: 200,
                data: {
                  'revision': rev,
                  if (r.path == 'read' && r.data['revision'] != rev)
                    'data': jsonDecode(jsonEncode(cloud)),
                },
              ),
            );
          },
        ),
      );
      await c.startSharing();
      return c;
    }

    final first = await launch();
    expect(requests, 0);
    first.shares.viewer = '2';
    await first.shares.persist(null, [owner], null);
    await first.switchData(owner.id);
    expect(first.scheduled, isNotEmpty);
    expect(first.account.email, 'me@example.org');
    await first.change({...first.rows.single, 'text': '修改'});
    expect(cloud['rows'].single['text'], '修改');
    expect((await mine.load()).single['text'], '私有');
    final second = await launch();
    expect(second.guest, isTrue);
    expect(second.rows.single['text'], '修改');
    rev++;
    await expectLater(
      second.change({...second.rows.single, 'text': '冲突'}),
      throwsA(isA<ShareError>()),
    );
    expect((await second.store.load()).single['text'], '修改');
    await second.switchData(null);
    expect(second.scheduled, isEmpty);
    final before = requests;
    await second.change({...own, 'text': '本地'});
    expect(requests, before);
    expect((await launch()).rows.single['text'], '本地');
    await second.switchData(owner.id);
    final cache = second.store.dir;
    await second.disconnect();
    expect(second.rows.single['text'], '本地');
    expect(await cache.exists(), isFalse);
    expect(second.shares.received, isEmpty);
  });
  test('共享照片保留原图并使用独立文件名', () async {
    final store = Storage(dir);
    final id = newId();
    await store.image(id).writeAsBytes([1, 2, 3]);
    final doc = await snapshot(store, [
      {...fresh(1), 'name': '照片', 'image': id},
    ], {});
    final guest = Storage(await Directory('${dir.path}/guest').create());
    final rows = await installSnapshot(
      guest,
      doc,
      [],
      (file) async => expect(await file.readAsBytes(), [1, 2, 3]),
    );
    expect(rows.single['image'], isNot(id));
    expect(await guest.load(), rows);
    expect(await store.image(id).exists(), isTrue);
  });
}
