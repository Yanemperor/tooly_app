part of 'home.dart';

extension Sharing on ShelfController {
  bool get guest => shares.selected != null;

  Future<void> clearGuestCache(ShareLink link) async {
    if (!validId(link.id)) return;
    final dir = Directory('${personal.dir.path}/shared-${link.id}');
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      toast('无法清理共享缓存，请检查本机存储');
    }
  }

  Future<void> startSharing() async {
    await shares.restore();
    if (shares.mine == null && shares.received.isEmpty) return;
    try {
      await account.restore();
    } on AccountError {
      // Keep the saved choice for the next verified launch.
      shares.selected = null;
      shares.received = [];
      shares.bind(store, shares.mine);
      return;
    }
    if (account.userId != shares.viewer) {
      await disconnect();
      return;
    }
    shares.bind(store, shares.mine);
    if (guest) {
      try {
        await switchData(shares.selected);
      } on ShareError catch (e) {
        if (e.code == 403) {
          await clearGuestCache(shares.active!);
          await shares.persist(
            shares.mine,
            shares.received.where((l) => l.id != shares.selected).toList(),
            null,
          );
        } else {
          shares.selected = null;
        }
      }
    }
  }

  Future<List<String>> pendingSpaces() async {
    final pending = <String>[];
    if (personal.hasPending) pending.add('自己');
    for (final link in shares.received) {
      if (link.id == shares.selected) {
        if (store.hasPending) pending.add(link.email);
      } else if (validId(link.id)) {
        final cached = Storage(
          Directory('${personal.dir.path}/shared-${link.id}'),
        );
        if (await cached.hasSavedPending()) pending.add(link.email);
      }
    }
    return pending;
  }

  Future<void> disconnect() async {
    if (shares.viewer == null) return;
    if (guest) await switchData(null, refresh: false);
    if (store.settings.containsKey('id')) {
      await store.install(rows, rows, milkSettings);
    }
    shares.bind(store, null);
    for (final link in shares.received) {
      await clearGuestCache(link);
    }
    await shares.persist(null, [], null);
    shares.viewer = null;
    update();
  }

  Future<void> catalog(RowData data) async {
    final mine = data['mine'] == null ? null : ShareLink.from(data['mine']);
    final links = [for (final m in data['received']) ShareLink.from(m)];
    if (guest && !links.any((l) => l.id == shares.selected)) {
      await switchData(null, refresh: false);
    }
    for (final old in shares.received) {
      if (!links.any((l) => l.id == old.id)) await clearGuestCache(old);
    }
    await shares.persist(mine, links, shares.selected);
    if (!guest) shares.bind(store, mine);
    update();
  }

  Future<void> switchData(String? id, {bool refresh = true}) async {
    final link =
        id == null
            ? shares.mine
            : shares.received.firstWhere((l) => l.id == id);
    final own = id == null;
    final target =
        own
            ? personal
            : Storage(
              await Directory('${personal.dir.path}/shared-$id').create(),
            );
    var next = await target.load();
    if (link != null && refresh) {
      next = await pull(target, next, link);
    }
    await shares.persist(shares.mine, shares.received, id);
    store = target;
    shares.bind(store, link);
    rows
      ..clear()
      ..addAll(next);
    search = '';
    await loadMilkSettings(
      own && store.settings.isEmpty ? null : store.settings,
    );
    syncReminders();
  }

  Future<List<RowData>> pull(
    Storage target,
    List<RowData> old,
    ShareLink link, [
    RowData? downloaded,
  ]) async {
    RowData? doc;
    try {
      doc = await shares.download(target, old, link, downloaded);
    } on ShareError catch (e) {
      if (!target.hasPending || ![400, 409, 413, 422].contains(e.code)) rethrow;
      if (!await ask(
        '离线修改未能同步',
        '共享数据或权限已变更。重新载入将丢弃此空间待同步的修改。取消后可先导出本机数据。',
        '重新载入',
      )) {
        throw const ShareError('已保留本机修改，等待处理');
      }
      doc = await shares.download(target, old, link, null, reset: true);
    }
    if (doc == null) return old;
    final settings = doc['settings'] as RowData;
    for (final key in ['feedingSettings', 'pumpingSettings']) {
      final pref = settings[key];
      if (pref is! RowData ||
          !_intervals.containsKey(pref['minutes']) ||
          pref['since'] is! int ||
          (pref['since'] as int).abs() > 8640000000000000) {
        throw const FormatException();
      }
    }
    return installSnapshot(
      target,
      doc,
      old,
      keepLocalPhotos: identical(target, personal),
    );
  }

  Future<void> refreshData([RowData? downloaded]) async {
    final link = shares.active;
    if (link == null) return;
    try {
      final next = await pull(store, rows, link, downloaded);
      if (!identical(next, rows)) {
        rows
          ..clear()
          ..addAll(next);
        await loadMilkSettings(store.settings);
        syncReminders();
      }
    } on ShareError catch (e) {
      if (e.code == 401) {
        if (guest) await switchData(null, refresh: false);
        await account.restore();
        if (account.userId != shares.viewer) {
          shares.received = [];
          shares.mine = null;
          shares.bind(store, null);
          update();
        }
      }
      if (e.code == 403) {
        if (guest) {
          await switchData(null, refresh: false);
          await clearGuestCache(link);
          await shares.persist(
            shares.mine,
            shares.received.where((l) => l.id != link.id).toList(),
            null,
          );
        } else {
          await shares.persist(null, shares.received, null);
          shares.bind(store, null);
        }
        update();
      }
      rethrow;
    }
  }

  bool get canRefresh =>
      ready &&
      !isClosed &&
      !busy &&
      Get.currentRoute == '/' &&
      Get.isDialogOpen != true &&
      Get.isBottomSheetOpen != true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  // The network check must not lock navigation. Discard a late response if
  // the viewer switched context, started editing or saved another revision.
  Future<void> autoRefresh() async {
    if (!canRefresh || checkingShares || account.userId == null) return;
    final link = shares.active;
    if (link == null) return;
    final source = store;
    final prefs = store.settings;
    bool current() =>
        canRefresh &&
        identical(source, store) &&
        identical(prefs, store.settings) &&
        identical(link, shares.active);
    checkingShares = true;
    try {
      // Check connectivity without blocking navigation while offline.
      final result = await shares.changes(link, prefs);
      if (current() && source.hasPending) {
        await shareTask(refreshData);
        return;
      }
      if (current() &&
          (result['reset'] == true ||
              result['nextCursor'] != prefs['revision'])) {
        await shareTask(() => refreshData(result));
      }
    } on ShareError catch (e) {
      if (current() && (e.code == 401 || e.code == 403)) {
        await shareTask(refreshData);
      }
    } finally {
      checkingShares = false;
    }
  }

  Future<void> shareTask(Future<void> Function() action) async {
    if (busy) return;
    switching = true;
    update();
    try {
      await guard(action);
    } finally {
      switching = false;
      update();
    }
  }

  Future<void> chooseOwner() async {
    final selected = await choose('切换数据 · 提醒随之切换', [
      '自己',
      for (final l in shares.received) l.email,
      if (shares.active != null) '刷新当前数据',
    ]);
    if (selected == null) return;
    await shareTask(() async {
      if (selected == '刷新当前数据') {
        await refreshData();
        return;
      }
      final id =
          selected == '自己'
              ? null
              : shares.received.firstWhere((l) => l.email == selected).id;
      await switchData(id, refresh: id != null);
      if (id == null) await refreshData();
    });
  }
}

class _SharingPage extends StatefulWidget {
  const _SharingPage();
  @override
  State<_SharingPage> createState() => _SharingPageState();
}

class _SharingPageState extends State<_SharingPage> {
  final c = Get.find<ShelfController>();
  final input = TextEditingController();
  bool visible = false;
  bool loading = true, applying = false;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final route = ModalRoute.of(context);
    final viewer = c.account.userId;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (viewer == null) throw const ShareError('请重新登录');
      c.shares.viewer = viewer;
      final status = await c.shares.request('status', {});
      // A response may arrive after the user has already gone back.
      if (!mounted || route?.isCurrent != true) return;
      if (viewer != c.account.userId) throw const ShareError('请重新登录');
      final replacing =
          status['mine'] != null &&
          c.personal.settings['id'] != status['mine']['id'];
      if (replacing &&
          !await ask(
            '已有云端共享',
            '该账号已开启共享。载入后将替换本机个人记录，请先导出需要保留的数据。',
            '载入共享数据',
          )) {
        if (mounted && route?.isCurrent == true) Get.back();
        return;
      }
      if (!mounted || route?.isCurrent != true) return;
      setState(() => applying = true);
      if (replacing ||
          status['mine'] != null &&
              !c.guest &&
              !c.shares.initialized(
                c.personal.settings,
                ShareLink.from(status['mine']),
              )) {
        if (c.guest) await c.switchData(null, refresh: false);
        final next = await c.pull(
          c.personal,
          c.rows,
          ShareLink.from(status['mine']),
        );
        c.rows
          ..clear()
          ..addAll(next);
        await c.loadMilkSettings(c.store.settings);
        c.syncReminders();
      }
      await c.catalog(status);
    } on ShareError catch (e) {
      error = e.message;
    } catch (_) {
      error = '无法加载共享数据，请重试';
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
          applying = false;
        });
      }
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> enable() async {
    if (!await ask(
      '开启共享？',
      '个人数据会同步到服务器，照片仅同步链接。默认只开放记录，接收者可以查看、修改和删除已开放的内容。你可以在权限设置中调整。',
      '开启共享',
    )) {
      return;
    }
    await c.shareTask(() async {
      final prefs = {...c.milkSettings, 'permissions': _defaults};
      final operations = initialOperations(c.rows, prefs);
      final result = await c.shares.request('enable', {
        'operations': operations,
      });
      await c.catalog(result);
      await c.store.install(
        c.rows,
        c.rows,
        initialSettings(operations, prefs, c.shares.mine!.id, c.shares.viewer!),
      );
      visible = false;
    });
  }

  Future<void> disable() async {
    if (!await ask(
      '关闭共享？',
      '将保留本机最新数据，删除服务器共享副本并撤销所有访问权限。已导出的副本无法收回。',
      '关闭共享',
    )) {
      return;
    }
    await c.shareTask(() async {
      await c.refreshData();
      await c.catalog(
        await c.shares.request('disable', {
          'revision': c.store.settings['revision'],
        }, c.shares.mine),
      );
    });
  }

  @override
  Widget build(BuildContext context) => GetBuilder<ShelfController>(
    builder: (c) {
      final s = c.shares;
      final code = s.mine?.code;
      return PopScope(
        canPop: !applying && !c.switching,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('数据共享'),
            actions: [
              TextButton(
                onPressed:
                    loading || error != null || c.switching
                        ? null
                        : () => Get.to(() => const _PermissionsPage()),
                child: const Text('权限设置'),
              ),
            ],
          ),
          body:
              loading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null
                  ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(error!),
                        TextButton(onPressed: _load, child: const Text('重试')),
                      ],
                    ),
                  )
                  : AbsorbPointer(
                    absorbing: c.switching,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (c.switching) const LinearProgressIndicator(),
                        const _Heading('我的数据'),
                        _Panel([
                          SwitchListTile.adaptive(
                            title: const Text('开启共享'),
                            value: code != null,
                            subtitle: Text(
                              c.guest
                                  ? '请回首页切换到自己后管理共享'
                                  : code == null
                                  ? '默认仅共享记录'
                                  : '可在右上角调整共享范围',
                            ),
                            onChanged:
                                c.guest
                                    ? null
                                    : (v) => v ? enable() : disable(),
                          ),
                          if (code != null)
                            ListTile(
                              title: Text(visible ? code : '****'),
                              subtitle: const Text('共享码'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: visible ? '隐藏共享码' : '显示共享码',
                                    icon: Icon(
                                      visible
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                    onPressed:
                                        () =>
                                            setState(() => visible = !visible),
                                  ),
                                  IconButton(
                                    tooltip: '复制共享码',
                                    icon: const Icon(Icons.copy_rounded),
                                    onPressed: () async {
                                      await Clipboard.setData(
                                        ClipboardData(text: code),
                                      );
                                      toast('共享码已复制');
                                    },
                                  ),
                                ],
                              ),
                            ),
                        ]),
                        const _Heading('接收共享'),
                        _Panel([
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: TextField(
                              controller: input,
                              autocorrect: false,
                              decoration: InputDecoration(
                                hintText: '输入共享码',
                                suffixIcon: TextButton(
                                  onPressed: () {
                                    final value = input.text.trim();
                                    if (value.isEmpty) {
                                      toast('请输入共享码');
                                      return;
                                    }
                                    c.shareTask(() async {
                                      await c.catalog(
                                        await s.request('join', {
                                          'code': value,
                                        }),
                                      );
                                      input.clear();
                                      toast('已接收，可在首页右上角切换');
                                    });
                                  },
                                  child: const Text('接收'),
                                ),
                              ),
                            ),
                          ),
                          for (final l in s.received)
                            ListTile(
                              title: Text(l.email),
                              trailing: TextButton(
                                child: const Text('退出'),
                                onPressed: () async {
                                  if (await ask(
                                    '退出共享？',
                                    '退出后需要重新输入共享码才能查看 ${l.email} 的数据。',
                                    '退出',
                                  )) {
                                    await c.shareTask(() async {
                                      final target = Storage(
                                        Directory(
                                          '${c.personal.dir.path}/shared-${l.id}',
                                        ),
                                      );
                                      final cached = await target.load();
                                      if (target.hasPending) {
                                        await s.flush(target, cached, l);
                                      }
                                      await c.catalog(
                                        await s.request('leave', {}, l),
                                      );
                                    });
                                  }
                                },
                              ),
                            ),
                        ]),
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('切换后，修改会同步给共享者，本机提醒也将跟随切换。账号和登录状态保持不变。'),
                        ),
                        if (s.active != null && c.store.hasPending)
                          Text(
                            '本机有 ${c.store.settings["pending"].length} 项修改待同步，联网后自动重试。',
                          ),
                        if (s.active != null)
                          OutlinedButton(
                            onPressed: () => c.shareTask(c.refreshData),
                            child: const Text('刷新当前数据'),
                          ),
                      ],
                    ),
                  ),
        ),
      );
    },
  );
}
