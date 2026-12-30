import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:tooly_app/app/modules/suiyong/account.dart';
import 'package:tooly_app/app/modules/suiyong/home.dart';
import 'package:tooly_app/app/modules/suiyong/storage.dart';

class AccountShelf extends ShelfController {
  AccountShelf(this._account);
  final RyuAccount _account;
  @override
  RyuAccount get account => _account;
  @override
  Future<void> load() async {
    personal = store = Storage(Directory.systemTemp);
    ready = true;
    update();
  }
}

void main() {
  late Dio client;
  late List<RequestOptions> requests;
  late int profileCode;
  Completer<void>? pending;
  late Completer<void> requested;
  late String nickname;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    pending = null;
    requested = Completer<void>();
    nickname = '小狸';
    profileCode = 0;
    requests = [];
    client = Dio();
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) async {
          requests.add(r);
          if (r.path == 'auth/me' && pending != null) {
            if (!requested.isCompleted) requested.complete();
            await pending!.future;
          }
          final user = {'email': 'a@example.org', 'nickname': nickname};
          final result = switch (r.path) {
            'auth/email/send-code' => {'success': true, 'codeLength': 6},
            'auth/email/login' => {'user': user, 'token': 'rys_test'},
            'auth/me' => {'user': user},
            _ => true,
          };
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: {
                'code': r.path == 'auth/me' ? profileCode : 0,
                'data': result,
              },
            ),
          );
        },
      ),
    );
  });

  testWidgets('我的支持邮箱验证码登录、返回个人页和退出', (t) async {
    Get.put<ShelfController>(AccountShelf(RyuAccount(client: client)));
    addTearDown(Get.reset);
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await tap('我的');
    expect(find.text('数据共享'), findsNothing);
    await tap('登录龙联账号');
    await t.enterText(find.byType(TextField), 'bad');
    await tap('获取验证码');
    expect(requests, isEmpty);
    await t.enterText(find.byType(TextField), ' A@Example.org ');
    await tap('获取验证码');
    const appId = 's2kwpnl37dcxld2wwnwvu';
    expect(requests.single.data, {'email': 'a@example.org', 'appId': appId});
    expect(find.textContaining('后重发'), findsOneWidget);
    await t.enterText(find.byType(TextField), '012345');
    await tap('登录');
    expect(requests.last.data['appId'], appId);
    expect(requests.last.data['code'], '012345');
    expect(
      requests.last.data['installationId'],
      matches(r'^[a-z0-9]+\.[a-f0-9]{32}$'),
    );
    expect(find.text('小狸'), findsOneWidget);
    expect(find.text('数据共享'), findsOneWidget);
    await tap('退出登录');
    await tap('退出登录');
    expect(find.text('数据共享'), findsNothing);
    expect(requests.last.path, 'session/logout');
    expect(requests.last.headers['Authorization'], 'Bearer rys_test');
    expect(find.text('登录龙联账号'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(key: 'ryulink.session'),
      isNull,
    );
  });

  testWidgets('我的重新进入静默获取账号，内容不变时不重建，变化和过期才更新', (t) async {
    final account = RyuAccount(client: client);
    Get.put<ShelfController>(AccountShelf(account));
    addTearDown(Get.reset);
    await t.pumpWidget(const GetMaterialApp(home: Home()));
    await t.pumpAndSettle();
    Future<void> tab(String label) async {
      await t.tap(find.widgetWithText(NavigationDestination, label));
      await t.pumpAndSettle();
    }

    FlutterSecureStorage.setMockInitialValues({'ryulink.session': 'rys_test'});
    await tab('我的');
    await tab('功能');
    pending = Completer<void>();
    await tab('我的');
    expect(requests.where((r) => r.path == 'auth/me'), hasLength(2));
    expect(find.text('请稍候…'), findsNothing);
    expect(find.text('a@example.org'), findsOneWidget);
    final title = t.widget<Text>(find.text('小狸'));
    pending!.complete();
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.text('小狸')), same(title));

    await tab('功能');
    nickname = '新昵称';
    await tab('我的');
    expect(find.text('新昵称'), findsOneWidget);
    await tab('功能');
    profileCode = 500;
    await tab('我的');
    expect(find.text('a@example.org'), findsOneWidget);
    await tab('功能');
    profileCode = 401;
    await tab('我的');
    expect(find.text('登录龙联账号'), findsOneWidget);
    expect(find.text('新昵称'), findsNothing);
  });

  test('后台请求合并，退出后迟到的响应不能恢复登录', () async {
    final account = RyuAccount(client: client);
    await account.login('a@example.org', '012345');
    pending = Completer<void>();
    final first = account.restore();
    expect(account.restore(), same(first));
    await requested.future;
    expect(requests.last.path, 'auth/me');
    await account.logout();
    pending!.complete();
    await first;
    expect(account.email, isNull);
  });

  test('重启可恢复会话，服务异常保留凭证，401 后清除', () async {
    await RyuAccount(client: client).login('a@example.org', '012345');
    final account = RyuAccount(client: client);
    profileCode = 500;
    await expectLater(account.restore(), throwsA(isA<AccountError>()));
    profileCode = 0;
    await account.restore();
    expect(account.nickname, '小狸');
    expect(requests.last.method, 'GET');
    expect(requests.last.headers['Authorization'], 'Bearer rys_test');
    profileCode = 401;
    await account.restore();
    expect(account.email, isNull);
    expect(
      await const FlutterSecureStorage().read(key: 'ryulink.session'),
      isNull,
    );
  });
}
