import 'package:flutter/material.dart';
import '../common/base/paged_controller.dart';

/// 外部负责控制器的首次 refresh 和 dispose。
class PagedList<T> extends StatelessWidget {
  const PagedList({
    super.key,
    required this.controller,
    required this.itemBuilder,
    this.empty = const Text('暂无数据'),
  });

  final PagedController<T> controller;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.items;
        final failed = controller.error != null;
        final showHeader = controller.refreshFailed && items.isNotEmpty;
        final retry = TextButton(
          onPressed: controller.retry,
          child: const Text('加载失败，点击重试'),
        );
        return RefreshIndicator(
          onRefresh: controller.refresh,
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (event) {
              if (event.depth == 0 &&
                  event.metrics.extentAfter < 160 &&
                  (event.scrollDelta ?? 0) > 0 &&
                  !failed) {
                controller.loadMore();
              }
              return false;
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: items.length + 1,
              itemBuilder: (context, index) {
                if (showHeader) {
                  if (index == 0) return retry;
                  index--;
                }
                if (index < items.length) {
                  return itemBuilder(context, items[index]);
                }
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: switch ((
                      controller.loading,
                      failed,
                      controller.hasMore,
                    )) {
                      (true, _, _) => const CircularProgressIndicator(),
                      (_, true, _) => retry,
                      (_, _, true) => TextButton(
                        onPressed: controller.loadMore,
                        child: Text(items.isEmpty ? '加载' : '加载更多'),
                      ),
                      _ => items.isEmpty ? empty : const Text('没有更多了'),
                    },
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
