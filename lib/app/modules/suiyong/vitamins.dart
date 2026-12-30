part of 'home.dart';

extension VitaminRecords on ShelfController {
  VitaminPlan? get vitaminPlan {
    final r = rows.firstWhereOrNull((r) => r['kind'] == vitaminKind);
    return r == null ? null : VitaminPlan(r);
  }

  Future<void> savePlan(VitaminPlan next) async {
    final old = vitaminPlan;
    await change(next.row);
    if (old == null) await authorize();
    if (!next.active(currentTime)) return;
    final low = Vitamin.values.where((v) => next.stock(v) < 5);
    if (low.any((v) => old == null || old.stock(v) != next.stock(v))) {
      final items = low.map((v) => '${v.label}剩 ${next.stock(v)} 颗').join('，');
      try {
        if (await ios.invokeMethod<bool>('vitaminStock', '$items，请及时购买。') !=
            true) {
          toast('$items，请及时购买');
        }
      } catch (_) {
        toast('$items，请及时购买');
      }
    }
  }
}

class VitaminEntry extends StatelessWidget {
  const VitaminEntry({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Get.find<ShelfController>();
    final p = c.vitaminPlan;
    final now = c.currentTime;
    return Card.filled(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const _Mark(Icons.medication_outlined),
        title: const Text('维生素AD记录'),
        subtitle:
            p == null
                ? null
                : Text(
                  !p.active(now)
                      ? '已满两岁 · 计划结束'
                      : p.history.containsKey(ymd(now))
                      ? '今日已确认'
                      : '今日 · ${p.scheduled(now).label}',
                ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Get.to(() => const VitaminPage()),
      ),
    );
  }
}

class VitaminPage extends StatefulWidget {
  const VitaminPage({super.key});
  @override
  State<VitaminPage> createState() => _VitaminPageState();
}

class _VitaminPageState extends State<VitaminPage> {
  final c = Get.find<ShelfController>();
  bool editing = false;
  DateTime? birth;
  Vitamin first = Vitamin.ad;
  final counts = {for (final v in Vitamin.values) v: v.capacity};

  void edit(VitaminPlan plan) => setState(() {
    birth = plan.birth;
    for (final v in Vitamin.values) {
      counts[v] = plan.stock(v);
    }
    editing = true;
  });

  Future<void> refill(Vitamin v) async {
    if (!mounted ||
        !await ask(
          '${v.label}已用完',
          '已经买了新的一盒吗？确认后库存将恢复为 ${v.capacity} 颗。',
          '已买新药',
        )) {
      return;
    }
    final p = c.vitaminPlan!;
    if (p.stock(v) == 0) await c.change({...p.row, v.name: v.capacity});
  }

  Future<void> save(VitaminPlan? plan, DateTime day) => c.guard(() async {
    if (ymd(day) != ymd(c.currentTime)) {
      c.syncReminders();
      toast('日期已变化，请重新确认');
      return;
    }
    final base = plan ?? VitaminPlan.create(birth!, day, first);
    final next = VitaminPlan({
      ...base.row,
      'birth': ymd(birth!),
      for (final v in Vitamin.values) v.name: counts[v],
    });
    await c.savePlan(next);
    if (mounted) setState(() => editing = false);
    if (next.active(day)) {
      for (final v in Vitamin.values) {
        if (next.stock(v) == 0) await refill(v);
      }
    }
  });

  Future<void> confirm(DateTime day) => c.guard(() async {
    final now = c.currentTime;
    if (ymd(day) != ymd(now)) {
      c.syncReminders();
      toast('日期已变化，请核对今日计划');
      return;
    }
    final p = c.vitaminPlan!;
    final v = p.scheduled(now);
    if (p.stock(v) == 0) return refill(v);
    final next = p.confirm(now);
    if (next == null) return;
    await c.savePlan(next);
    if (next.stock(v) == 0) await refill(v);
  });

  Widget product(Vitamin v, VitaminPlan? p, bool selected) {
    final colors = Theme.of(context).colorScheme;
    final count = p?.stock(v) ?? v.capacity;
    return Expanded(
      child: Card(
        color: selected ? colors.primaryContainer : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? colors.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 1.25,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/images/vitamin_${v.name}.jpg',
                    cacheWidth: 640,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                v.label,
                style: Theme.of(context).textTheme.titleSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              if (p == null || editing)
                DropdownButton<int>(
                  value: counts[v],
                  isExpanded: true,
                  menuMaxHeight: 280,
                  items: [
                    for (int i = v.capacity; i >= 0; i--)
                      DropdownMenuItem(value: i, child: Text('剩 $i 颗')),
                  ],
                  onChanged: (n) => setState(() => counts[v] = n!),
                )
              else ...[
                Text(
                  '剩 $count / ${v.capacity} 颗',
                  style: TextStyle(color: count < 5 ? colors.error : null),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: count / v.capacity,
                  color: count < 5 ? colors.error : null,
                  borderRadius: BorderRadius.circular(5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> setup(VitaminPlan? p, DateTime now) => [
    _Panel([
      ListTile(
        leading: const Icon(Icons.cake_outlined),
        title: const Text('宝宝出生日期'),
        subtitle: Text(birth == null ? '请选择出生年月日' : ymd(birth!)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: birth ?? now,
            firstDate: DateTime(1900),
            lastDate: now,
          );
          if (d != null && mounted) setState(() => birth = d);
        },
      ),
      if (p == null)
        ListTile(
          title: const Text('今天从哪种开始？'),
          trailing: SegmentedButton<Vitamin>(
            showSelectedIcon: false,
            segments: [
              for (final v in Vitamin.values)
                ButtonSegment(value: v, label: Text(v.name.toUpperCase())),
            ],
            selected: {first},
            onSelectionChanged: (s) => setState(() => first = s.single),
          ),
        ),
    ]),
    const SizedBox(height: 12),
    FilledButton(
      onPressed: birth == null ? null : () => save(p, now),
      child: Text(p == null ? '保存并开始记录' : '保存修改'),
    ),
    if (editing)
      TextButton(
        onPressed: () => setState(() => editing = false),
        child: const Text('取消'),
      ),
    const Text('可在药盒下方调整剩余颗数。每天按日期交替，手动确认后扣除 1 颗。任一种少于 5 颗时提醒补货。'),
  ];

  List<Widget> daily(VitaminPlan p, DateTime now) {
    final colors = Theme.of(context).colorScheme;
    final v = p.scheduled(now);
    final done = p.history.containsKey(ymd(now));
    final dates = p.history.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      if (!p.active(now))
        const ListTile(
          leading: Icon(Icons.cake_outlined),
          title: Text('宝宝已满两岁，记录计划已结束'),
        )
      else ...[
        Text(
          '今日 · ${v.label}',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        if (v == Vitamin.ad &&
            !done &&
            !dateOnly(
              now,
            ).isBefore(clamped(p.birth.year + 1, p.birth.month, p.birth.day)))
          const Text('宝宝已满一岁，照片中的 AD 包装标注为 0–1 岁。请先与医生确认适用规格。'),
        if (done)
          Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: colors.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Icon(Icons.check_circle, color: colors.onSecondaryContainer),
                Text(
                  '今日已服用',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.onSecondaryContainer,
                  ),
                ),
              ],
            ),
          )
        else
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.onSurface,
              side: BorderSide(color: colors.onSurfaceVariant),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => confirm(now),
            child: Text(p.stock(v) == 0 ? '补充新药' : '点击确认已服用'),
          ),
        for (final drug in Vitamin.values)
          if (p.stock(drug) < 5)
            ListTile(
              leading: Icon(
                Icons.shopping_bag_outlined,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text('${drug.label}剩 ${p.stock(drug)} 颗，请及时购买'),
              trailing: drugStockAction(p, drug),
            ),
        const SizedBox(height: 10),
        _Panel([
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('未确认时提醒 · 20:00、22:00'),
            subtitle: Text('通知${c.status} · ${ymd(p.end)} 满两岁结束'),
            onTap:
                () =>
                    c.status == '未授权'
                        ? ios.invokeMethod('settings')
                        : c.authorize(),
          ),
        ]),
        Text(
          c.limited ? '通知名额已满，请每天打开应用刷新提醒。' : '每次打开应用会更新未来 28 天的晚间提醒。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
      const SizedBox(height: 12),
      Text('宝宝出生日期 · ${ymd(p.birth)}'),
      if (dates.isNotEmpty) ...[
        const _Heading('服用记录'),
        _Panel([
          for (final d in dates.take(7))
            ListTile(
              title: Text(Vitamin.values.byName(p.history[d]).label),
              trailing: Text(d),
            ),
        ]),
        if (dates.length > 7)
          TextButton(
            onPressed:
                () => Get.to(
                  () => Scaffold(
                    appBar: AppBar(title: const Text('全部服用记录')),
                    body: ListView.builder(
                      itemCount: dates.length,
                      itemBuilder:
                          (_, i) => ListTile(
                            title: Text(
                              Vitamin.values.byName(p.history[dates[i]]).label,
                            ),
                            trailing: Text(dates[i]),
                          ),
                    ),
                  ),
                ),
            child: Text('查看全部 ${dates.length} 条记录'),
          ),
      ],
    ];
  }

  Widget? drugStockAction(VitaminPlan p, Vitamin v) =>
      p.stock(v) == 0
          ? TextButton(
            onPressed: () => c.guard(() => refill(v)),
            child: const Text('已购买'),
          )
          : null;

  @override
  Widget build(BuildContext context) => GetBuilder<ShelfController>(
    builder: (_) {
      final p = c.vitaminPlan;
      final now = c.currentTime;
      final setting = p == null || editing;
      return Scaffold(
        appBar: AppBar(
          title: const Text('维生素AD记录'),
          actions: [
            if (p != null && !editing)
              TextButton(onPressed: () => edit(p), child: const Text('设置')),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final v in Vitamin.values)
                    product(
                      v,
                      p,
                      !setting && p.active(now) && p.scheduled(now) == v,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (setting) ...setup(p, now) else ...daily(p, now),
              const SizedBox(height: 16),
              Text(
                '照片中的 AD 滴剂标注为 0–1 岁。请按医嘱核对适用年龄、品种和剂量。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    },
  );
}
