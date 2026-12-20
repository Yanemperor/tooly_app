import 'package:tooly_app/app/modules/suiyong/home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tooly_app/main.dart';
import 'package:tooly_app/common/base/paged_controller.dart';
import 'package:tooly_app/widgets/paged_list.dart';
import 'package:tooly_app/widgets/al_search_bar.dart';

void main() {
  testWidgets('启动无需网络配置且只有一个导航栈', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ios,
      (call) async => null,
    );
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.text('文案'), findsNWidgets(2));
    expect(find.textContaining('无法读取'), findsOneWidget);
    expect(find.byType(Navigator), findsOneWidget);
  });

  testWidgets('搜索框清空后通知调用方，外部控制器仍可使用', (tester) async {
    final controller = TextEditingController(text: 'abc');
    addTearDown(controller.dispose);
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AlSearchBar(
            controller: controller,
            onChanged: (s) => result = s,
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.clear));
    expect(result, '');
    expect(controller.text, '');
    await tester.pumpWidget(const SizedBox());
    controller.text = 'new';
    expect(tester.takeException(), isNull);
  });

  testWidgets('分页加载失败后显示重试，恢复后追加结果', (tester) async {
    var offline = true;
    final controller = PagedController<String>((page, _) async {
      if (page == 1) return ['A', 'B'];
      if (offline) throw StateError('offline');
      return ['C'];
    }, pageSize: 2);
    addTearDown(controller.dispose);
    await controller.refresh();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PagedList<String>(
            controller: controller,
            itemBuilder: (_, item) => Text(item),
          ),
        ),
      ),
    );
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    expect(find.text('没有更多了'), findsNothing);
    offline = false;
    await tester.tap(find.text('加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    expect(find.text('没有更多了'), findsOneWidget);
  });
}
