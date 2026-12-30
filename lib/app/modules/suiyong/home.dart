import 'dart:async';
import 'dart:io';
import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoPicker;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'data.dart';
import 'storage.dart';
import 'share_data.dart';
import 'account.dart';
part 'profile.dart';
part 'sharing.dart';
part 'permissions.dart';
part 'editor.dart';
part 'actions.dart';
part 'feeding.dart';
part 'vitamins.dart';
part 'feeding_settings.dart';
part 'feeding_history.dart';
part 'dashboard.dart';

enum _Tab {
  home('首页', Icons.home_outlined),
  features('功能', Icons.grid_view_rounded),
  profile('我的', Icons.person_outline_rounded);

  const _Tab(this.label, this.icon);
  final String label;
  final IconData icon;
}

const ios = MethodChannel('suiyong');
const icons = [
  Icons.notes_rounded,
  Icons.photo_library_outlined,
  Icons.people_outline_rounded,
  Icons.history_rounded,
];
void toast(String msg) {
  final context = Get.context;
  if (context == null) return;
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
}

Future<bool> ask(String title, String body, String yes) async =>
    await Get.dialog<bool>(
      AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;
Future<String?> choose(String title, List<String> items) =>
    Get.bottomSheet<String>(
      SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(title, maxLines: 5, overflow: TextOverflow.ellipsis),
            ),
            for (final s in items)
              ListTile(title: Text(s), onTap: () => Get.back(result: s)),
          ],
        ),
      ),
      backgroundColor: Get.theme.colorScheme.surface,
    );

class ShelfController extends GetxController with WidgetsBindingObserver {
  late Storage store;
  late Storage personal;
  late final shares = Shares(account);
  bool switching = false, checkingShares = false;
  final rows = <RowData>[];
  _Tab _tab = _Tab.home;
  int count = 0;

  void _select(_Tab tab) {
    FocusManager.instance.primaryFocus?.unfocus();
    _tab = tab;
    update();
  }

  final account = RyuAccount();

  void _openSettings() {
    Get.to(
      () => GetBuilder<ShelfController>(
        builder:
            (c) => Scaffold(
              appBar: AppBar(title: const Text('设置')),
              body: c.settings(),
            ),
      ),
      routeName: '/settings',
    );
  }

  void _open(int kind) {
    if (!showsGroup(kind)) return;
    if (kind == 2) search = '';
    Get.to(() => _FeaturePage(kind), routeName: '/feature/$kind');
  }

  String search = '', status = '读取中', version = '', error = '';
  bool ready = false, busy = false, limited = false;
  DateTime? signed;
  DateTime? feedingSince;
  int feedingMinutes = 180;
  DateTime? pumpingSince;
  int pumpingMinutes = 180;
  DateTime now = DateTime.now();
  Timer? timer;
  Map<String, DateTime> dates = {};
  @override
  void onReady() {
    super.onReady();
    WidgetsBinding.instance.addObserver(this);
    ios.setMethodCallHandler((_) async => syncReminders());
    load();
  }

  Future<void> load() async {
    try {
      store = Storage(
        Directory((await ios.invokeMethod<String>('directory'))!),
        channel: ios,
      );
      version = await ios.invokeMethod<String>('version') ?? '';
      store.signature = await ios.invokeMethod<String>("signature") ?? "";
      rows
        ..clear()
        ..addAll(await store.load());
      await loadMilkSettings(store.settings.isEmpty ? null : store.settings);
      signed = DateTime.tryParse(store.signature);
      personal = store;
      await startSharing();
      ready = true;
      error = '';
      syncReminders();
      if (!guest) unawaited(autoRefresh());
      timer = Timer.periodic(const Duration(seconds: 15), (_) {
        unawaited(autoRefresh());
        if (dateOnly(now) != dateOnly(currentTime)) syncReminders();
      });
    } catch (_) {
      error = '无法读取本机数据或钥匙串，请解锁并检查存储空间后点按重试';
      update();
    }
  }

  @override
  void onClose() {
    timer?.cancel();
    shares.client.close(force: true);
    ios.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncReminders();
      unawaited(autoRefresh());
    }
  }

  bool syncing = false, again = false;
  void syncReminders() async {
    if (!ready || isClosed) return;
    now = currentTime;
    dates = {
      for (final r in rows)
        if (r['kind'] == 2 && r['birthday']) r['id']: upcoming(r, now).first,
    };
    update();
    if (syncing) {
      again = true;
      return;
    }
    syncing = true;
    try {
      final plan = vitaminPlan;
      final upcomingAlerts = [
        ...reminders(rows, now, signed: signed),
        if (plan != null) ...plan.evenings(now),
      ]..sort((a, b) {
        final byTime = (a['at'] as int).compareTo(b['at']);
        return byTime == 0 ? (a['id'] as String).compareTo(b['id']) : byTime;
      });
      final all = [
        if (plan?.milestone(now) case final alert?) alert,
        ...feedingReminders(now),
        ...pumpingReminders(now),
        ...upcomingAlerts,
      ];
      limited = all.length > 64;
      final info =
          (await ios.invokeMapMethod<String, dynamic>(
            'schedule',
            all.take(64).toList(),
          ))!;
      status = info['status'];
      count = info['count'];
      if (status == '已授权' && count != all.take(64).length) status = '部分调度失败';
      if (!isClosed) update();
      final id = await ios.invokeMethod<String>('tap');
      if (id != null && id.startsWith('vitamin.') && !isClosed) {
        if (allows(vitaminKind)) Get.to(() => const VitaminPage());
      } else if (id != null && id.startsWith('feeding.') && !isClosed) {
        if (allows(feedingKind)) Get.to(() => const FeedingPage());
      } else if (id != null && id.startsWith('pumping.') && !isClosed) {
        if (allows(leftPumpKind)) Get.to(() => const PumpingPage());
      } else if (id == 'signature' && !isClosed) {
        _select(_Tab.profile);
        _openSettings();
      } else if (id != null && !isClosed && allows(2)) {
        _select(_Tab.features);
        _open(2);
        final r = rows.firstWhereOrNull((r) => r['kind'] == 2 && r['id'] == id);
        if (r != null) await details(r);
      }
    } catch (_) {
      status = '提醒同步失败';
      if (!isClosed) update();
    } finally {
      syncing = false;
      if (again) {
        again = false;
        syncReminders();
      }
    }
  }

  bool _exporting = false;

  Future<void> exportBackup() async {
    final dir = await Directory.systemTemp.createTemp();
    final file = File('${dir.path}/随用-${ymd(DateTime.now())}.suiyong');
    try {
      await store.export(file, rows);
      await ios.invokeMethod('share', file.path);
    } finally {
      await discard(file);
      await dir.delete();
    }
  }

  Completer<void>? _activeAction;

  Future<void> guard(
    Future<void> Function() action, {
    bool wait = false,
  }) async {
    while (busy) {
      if (!wait) return;
      await _activeAction!.future;
    }
    _activeAction = Completer<void>();
    busy = true;
    try {
      await action();
      if (store.hasPending) toast("已保存到本机，联网后自动同步");
    } on ShareError catch (e) {
      toast(e.message);
    } on PlatformException catch (e) {
      toast(e.message ?? '系统操作失败');
    } catch (_) {
      toast('操作失败，请检查文件格式和可用空间');
    } finally {
      busy = false;
      _activeAction!.complete();
    }
  }

  DateTime get currentTime => DateTime.now();

  Future<void> change(RowData r, {bool remove = false, String? photo}) async {
    final next = rows.where((a) => a['id'] != r['id']).toList();
    if (!remove) {
      final now = currentTime.microsecondsSinceEpoch;
      next.add({
        ...r,
        'updated': now,
        'order': r['order'] == 0 ? now : r['order'],
      });
    }
    final staged = <File>[];
    try {
      if (photo != null) {
        final file = store.image(r['image']);
        staged.add(file);
        await File(photo).copy(file.path);
      } else if (!remove &&
          r['kind'] == 1 &&
          r['rebuilt'] &&
          !rows.any(
            (prev) => prev['id'] == r['id'] && prev['text'] == r['text'],
          )) {
        await store.rebuildQr(next.last, staged);
      }
      await store.commit(next, rows);
    } catch (_) {
      for (final file in staged) {
        await discard(file);
      }
      rethrow;
    }
    rows
      ..clear()
      ..addAll(next);
    if (r['kind'] == vitaminKind ||
        r['kind'] == 2 ||
        milkReminderEnabled(r['kind'])) {
      syncReminders();
    } else {
      update();
    }
  }

  Future<void> reorderText(int from, int to) => guard(() async {
    final items = list(0);
    if (to > from) to--;
    final pinned = items.where((r) => r['pin']).length;
    to =
        from < pinned
            ? to.clamp(0, pinned - 1)
            : to.clamp(pinned, items.length - 1);
    if (from == to) return;
    final moved = items.removeAt(from);
    items.insert(to, moved);
    final next = [
      ...rows.where((r) => r['kind'] != 0),
      for (var i = 0; i < items.length; i++)
        {...items[i], 'order': items.length - i},
    ];
    final previous = rows.toList();
    rows
      ..clear()
      ..addAll(next);
    update();
    try {
      await store.commit(next, previous);
      update();
    } catch (_) {
      rows
        ..clear()
        ..addAll(previous);
      update();
      rethrow;
    }
  });

  List<RowData> list(int k) {
    final result =
        rows
            .where(
              (r) =>
                  r['kind'] == k &&
                  (k != 2 ||
                      r['name'].toLowerCase().contains(search.toLowerCase())),
            )
            .toList();
    result.sort((a, b) {
      if (k == 2) {
        final diff = (dates[a['id']] ?? DateTime.utc(9999)).compareTo(
          dates[b['id']] ?? DateTime.utc(9999),
        );
        if (diff != 0) return diff;
      } else if (a['pin'] != b['pin']) {
        return a['pin'] ? -1 : 1;
      }
      if (k == 0 && a['order'] != b['order']) {
        return b['order'].compareTo(a['order']);
      }
      return b['updated'].compareTo(a['updated']);
    });
    return result;
  }

  String birthdayLabel(RowData r, {bool details = false}) {
    final b = dates[r['id']];
    if (b == null) return '未设置生日';
    final days = b.difference(dateOnly(now)).inDays;
    final next = "${ymd(b)} · ${days == 0 ? '今天生日' : '还有 $days 天'}";
    final calendar = r['lunar'] ? '农历' : '公历';
    if (details && r['year'] != '') return '下次生日（$calendar） $next';
    return "$calendar ${r['year'] == '' ? '' : "${r['year']}年"}${r['lunar'] && r['leap'] ? '闰' : ''}${r['month']}月${r['day']}日\n$next";
  }
}

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) => GetBuilder<ShelfController>(
    builder:
        (c) => AbsorbPointer(
          absorbing: c.switching,
          child: Scaffold(
            appBar: AppBar(
              bottom:
                  c.switching && c._tab != _Tab.profile
                      ? const PreferredSize(
                        preferredSize: Size.fromHeight(3),
                        child: LinearProgressIndicator(),
                      )
                      : null,
              actions: [
                if (c.ready &&
                    c._tab == _Tab.home &&
                    c.shares.received.isNotEmpty)
                  TextButton.icon(
                    onPressed: c.chooseOwner,
                    icon: const Icon(Icons.expand_more),
                    label: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * .5,
                      ),
                      child: Text(
                        c.guest
                            ? c.shares.active!.email
                            : '自己 · ${c.shares.received.first.email}${c.shares.received.length > 1 ? " 等" : ""}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
              centerTitle: false,
              title: Text(
                c._tab.label,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            body:
                !c.ready
                    ? Center(
                      child:
                          c.error.isEmpty
                              ? const CircularProgressIndicator()
                              : TextButton(
                                onPressed: c.load,
                                child: Text(c.error),
                              ),
                    )
                    : switch (c._tab) {
                      _Tab.home => _Dashboard(c),
                      _Tab.features => _Features(c),
                      _Tab.profile => _Profile(c),
                    },
            bottomNavigationBar: NavigationBar(
              selectedIndex: c._tab.index,
              onDestinationSelected: (i) => c._select(_Tab.values[i]),
              destinations: [
                for (final tab in _Tab.values)
                  NavigationDestination(icon: Icon(tab.icon), label: tab.label),
              ],
            ),
          ),
        ),
  );
}

class _FeaturePage extends StatelessWidget {
  const _FeaturePage(this.kind);
  final int kind;

  @override
  Widget build(BuildContext context) => GetBuilder<ShelfController>(
    builder:
        (c) => Scaffold(
          appBar: AppBar(
            title: Text(tabs[kind]),
            actions: [
              if (kind < 3)
                IconButton(
                  tooltip: '新增',
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => c.edit(fresh(kind)),
                ),
            ],
          ),
          body: kind == feedingKind ? const RecordsTab() : _ItemList(c, kind),
        ),
  );
}

class _ItemList extends StatelessWidget {
  const _ItemList(this.c, this.k);
  final ShelfController c;
  final int k;

  @override
  Widget build(BuildContext context) {
    final items = c.list(k);
    Widget buildItem(BuildContext context, int i) {
      final r = items[i];
      return Slidable(
        key: ValueKey(r['id']),
        endActionPane: ActionPane(
          motion: const DrawerMotion(),
          children: [
            SlidableAction(
              onPressed: (_) => c.edit(r),
              label: '编辑',
              backgroundColor: Get.theme.colorScheme.primary,
            ),
            SlidableAction(
              onPressed:
                  (_) => c.guard(() async {
                    if (await ask('删除${tabs[k]}？', r['name'], '删除')) {
                      await c.change(r, remove: true);
                    }
                  }),
              label: '删除',
              backgroundColor: Get.theme.colorScheme.error,
            ),
          ],
        ),
        child: Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            leading:
                k == 1
                    ? r['image'] == ''
                        ? const Icon(Icons.add_photo_alternate_outlined)
                        : ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            c.store.image(r['image']),
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            cacheWidth: 200,
                            errorBuilder:
                                (_, __, ___) => const Icon(Icons.broken_image),
                          ),
                        )
                    : k == 2
                    ? const _Mark(Icons.person_outline_rounded)
                    : null,
            title: Row(
              children: [
                if (r['pin']) ...[
                  Icon(
                    Icons.push_pin_rounded,
                    size: 15,
                    color: Get.theme.colorScheme.primary,
                    semanticLabel: '置顶',
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    r['name'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  k == 0
                      ? r['text']
                      : k == 1
                      ? r['image'] == ''
                          ? '原图未备份 · 请补图'
                          : r['text'] == ''
                          ? '未识别 · 点按重试'
                          : "${r['rebuilt'] ? '已重建二维码' : '已保存内容'} · ${r['method']}"
                      : c.birthdayLabel(r),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (k == 0 && (r['once'] || r['target'] != targets.first))
                  Text(
                    [
                      if (r['once']) '一次性',
                      if (r['target'] != targets.first) r['target'],
                    ].join(' · '),
                    style: TextStyle(color: Get.theme.colorScheme.primary),
                  ),
              ],
            ),
            trailing:
                k == 0
                    ? FilledButton.tonal(
                      onPressed: () => c.copy(r),
                      child: const Text('复制'),
                    )
                    : k == 1
                    ? IconButton(
                      onPressed: () => c.photoMenu(r),
                      icon: const Icon(Icons.more_horiz),
                    )
                    : const Icon(Icons.chevron_right),
            onTap: () {
              if (k == 0) {
                c.edit(r);
              } else if (k == 1) {
                c.openPhoto(r);
              } else {
                c.details(r);
              }
            },
          ),
        ),
      );
    }

    return Column(
      children: [
        if (k == 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: SearchBar(
              elevation: const WidgetStatePropertyAll(0),
              leading: const Icon(Icons.search),
              hintText: '搜索姓名',
              onChanged: (s) {
                c.search = s;
                c.update();
              },
            ),
          ),
        if (k == 2 && c.limited) const Text('提醒总数已达 64 条，请定期打开随用刷新'),
        Expanded(
          child:
              items.isEmpty
                  ? Center(
                    child:
                        k == 2 && c.search != ''
                            ? const Text('没有匹配的朋友')
                            : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _Mark(icons[k]),
                                const SizedBox(height: 16),
                                Text(
                                  [
                                    '保存常用文字，轻点即可复制',
                                    '收藏二维码，随时查看原图',
                                    '记下朋友的生日，提前收到提醒',
                                  ][k],
                                ),
                                const SizedBox(height: 16),
                                FilledButton.icon(
                                  onPressed: () => c.edit(fresh(k)),
                                  icon: const Icon(Icons.add),
                                  label: Text('新增${tabs[k]}'),
                                ),
                              ],
                            ),
                  )
                  : k == 0
                  ? ReorderableListView.builder(
                    key: PageStorageKey(k),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: items.length,
                    onReorder: c.reorderText,
                    itemBuilder: buildItem,
                  )
                  : ListView.builder(
                    key: PageStorageKey(k),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: items.length,
                    itemBuilder: buildItem,
                  ),
        ),
      ],
    );
  }
}
