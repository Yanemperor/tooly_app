import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:tooly_app/common/base/paged_controller.dart';

void main() {
  test('失败后保留列表和页码，重试同一页，末页不再请求', () async {
    final calls = <int>[];
    var offline = false;
    final c = PagedController<int>((page, size) async {
      calls.add(page);
      if (offline) throw StateError('offline');
      return page == 1 ? [1, 2] : [3];
    }, pageSize: 2);
    addTearDown(c.dispose);
    await c.refresh();
    offline = true;
    await c.loadMore();
    expect(c.error, isA<StateError>());
    expect(c.page, 1);
    expect(c.hasMore, isTrue);
    await c.refresh();
    expect(c.items, [1, 2]);
    offline = false;
    await c.loadMore();
    await c.loadMore();
    expect(c.error, isNull);
    expect(c.items, [1, 2, 3]);
    expect(calls, [1, 2, 1, 2]);
  });

  test('首次失败和空列表可区分', () async {
    var fail = true;
    final c = PagedController<int>((_, __) async {
      if (fail) throw const FormatException();
      return [];
    });
    addTearDown(c.dispose);
    await c.refresh();
    expect(c.page, 0);
    expect(c.error, isNotNull);
    fail = false;
    await c.refresh();
    expect(c.error, isNull);
    expect(c.page, 1);
    expect(c.hasMore, isFalse);
  });

  test('过期请求与销毁后的结果不会覆盖当前状态', () async {
    final pending = Completer<List<int>>();
    var count = 0;
    final c = PagedController<int>(
      (_, __) async => ++count == 2 ? [2] : pending.future,
    );
    final first = c.refresh();
    await c.loadMore();
    expect(count, 1);
    await c.refresh();
    pending.complete([1]);
    await first;
    expect(c.items, [2]);
    final last = c.refresh();
    c.dispose();
    await last;
    expect(c.items, [2]);
  });

  test('刷新失败后重试第一页，保留原内容直到刷新成功', () async {
    final pages = <int>[];
    final controller = PagedController<int>((page, _) async {
      pages.add(page);
      if (pages.length == 3) throw StateError('offline');
      return [pages.length];
    }, pageSize: 1);
    addTearDown(controller.dispose);
    await controller.refresh();
    await controller.loadMore();
    await controller.refresh();
    expect(controller.refreshFailed, isTrue);
    expect(controller.items, [1, 2]);
    await controller.retry();
    expect(pages, [1, 2, 1, 1]);
    expect(controller.items, [4]);
    expect(controller.refreshFailed, isFalse);
  });
}
