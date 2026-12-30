part of 'home.dart';

Future<bool> launch(String s) async {
  try {
    return await ios.invokeMethod<bool>('open', s) ?? false;
  } catch (_) {
    return false;
  }
}

Future<bool> openWebLink(String method, String url) {
  if (method == '支付宝') {
    return launch(
      'alipays://platformapi/startapp?appId=20000067&url=${Uri.encodeComponent(url)}',
    );
  }
  return launch(url);
}

Future<String> scan(String path) async {
  final codes = await ios.invokeListMethod<String>('scan', path) ?? [];
  if (codes.isEmpty) {
    toast('未识别到二维码，可手动填写内容');
    return '';
  }
  return codes.length == 1
      ? codes.first
      : await choose('选择要保存的二维码', codes) ?? '';
}

extension Actions on ShelfController {
  void edit(RowData r) {
    if (!busy) Get.to(() => Editor(row: r));
  }

  Future<void> details(RowData r) async {
    await Get.bottomSheet(
      SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            Text(r['name'], style: Get.textTheme.headlineSmall),
            const SizedBox(height: 14),
            if (BirthDates.fromRow(r) case final dates?) ...[
              Text(dates.label),
              const SizedBox(height: 8),
            ],
            Text(birthdayLabel(r, details: true)),
            if (r['birthday'] && r['notify'])
              Text("${clockLabel(r)} · ${nodes.where((n) => r[n]).join('、')}"),
            const SizedBox(height: 16),
            if (r['note'] != '') ...[
              SelectableText(r['note'], style: Get.textTheme.bodyMedium),
              const SizedBox(height: 24),
            ],
            FilledButton(
              onPressed: () {
                Get.back();
                edit(r);
              },
              child: const Text('编辑朋友'),
            ),
          ],
        ),
      ),
      backgroundColor: Get.theme.colorScheme.surface,
    );
  }

  Future<void> copy(RowData r) => guard(() async {
    if (!rows.contains(r)) return;
    try {
      await Clipboard.setData(ClipboardData(text: r['text']));
    } catch (_) {
      toast('复制失败，请重试');
      return;
    }
    toast('已复制');
    if (r['once']) {
      try {
        await change(r, remove: true);
      } catch (_) {
        toast('已复制，但未能移除一次性文案');
        return;
      }
    }
    final target = r['target'];
    if (target != targets.first && !await launch(schemes[target] ?? r['url'])) {
      toast('已复制，无法打开目标 App');
    }
    await Future.delayed(const Duration(milliseconds: 450));
  });
  Future<void> openPhoto(RowData r) => guard(() async {
    if (r['text'] == '' && r['image'] == '') {
      Get.to(() => Editor(row: r));
      return;
    }
    if (r['text'] == '') {
      final code = await scan(store.image(r['image']).path);
      if (code != '') {
        r = {...r, 'text': code};
        await change(r);
      }
    }
    final method = r['method'];
    if (webLink(r['text']) && (method == '浏览器' || method == '支付宝')) {
      if (await openWebLink(method, r['text'])) return;
      toast('无法打开$method，请选择其他方式');
    }
    await photoMenu(r, preferred: method);
  });
  Future<void> photoMenu(RowData r, {String? preferred}) async {
    final String s = r['text'];
    final file = store.image(r['image']);
    final isWeb = webLink(s);
    final method = preferred == '微信' || preferred == '支付宝' ? preferred : null;
    final choice = await choose(
      "${method == null || (isWeb && method == '支付宝') ? '' : '请在$method内从相册识别。'}${s.isEmpty ? '未识别到二维码' : s}\n动态码失效时请重新获取。",
      [
        if (isWeb) '浏览器',
        if (isWeb || method != null) ...['微信', '支付宝'],
        if (s != '') '复制内容',
        if (r['image'] != '') ...[r['rebuilt'] ? '查看二维码' : '查看原图', '保存到相册'],
        '编辑照片',
      ],
    );
    if (choice == null) return;
    if (choice == '编辑照片') {
      Get.to(() => Editor(row: r));
      return;
    }
    if (choice == '查看原图' || choice == '查看二维码') {
      await Get.to(
        () => Scaffold(
          appBar: AppBar(title: Text(r['name'])),
          body: Center(
            child: InteractiveViewer(maxScale: 10, child: Image.file(file)),
          ),
        ),
      );
      return;
    }
    try {
      if (choice == '复制内容') {
        await Clipboard.setData(ClipboardData(text: s));
        toast('已复制');
      } else if (choice == '保存到相册') {
        toast(
          await ios.invokeMethod('save', file.path)
              ? '已保存，可从支付 App 的相册扫码'
              : '保存失败，请检查相册权限',
        );
      } else {
        if (isWeb && (choice == '支付宝' || choice == '浏览器')) {
          if (await openWebLink(choice, s)) return;
        } else {
          if (choice != '浏览器' &&
              !await ask('打开$choice', '仅打开应用，请手动从相册识别二维码。', '打开')) {
            return;
          }
          if (await launch(schemes[choice]!)) return;
        }
        toast('无法打开，请保存图片后从相册扫码');
        await photoMenu(r);
      }
    } catch (_) {
      toast('操作失败，请检查系统权限');
    }
  }

  Future<void> authorize() async {
    try {
      if (await ios.invokeMethod('authorize') != true) {
        toast('未获通知权限，请在系统设置中允许通知');
      }
    } catch (_) {
      toast('通知授权失败');
    }
    syncReminders();
  }

  Widget _systemLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      label,
      style: Get.textTheme.labelLarge?.copyWith(
        color: Get.theme.colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget settings() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
    children: [
      if (allows(feedingKind) || allows(leftPumpKind)) const _Heading('功能设置'),
      _Panel([
        if (allows(feedingKind))
          ListTile(
            leading: const Icon(Icons.child_care_rounded),
            title: const Text('喂奶设置'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Get.to(() => const _FeedingSettingsPage()),
          ),
        if (allows(leftPumpKind))
          ListTile(
            leading: const Icon(Icons.water_drop_outlined),
            title: const Text('吸奶器提醒'),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Get.to(() => const _FeedingSettingsPage(pumping: true)),
          ),
      ]),
      const SizedBox(height: 12),
      const _Heading('系统设置'),
      _systemLabel(guest ? '共享数据 · ${shares.active!.email}' : '本机数据'),
      _Panel([
        if (!guest)
          ListTile(
            leading: const Icon(Icons.key_outlined),
            title: Text(store.backupStatus),
            subtitle: const Text('自动保存文字和二维码内容，不含原图。重装时如钥匙串仍可用，将自动恢复并重新生成二维码。'),
            onTap:
                () => guard(() async {
                  await store.backup(rows);
                  update();
                  toast(store.backupStatus);
                }),
          ),
        ListTile(
          leading:
              _exporting
                  ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                  : const Icon(Icons.ios_share),
          title: Text(_exporting ? '正在导出完整备份…' : '导出完整备份'),
          onTap:
              _exporting
                  ? null
                  : () => guard(() async {
                    _exporting = true;
                    update();
                    try {
                      await exportBackup();
                    } finally {
                      _exporting = false;
                      update();
                    }
                  }),
        ),
        if (!guest)
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('从文件恢复'),
            onTap:
                () => guard(() async {
                  final path = await ios.invokeMethod<String>('import');
                  if (path == null) return;
                  try {
                    if (await store.restore(
                      File(path),
                      rows,
                      (file) => ios.invokeMethod<void>('check', file.path),
                      (n) => ask(
                        store.upload == null ? '覆盖本机数据？' : '覆盖本机和共享数据？',
                        '备份中有 $n 条记录。当前记录将被全部替换。',
                        '覆盖恢复',
                      ),
                    )) {
                      syncReminders();
                      toast('已恢复本机数据');
                      if (vitaminPlan != null ||
                          rows.any(
                            (r) =>
                                r['kind'] == 2 && r['birthday'] && r['notify'],
                          )) {
                        await authorize();
                      }
                    }
                  } finally {
                    await discard(File(path));
                  }
                }),
          ),
      ], indent: 52),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 12),
        child: Text(
          '完整备份含未加密的原图和个人信息，请妥善保管。删除 App 前请先导出。',
          style: Get.textTheme.bodySmall,
        ),
      ),
      _systemLabel('提醒'),
      _Panel([
        ListTile(
          leading: const Icon(Icons.notifications_none_rounded),
          title: Text('通知 · $status'),
          subtitle: Text('已安排 $count 条提醒，最多 64 条。请定期打开应用刷新。'),
          trailing: const Icon(Icons.chevron_right),
          onTap:
              () => guard(() async {
                if (status == '未请求') {
                  await authorize();
                } else if (await ios.invokeMethod('settings') != true) {
                  toast('请手动打开系统设置');
                }
              }),
        ),
        ListTile(
          leading: const Icon(Icons.event_outlined),
          title: const Text('记录最后签名日期'),
          subtitle: Text(
            signed == null
                ? '选填，按签名后第 6 天上午 9 点提醒'
                : '上次签名 ${ymd(signed!)} · 提醒日期为估算值',
          ),
          onTap:
              () => guard(() async {
                final today = DateTime.now();
                final date = await showDatePicker(
                  context: Get.context!,
                  firstDate: DateTime(2000),
                  lastDate: today,
                  initialDate: today,
                );
                if (date == null) return;
                await ios.invokeMethod('signed', ymd(date));
                signed = date;
                personal.signature = ymd(date);
                await personal.backup(guest ? await personal.load() : rows);
                await authorize();
              }),
          trailing:
              signed == null
                  ? null
                  : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed:
                        () => guard(() async {
                          await ios.invokeMethod('signed', '');
                          signed = null;
                          personal.signature = '';
                          await personal.backup(
                            guest ? await personal.load() : rows,
                          );
                          syncReminders();
                        }),
                  ),
        ),
      ], indent: 52),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 24),
        child: Text(
          '免费个人签名通常为 7 天，以实际描述文件为准。请提前续签，尽量使用相同团队和应用标识覆盖安装。签名到期可能无法启动，通知也可能受系统权限、专注模式影响。',
          style: Get.textTheme.bodySmall,
        ),
      ),
      Text(
        '随用 $version',
        textAlign: TextAlign.center,
        style: Get.textTheme.bodySmall,
      ),
      const SizedBox(height: 16),
    ],
  );
}

String clockLabel(RowData r) => TimeOfDay(
  hour: r['minute'] ~/ 60,
  minute: r['minute'] % 60,
).format(Get.context!);
