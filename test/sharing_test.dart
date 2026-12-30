import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class PermissionStorage extends Storage {
  PermissionStorage(super.dir);
  @override
  Future<void> checkpoint(List<RowData> rows, RowData prefs) async {
    settings = prefs;
  }

  @override
  Future<void> install(
    List<RowData> rows,
    List<RowData> old,
    RowData prefs,
  ) async {
    settings = prefs;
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
  for (final enabled in [false, true]) {
    testWidgets('权限设置：共享开启 $enabled，分类联动并保留子项选择', (t) async {
      await t.binding.setSurfaceSize(const Size(390, 1250));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final c = Shelf();
      final id = newId();
      c.personal = c.store = PermissionStorage(dir);
      c.store.settings = {
        'id': id,
        'revision': 1,
        'syncViewer': '2',
        'versions': <String, dynamic>{},
      };
      final text = {...fresh(0), 'name': '第一条', 'text': '内容'};
      c.rows.add(text);
      var writes = 0;
      c.shares.client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, h) {
            if (r.path.startsWith('v2/') && r.method != 'GET') writes++;
            h.resolve(
              Response(
                requestOptions: r,
                statusCode: 200,
                data: {
                  'mine':
                      enabled
                          ? ShareLink(
                            id,
                            'me@example.org',
                            code: 'abc',
                          ).toJson()
                          : null,
                  'received': [],
                  'changeSeq': writes + 1,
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

      await tap('我的');
      await tap('数据共享');
      await tap('权限设置');
      SwitchListTile toggle(String name) =>
          t.widget(find.widgetWithText(SwitchListTile, name));
      expect(toggle('文案').value, isFalse);
      expect(toggle('照片').value, isFalse);
      expect(toggle('朋友').value, isFalse);
      expect(toggle('记录').value, isTrue);
      expect(toggle('第一条').onChanged, isNull);
      if (!enabled) {
        expect(
          t
              .widgetList<SwitchListTile>(find.byType(SwitchListTile))
              .every((s) => s.onChanged == null),
          isTrue,
        );
        expect(writes, 0);
        return;
      }
      await tap('文案');
      expect(toggle('第一条').value, isTrue);
      await tap('第一条');
      await tap('文案');
      await tap('文案');
      expect(toggle('第一条').value, isFalse);
      expect(c.permissions['excluded'], [text['id']]);
      await tap('吸奶记录');
      await tap('记录');
      expect(toggle('喂奶记录').onChanged, isNull);
      await tap('记录');
      expect(toggle('吸奶记录').value, isFalse);
      expect(toggle('喂奶记录').value, isTrue);
      expect(writes, 7);
      expect(c.rows.single, text);
    });
  }

  testWidgets('接收者只看到获准的记录和分类，切回自己恢复全部入口', (t) async {
    final c = Shelf();
    c.store = Storage(dir)
      ..settings = {
        'permissions': {
          'text': false,
          'photo': false,
          'friend': true,
          'records': true,
          'feeding': false,
          'pumping': true,
          'vitamin': false,
        },
      };
    final owner = ShareLink(newId(), 'owner@example.org');
    c.shares.received = [owner];
    c.shares.selected = owner.id;
    Get.put<ShelfController>(c);
    addTearDown(Get.reset);
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    expect(find.text('吸奶记录'), findsOneWidget);
    expect(find.text('喂奶记录'), findsNothing);
    expect(find.text('维生素AD记录'), findsNothing);
    await t.tap(find.text('功能'));
    await t.pumpAndSettle();
    expect(find.text('文案'), findsNothing);
    expect(find.text('照片'), findsNothing);
    expect(find.text('朋友'), findsOneWidget);
    c.shares.selected = null;
    c.update();
    await t.pumpAndSettle();
    expect(find.text('文案'), findsOneWidget);
    expect(find.text('照片'), findsOneWidget);
  });
  testWidgets('共享码默认隐藏、可切换，收到共享后显示首页入口', (t) async {
    final c = Shelf();
    c.personal = c.store = Storage(dir);
    final id = newId();
    c.store.settings = initialSettings([], {}, id, '2');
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
  test('初次导入拆分每日服用记录，过滤本地照片和同步元数据', () {
    final image = newId();
    final plan =
        VitaminPlan.create(
          DateTime.utc(2026, 1, 1),
          DateTime.utc(2026, 1, 1),
          Vitamin.ad,
        ).confirm(DateTime.utc(2026, 1, 1))!;
    final operations = initialOperations(
      [
        {
          ...fresh(1),
          'name': '照片',
          'image': image,
          'text': 'https://example.com/qr',
        },
        {...fresh(1), 'name': '本地', 'image': newId(), 'text': '私人内容'},
        plan.row,
      ],
      {
        'pending': ['不可上传'],
        'versions': {'local': 3},
      },
    );
    expect(
      operations.map((o) => o['resource']),
      unorderedEquals(['photos', 'vitamin-plans', 'vitamin-records']),
    );
    expect(operations.every((o) => o['version'] == 0), isTrue);
    final encoded = jsonEncode(operations);
    for (final secret in [image, '私人内容', '不可上传', 'versions', 'history']) {
      expect(encoded, isNot(contains(secret)));
    }
    expect(encoded, contains('https://example.com/qr'));
    expect(plan.history, {'2026-01-01': 'ad'});
  });

  test('退出前识别未选中的共享空间待传队列，不更改缓存', () async {
    final c = Shelf();
    c.personal = c.store = Storage(dir);
    final link = ShareLink(newId(), 'owner@example.org');
    c.shares.received = [link];
    expect(await c.pendingSpaces(), isEmpty);
    final cached = Storage(
      await Directory('${dir.path}/shared-${link.id}').create(),
    );
    await cached.checkpoint([], {
      'pending': [
        {'op': newId()},
      ],
    });
    final before = await cached.index.readAsString();
    expect(await c.pendingSpaces(), [link.email]);
    expect(await cached.index.readAsString(), before);
    c.personal.settings = {
      'pending': [
        {'op': newId()},
      ],
    };
    c.shares.selected = link.id;
    c.store = cached;
    expect(await c.pendingSpaces(), ['自己', link.email]);
  });

  test('断网后重启复用幂等键，增量更新与删除写回完整 JSON', () async {
    final viewer = Viewer();
    await viewer.restore();
    final shares = Shares(viewer)..viewer = '2';
    final link = ShareLink(newId(), 'owner@example.org');
    final store = Storage(dir);
    final prefs = Shelf().milkSettings;
    final text = {...fresh(0), 'name': '保留', 'text': '原文'};
    final rows = [text];
    await store.install(
      rows,
      [],
      initialSettings(initialOperations(rows, prefs), prefs, link.id, '2'),
    );
    shares.bind(store, link);
    final record = {...fresh(3), 'name': '喂奶', 'updated': 12345};
    final keys = <String>[];
    var cursor = 3;
    shares.client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          if (r.method == 'POST') {
            expect(r.path, 'v2/feedings');
            expect(r.data['value'], record);
            expect(r.data.containsKey('rows'), false);
            keys.add(r.headers['Idempotency-Key']);
            if (keys.length == 1) {
              h.reject(DioException(requestOptions: r));
              return;
            }
            h.resolve(
              Response(
                requestOptions: r,
                statusCode: 200,
                data: {'changeSeq': 2},
              ),
            );
            return;
          }
          expect(r.queryParameters['after'], cursor == 3 ? 1 : 3);
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: {
                'reset': false,
                'hasMore': false,
                'nextCursor': cursor,
                'changes': [
                  {
                    'resource': 'feedings',
                    'id': record['id'],
                    'version': cursor,
                    'value': cursor == 3 ? {...record, 'milkMl': 90} : null,
                  },
                ],
              },
            ),
          );
        },
      ),
    );
    await store.commit([text, record], rows);
    final restored = Storage(dir);
    var local = await restored.load();
    expect(local, hasLength(2));
    expect(restored.hasPending, true);
    for (cursor = 3; cursor <= 4; cursor++) {
      final page = await shares.download(restored, local, link, null);
      await installSnapshot(restored, page!, local);
      local = await restored.load();
      if (cursor == 3) expect(local.last['milkMl'], 90);
    }
    expect(local.single, text);
    expect(keys, hasLength(2));
    expect(keys.first, keys.last);
    expect(restored.hasPending, false);
    expect(restored.settings['revision'], 4);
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
            expect(r.headers['X-Space-Id'], owner.id);
            if (r.method == 'PUT') {
              expect(r.path, 'v2/texts/${cloud['rows'].single['id']}');
              expect(r.data.containsKey('rows'), isFalse);
              if (r.data['version'] != rev) {
                h.reject(
                  DioException(
                    requestOptions: r,
                    response: Response(requestOptions: r, statusCode: 409),
                  ),
                );
                return;
              }
              rev++;
              cloud['rows'] = [r.data['value']];
            }
            final after = r.queryParameters['after'];
            h.resolve(
              Response(
                requestOptions: r,
                statusCode: 200,
                data: {
                  'changeSeq': rev,
                  'nextCursor': rev,
                  'hasMore': false,
                  'reset': after == 0,
                  'changes': [
                    if (after != rev)
                      for (final item in initialOperations(
                        List<RowData>.from(cloud['rows']),
                        cloud['settings'],
                      ))
                        {...item, 'version': rev},
                  ],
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
  test('照片只共享链接，未识别的照片留在本机，刷新不覆盖原图', () async {
    final store = Storage(dir);
    final id = newId();
    await store.image(id).writeAsBytes([1, 2, 3]);
    final original = {
      ...fresh(1),
      'name': '照片',
      'image': id,
      'text': 'https://example.org/a?b=1',
    };
    final private = {...fresh(1), 'name': '私人照片', 'image': id, 'text': '非链接内容'};
    final doc = snapshot([original, private], {});
    expect(photoUrl('data:image/png;base64,AQID'), isFalse);
    expect(doc['photos'], isEmpty);
    expect(jsonEncode(doc), isNot(contains('AQID')));
    expect(jsonEncode(doc), isNot(contains(id)));
    expect(jsonEncode(doc), isNot(contains('非链接内容')));
    expect(doc['rows'].single['text'], original['text']);
    expect(doc['rows'].single['image'], '');
    expect(original['image'], id);
    final rows = await installSnapshot(store, jsonDecode(jsonEncode(doc)), [
      original,
      private,
    ]);
    expect(rows.first['image'], id);
    expect(rows.first['rebuilt'], isFalse);
    expect(rows.last, private);
    expect(await store.image(id).readAsBytes(), [1, 2, 3]);
  });

  test('无原图时根据 URL 生成二维码，复用本地缓存，链接修改或缓存丢失后重建', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final rendered = <String>[];
    messenger.setMockMethodCallHandler(ios, (call) async {
      expect(call.method, 'makeQR');
      rendered.add(call.arguments);
      return Uint8List.fromList([7, 8, 9]);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ios, null));
    final store = Storage(dir);
    final photo = {
      ...fresh(1),
      'name': '链接',
      'text': 'https://example.org/a',
      'image': newId(),
    };
    final legacy = {
      'version': 1,
      'rows': [Map.of(photo)],
      'photos': {photo['image']: 'invalid base64'},
      'settings': <String, dynamic>{},
    };
    var rows = await installSnapshot(store, legacy, []);
    expect(rows.single['rebuilt'], isTrue);
    final id = rows.single['image'];
    expect(await store.image(id).readAsBytes(), [7, 8, 9]);
    rows = await installSnapshot(store, snapshot(rows, {}), rows);
    expect(rows.single['image'], id);
    expect(rendered, [photo['text']]);
    photo['text'] = 'wxp://example/abc';
    rows = await installSnapshot(store, snapshot([photo], {}), rows);
    expect(rendered.last, photo['text']);
    expect(await store.image(id).exists(), isFalse);
    await store.image(rows.single['image']).delete();
    final reloaded = await store.load();
    expect(rendered, hasLength(3));
    expect(await store.image(reloaded.single['image']).exists(), isTrue);
    expect(snapshot(reloaded, {})['photos'], isEmpty);
  });
}
