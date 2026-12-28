part of 'home.dart';

class RecordsTab extends StatelessWidget {
  const RecordsTab({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: const [FeedingEntry()],
  );
}

class FeedingEntry extends StatelessWidget {
  const FeedingEntry({super.key});

  @override
  Widget build(BuildContext context) => Card.filled(
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      leading: const Icon(Icons.child_care_rounded),
      title: const Text('喂奶记录'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Get.to(() => const FeedingPage()),
    ),
  );
}

String feedingInterval(Duration gap) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(gap.inHours)}:${two(gap.inMinutes % 60)}:${two(gap.inSeconds % 60)}';
}

class FeedingPage extends StatefulWidget {
  const FeedingPage({super.key});

  @override
  State<FeedingPage> createState() => _FeedingPageState();
}

class _FeedingPageState extends State<FeedingPage> {
  final scroll = ScrollController();

  @override
  void dispose() {
    if (pending.isNotEmpty) unawaited(save(Get.find<ShelfController>()));
    scroll.dispose();
    super.dispose();
  }

  final pending = <String, int>{};
  Timer? saveTimer;

  void adjust(ShelfController c, String id, int ml) {
    pending[id] = ml;
    saveTimer?.cancel();
    saveTimer = Timer(const Duration(milliseconds: 200), () => save(c));
  }

  Future<void> save(
    ShelfController c, {
    ({String id, DateTime time})? edit,
  }) async {
    saveTimer?.cancel();
    if (pending.isEmpty && edit == null) return;
    final changes = Map.of(pending);
    pending.clear();
    await c.guard(() async {
      // Merge edits into the latest rows so a pending milk save cannot undo a time edit.
      final next = [
        for (final row in c.rows)
          if (changes.containsKey(row['id']) || row['id'] == edit?.id)
            {
              ...row,
              if (changes.containsKey(row['id'])) 'milkMl': changes[row['id']],
              if (edit != null && row['id'] == edit.id)
                'updated': edit.time.microsecondsSinceEpoch,
            }
          else
            row,
      ];
      await c.store.commit(next, c.rows);
      c.rows
        ..clear()
        ..addAll(next);
      c.update();
    }, wait: true);
  }

  Future<void> editTime(ShelfController c, String id, DateTime time) async {
    final adjusted = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TimeSheet(time: time),
    );
    if (adjusted == null) return;
    await save(c, edit: (id: id, time: adjusted));
  }

  Future<void> add(ShelfController c) async {
    await save(c);
    await c.guard(() async {
      final latest = c.list(feedingKind).firstOrNull;
      await c.change({
        ...fresh(feedingKind),
        'name': '喂奶',
        'milkMl': latest?['milkMl'] ?? defaultMilkMl,
      });
      if (mounted && scroll.hasClients) scroll.jumpTo(0);
    }, wait: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('喂奶记录')),
    body: SafeArea(
      child: GetBuilder<ShelfController>(
        builder: (c) {
          final records = c.list(feedingKind);
          // Align intervals with the whole seconds shown in the list.
          final times = [
            for (final r in records)
              DateTime.fromMicrosecondsSinceEpoch(
                (r['updated'] as int) ~/ 1000000 * 1000000,
              ),
          ];
          final theme = Theme.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: () => add(c),
                  icon: const Icon(Icons.add),
                  label: const Text('新增记录'),
                ),
              ),
              Expanded(
                child:
                    times.isEmpty
                        ? const Center(child: Text('暂无喂奶记录'))
                        : ListView.separated(
                          controller: scroll,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: times.length,
                          itemBuilder: (_, i) {
                            final time = times[i];
                            final record = records[i];
                            final clock = time.toIso8601String().substring(
                              11,
                              19,
                            );
                            return Slidable(
                              key: ValueKey(record['id']),
                              endActionPane: ActionPane(
                                extentRatio: 0.56,
                                motion: const DrawerMotion(),
                                children: [
                                  SlidableAction(
                                    padding: EdgeInsets.zero,
                                    label: '删除',
                                    backgroundColor: theme.colorScheme.error,
                                    onPressed:
                                        (_) => c.guard(() async {
                                          if (await ask(
                                            '删除这条喂奶记录？',
                                            '${ymd(time)} $clock',
                                            '删除',
                                          )) {
                                            await c.change(
                                              record,
                                              remove: true,
                                            );
                                          }
                                        }, wait: true),
                                  ),
                                  SlidableAction(
                                    flex: 2,
                                    padding: EdgeInsets.zero,
                                    label: '调整时间',
                                    backgroundColor: theme.colorScheme.primary,
                                    onPressed:
                                        (_) => editTime(c, record['id'], time),
                                  ),
                                ],
                              ),
                              child: Card.filled(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    4,
                                    8,
                                    4,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              clock,
                                              style: theme.textTheme.titleLarge,
                                            ),
                                            Text(
                                              ymd(time),
                                              style: theme.textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                      ),
                                      _MilkWheel(
                                        ml:
                                            pending[record['id']] ??
                                            record['milkMl'],
                                        onChanged:
                                            (ml) => adjust(c, record['id'], ml),
                                      ),
                                      Text(
                                        'ml',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color:
                                                  theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                          separatorBuilder: (_, i) {
                            final gap = times[i].difference(times[i + 1]);
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.swap_vert_rounded, size: 18),
                                  const SizedBox(width: 6),
                                  Text(
                                    '间隔 ${feedingInterval(gap)}',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _MilkWheel extends StatefulWidget {
  const _MilkWheel({required this.ml, required this.onChanged});

  final int ml;
  final ValueChanged<int> onChanged;

  @override
  State<_MilkWheel> createState() => _MilkWheelState();
}

class _MilkWheelState extends State<_MilkWheel> {
  late final controller = FixedExtentScrollController(
    initialItem: widget.ml ~/ milkStep - 1,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 56,
    height: 96,
    child: CupertinoPicker.builder(
      scrollController: controller,
      itemExtent: 32,
      squeeze: 1,
      onSelectedItemChanged: (index) {
        // CupertinoPicker already sends selection feedback on iOS.
        if (defaultTargetPlatform != TargetPlatform.iOS) {
          HapticFeedback.selectionClick();
        }
        widget.onChanged((index + 1) * milkStep);
      },
      itemBuilder:
          (_, index) =>
              index < 0
                  ? null
                  : Center(
                    child: Text(
                      '${(index + 1) * milkStep}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
    ),
  );
}

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({required this.time});
  final DateTime time;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  static const step = 10;
  late final initial = DateTime(
    widget.time.year,
    widget.time.month,
    widget.time.day,
    widget.time.hour,
    widget.time.minute ~/ step * step,
  );
  late DateTime selected = initial;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              Text('调整时间', style: Theme.of(context).textTheme.titleMedium),
              TextButton(
                onPressed: () => Navigator.pop(context, selected),
                child: const Text('完成'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        SizedBox(
          height: 216,
          child: CupertinoDatePicker(
            initialDateTime: initial,
            minimumDate: DateTime(1970, 1, 2),
            use24hFormat: true,
            minuteInterval: step,
            itemExtent: 36,
            onDateTimeChanged: (value) => selected = value,
          ),
        ),
      ],
    ),
  );
}
