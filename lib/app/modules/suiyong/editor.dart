part of 'home.dart';

class Editor extends StatefulWidget {
  const Editor({required this.row, super.key});
  final RowData row;
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final c = Get.find<ShelfController>();
  late final r = RowData.of(widget.row);
  late final int k = r['kind'];
  String? photo;
  String get path => photo ?? c.store.image(r['image']).path;
  bool working = false, dirty = false;
  int revision = 0;
  @override
  void dispose() {
    if (photo != null) discard(File(photo!));
    super.dispose();
  }

  void set(String key, dynamic value) => setState(() {
    dirty = true;
    r[key] = value;
  });
  Widget input(
    String key,
    String label, {
    int lines = 1,
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: TextFormField(
      key: ValueKey(key == 'text' ? revision : key),
      initialValue: r[key],
      minLines: lines,
      maxLines: lines == 1 ? 1 : null,
      keyboardType: number ? TextInputType.number : null,
      inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) {
        dirty = true;
        r[key] = v;
      },
    ),
  );
  Widget toggle(String key, String title) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    value: r[key],
    onChanged: (v) => set(key, v),
  );
  Widget options(String key, String title, List<String> items) =>
      DropdownButtonFormField<String>(
        value: r[key],
        decoration: InputDecoration(labelText: title),
        items: [
          for (final v in items) DropdownMenuItem(value: v, child: Text(v)),
        ],
        onChanged: (v) => set(key, v),
      );
  Future<void> run(Future<void> Function() action) async {
    if (working) return;
    setState(() => working = true);
    try {
      await action();
    } on PlatformException catch (e) {
      toast(e.message ?? '系统操作失败');
    } catch (_) {
      toast('操作失败，请检查照片或可用空间');
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> recognize(bool replace) => run(() async {
    if (replace) {
      final next = await ios.invokeMethod<String>('pick');
      if (next == null) return;
      try {
        await ios.invokeMethod<void>('check', next);
      } catch (_) {
        await discard(File(next));
        rethrow;
      }
      if (photo != null) await discard(File(photo!));
      photo = next;
      set('image', newId());
      revision++;
      set('text', '');
    }
    final code = await scan(path);
    if (code != '') {
      revision++;
      set('text', code);
    }
  });
  Future<void> save() => run(() async {
    r['name'] = r['name'].trim();
    final msg = invalid(r);
    if (msg != null) {
      toast(msg);
      return;
    }
    if (c.busy) {
      toast('请稍后再试');
      return;
    }
    await c.change(r, photo: photo);
    Get.back();
    if (k == 2 && r['birthday'] && r['notify']) await c.authorize();
  });
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) async {
      if (popped || working) return;
      if (!dirty || await ask('放弃修改？', '未保存的内容将丢失。', '放弃')) {
        if (context.mounted) Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text("${r['updated'] == 0 ? '新增' : '编辑'}${tabs[k]}"),
        actions: [
          TextButton(onPressed: working ? null : save, child: const Text('保存')),
        ],
      ),
      body: AbsorbPointer(
        absorbing: working,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            if (working) const LinearProgressIndicator(),
            input('name', ['标题', '照片名称', '姓名'][k]),
            if (k == 0) ...[
              input('text', '文案内容', lines: 6),
              toggle('once', '一次性使用'),
              options('target', '复制后打开', targets),
              if (r['target'] == '自定义') input('url', '可信 URL 或 Scheme'),
              if (schemes.containsKey(r['target']))
                const Text('仅尝试打开应用，需安装对应 App 并支持跳转。'),
            ],
            if (k == 1) ...[
              if (r['image'] != '')
                Image.file(
                  File(path),
                  height: 190,
                  cacheWidth: 640,
                  errorBuilder: (_, __, ___) => const Text('无法预览，请更换照片'),
                ),
              OutlinedButton(
                onPressed: () => recognize(true),
                child: Text(r['image'] == '' ? '从相册导入' : '替换照片'),
              ),
              if (r['image'] != '')
                TextButton(
                  onPressed: () => recognize(false),
                  child: const Text('重新识别'),
                ),
              input('text', '二维码内容（可手动填写）', lines: 3),
              options('method', '默认打开方式', methods),
            ],
            if (k == 2) ...[
              toggle('birthday', '设置生日'),
              if (r['birthday']) ...[
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('公历')),
                    ButtonSegment(value: true, label: Text('农历')),
                  ],
                  selected: {r['lunar']},
                  onSelectionChanged: (v) => set('lunar', v.first),
                ),
                if (r['lunar']) toggle('leap', '闰月'),
                input('year', '出生年份（选填）', number: true),
                Row(
                  children: [
                    Expanded(child: input('month', '月', number: true)),
                    const SizedBox(width: 12),
                    Expanded(child: input('day', '日', number: true)),
                  ],
                ),
                toggle('notify', '生日提醒'),
                if (r['notify']) ...[
                  for (final n in nodes) toggle(n, n),
                  ListTile(
                    title: const Text('提醒时间'),
                    trailing: Text(clockLabel(r)),
                    onTap: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(
                          hour: r['minute'] ~/ 60,
                          minute: r['minute'] % 60,
                        ),
                      );
                      if (t != null) set('minute', t.hour * 60 + t.minute);
                    },
                  ),
                ],
              ],
            ],
            if (k != 0) input('note', '备注', lines: 3),
            if (k != 2) toggle('pin', '置顶'),
          ],
        ),
      ),
    ),
  );
}
