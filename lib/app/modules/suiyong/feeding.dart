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
      leading: const _Mark(Icons.child_care_rounded),
      title: const Text('喂奶记录'),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Get.to(() => const FeedingPage()),
    ),
  );
}

// Keep intervals consistent with the seconds displayed on both pages.
DateTime _feedingTime(RowData row) => DateTime.fromMicrosecondsSinceEpoch(
  (row['updated'] as int) ~/ 1000000 * 1000000,
);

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
    scroll.dispose();
    super.dispose();
  }

  Future<void> save(ShelfController c, String id, {int? ml, DateTime? time}) =>
      c.guard(() async {
        final next = [
          for (final row in c.rows)
            if (row['id'] == id)
              {
                ...row,
                if (ml != null) 'milkMl': ml,
                if (time != null) 'updated': time.microsecondsSinceEpoch,
              }
            else
              row,
        ];
        await c.store.commit(next, c.rows);
        c.rows
          ..clear()
          ..addAll(next);
        if (time != null && c.feedingSince != null) {
          c.syncReminders();
        } else {
          c.update();
        }
      }, wait: true);

  Future<void> editMilk(ShelfController c, RowData record) async {
    final ml = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MilkSheet(ml: record['milkMl']),
    );
    if (ml == null || ml == record['milkMl']) return;
    await save(c, record['id'], ml: ml);
  }

  Future<void> editTime(ShelfController c, String id, DateTime time) async {
    final adjusted = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TimeSheet(time: time),
    );
    if (adjusted == null) return;
    await save(c, id, time: adjusted);
  }

  Future<void> add(ShelfController c) async {
    await c.guard(() async {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final records = c.list(feedingKind);
      final now = c.currentTime.microsecondsSinceEpoch;
      // Feeding edits change updated, while order retains the creation time.
      final recent = records.any((row) {
        final int created = row['order'] == 0 ? row['updated'] : row['order'];
        return created <= now && created > now - Duration.microsecondsPerMinute;
      });
      if (recent) {
        final confirmed = await ask('一分钟内已创建过记录', '是否继续创建新的喂奶记录？', '继续');
        if (!confirmed || !mounted) return;
      }
      final latest = records.firstOrNull;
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
    appBar: AppBar(
      title: const Text('喂奶记录'),
      actions: [
        TextButton(
          onPressed: () => Get.to(() => const FeedingHistoryPage()),
          child: const Text('喂奶历史'),
        ),
      ],
    ),
    body: SafeArea(
      child: GetBuilder<ShelfController>(
        builder: (c) {
          final records = c.list(feedingKind);
          final times = records.map(_feedingTime).toList();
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
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _FeedingElapsed(c, times.firstOrNull),
              ),
              Expanded(
                child:
                    times.isEmpty
                        ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const _Mark(Icons.child_care_rounded),
                              const SizedBox(height: 16),
                              Text('暂无喂奶记录', style: theme.textTheme.bodyMedium),
                            ],
                          ),
                        )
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
                                    12,
                                    16,
                                    12,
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
                                              style: theme.textTheme.titleLarge
                                                  ?.copyWith(
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                    color:
                                                        i == 0
                                                            ? theme
                                                                .colorScheme
                                                                .primary
                                                            : null,
                                                  ),
                                            ),
                                            Text(
                                              ymd(time),
                                              style: theme.textTheme.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      FilledButton.tonal(
                                        onPressed: () => editMilk(c, record),
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size(88, 44),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                          ),
                                          textStyle:
                                              theme.textTheme.titleMedium,
                                        ),
                                        child: Text("${record['milkMl']} ml"),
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
                                  Icon(
                                    Icons.more_vert_rounded,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '间隔 ${feedingInterval(gap)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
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

class _FeedingElapsed extends StatefulWidget {
  const _FeedingElapsed(this.controller, this.last);

  final ShelfController controller;
  final DateTime? last;

  @override
  State<_FeedingElapsed> createState() => _FeedingElapsedState();
}

class _FeedingElapsedState extends State<_FeedingElapsed>
    with WidgetsBindingObserver {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    restart();
  }

  @override
  void didUpdateWidget(_FeedingElapsed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.last != widget.last) restart();
  }

  void restart() {
    timer?.cancel();
    if (widget.last != null) {
      timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      restart();
      setState(() {});
    } else {
      timer?.cancel();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = widget.last;
    final gap =
        last == null ? null : widget.controller.currentTime.difference(last);
    final value =
        gap == null
            ? '--:--:--'
            : feedingInterval(gap.isNegative ? Duration.zero : gap);
    final theme = Theme.of(context);
    return Text(
      '距上次喂奶  $value',
      textAlign: TextAlign.center,
      style: theme.textTheme.titleMedium?.copyWith(
        color: theme.colorScheme.primary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _MilkSheet extends StatefulWidget {
  const _MilkSheet({required this.ml});
  final int ml;

  @override
  State<_MilkSheet> createState() => _MilkSheetState();
}

class _MilkSheetState extends State<_MilkSheet> {
  late final controller = FixedExtentScrollController(
    initialItem: widget.ml ~/ milkStep - 1,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PickerSheet(
    title: '调整奶量',
    onDone:
        () => Navigator.pop(context, (controller.selectedItem + 1) * milkStep),
    child: CupertinoPicker.builder(
      scrollController: controller,
      itemExtent: 40,
      onSelectedItemChanged: (_) {
        if (defaultTargetPlatform != TargetPlatform.iOS) {
          HapticFeedback.selectionClick();
        }
      },
      itemBuilder:
          (_, index) =>
              index < 0
                  ? null
                  : Center(
                    child: Text(
                      '${(index + 1) * milkStep} ml',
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
  Widget build(BuildContext context) => _PickerSheet(
    title: '调整时间',
    onDone: () => Navigator.pop(context, selected),
    child: CupertinoDatePicker(
      initialDateTime: initial,
      minimumDate: DateTime(1970, 1, 2),
      use24hFormat: true,
      minuteInterval: step,
      itemExtent: 36,
      onDateTimeChanged: (value) => selected = value,
    ),
  );
}

class _PickerSheet extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    required this.onDone,
    required this.child,
  });
  final String title;
  final VoidCallback onDone;
  final Widget child;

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
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              TextButton(onPressed: onDone, child: const Text('完成')),
            ],
          ),
        ),
        const Divider(height: 1),
        SizedBox(height: 216, child: child),
      ],
    ),
  );
}
