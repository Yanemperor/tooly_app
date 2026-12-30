part of 'home.dart';

// Each option divides a day into whole recurring notification slots.
const _intervals = {
  60: '1 小时',
  90: '1 小时 30 分钟',
  120: '2 小时',
  180: '3 小时',
  240: '4 小时',
  360: '6 小时',
  480: '8 小时',
};

extension FeedingSettings on ShelfController {
  RowData get milkSettings => {
    'feedingSettings': {
      'since': feedingSince?.millisecondsSinceEpoch ?? 0,
      'minutes': feedingMinutes,
    },
    'pumpingSettings': {
      'since': pumpingSince?.millisecondsSinceEpoch ?? 0,
      'minutes': pumpingMinutes,
    },
  };

  Future<void> loadMilkSettings([RowData? settings]) async {
    for (final pumping in [false, true]) {
      final key = pumping ? 'pumpingSettings' : 'feedingSettings';
      final prefs =
          settings?[key] as RowData? ??
          (settings != null
              ? null
              : await ios.invokeMapMethod<String, dynamic>(key));
      final stamp = prefs?['since'] as int? ?? 0;
      final since =
          stamp > 0 ? DateTime.fromMillisecondsSinceEpoch(stamp) : null;
      final int minutes =
          _intervals.containsKey(prefs?['minutes']) ? prefs!['minutes'] : 180;
      if (pumping) {
        pumpingSince = since;
        pumpingMinutes = minutes;
      } else {
        feedingSince = since;
        feedingMinutes = minutes;
      }
    }
  }

  bool milkReminderEnabled(int kind) =>
      isPumpKind(kind)
          ? pumpingSince != null
          : kind == feedingKind && feedingSince != null;

  Future<void> setMilkReminder(
    bool enabled, {
    required bool pumping,
    int? minutes,
  }) => guard(() async {
    final previous = pumping ? pumpingSince : feedingSince;
    if (enabled &&
        previous == null &&
        await ios.invokeMethod<bool>('authorize') != true) {
      toast(pumping ? '请在系统设置中允许通知后再开启吸奶器提醒' : '请在系统设置中允许通知后再开启喂奶提醒');
      syncReminders();
      return;
    }
    final since = enabled ? previous ?? currentTime : null;
    final interval = minutes ?? (pumping ? pumpingMinutes : feedingMinutes);
    final key = pumping ? 'pumpingSettings' : 'feedingSettings';
    final prefs = {
      'since': since?.millisecondsSinceEpoch ?? 0,
      'minutes': interval,
    };
    if (store.upload != null || store.settings.containsKey(key)) {
      await store.save(rows, rows, {
        ...store.settings,
        ...milkSettings,
        key: prefs,
      });
    } else {
      await ios.invokeMethod(key, prefs);
    }
    if (pumping) {
      pumpingSince = since;
      pumpingMinutes = interval;
    } else {
      feedingSince = since;
      feedingMinutes = interval;
    }
    syncReminders();
  });

  List<RowData> feedingReminders(DateTime now) =>
      _milkReminders(now, feedingKind, 'feeding', '到提醒时间了，记得查看宝宝的喂奶情况。');

  List<RowData> pumpingReminders(DateTime now) => [
    ..._milkReminders(now, leftPumpKind, 'pumping.left', '到左侧吸奶时间了。'),
    ..._milkReminders(now, rightPumpKind, 'pumping.right', '到右侧吸奶时间了。'),
  ];

  List<RowData> _milkReminders(
    DateTime now,
    int kind,
    String prefix,
    String body,
  ) {
    final since = isPumpKind(kind) ? pumpingSince : feedingSince;
    final minutes = isPumpKind(kind) ? pumpingMinutes : feedingMinutes;
    if (since == null) return [];
    DateTime? latest;
    for (final row in rows) {
      if (row['kind'] != kind) continue;
      final time = _feedingTime(row);
      if (!time.isAfter(now) && (latest == null || time.isAfter(latest))) {
        latest = time;
      }
    }
    final anchor =
        latest ??
        DateTime.fromMillisecondsSinceEpoch(
          since.millisecondsSinceEpoch ~/ 1000 * 1000,
        );
    final step = Duration(minutes: minutes);
    final first = now.difference(anchor).inSeconds ~/ step.inSeconds + 1;
    // One hourly trigger saves 23 of the 64 available notification slots.
    final slots = minutes == 60 ? 1 : Duration.minutesPerDay ~/ minutes;
    return [
      for (var i = 0; i < slots; i++)
        {
          'id': '$prefix.$i',
          if (minutes == 60) 'hourly': true,
          'at': anchor.add(step * (first + i)).millisecondsSinceEpoch,
          'body': body,
        },
    ];
  }
}

class _FeedingSettingsPage extends StatelessWidget {
  const _FeedingSettingsPage({this.pumping = false});
  final bool pumping;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(pumping ? '吸奶设置' : '喂奶设置')),
    body: GetBuilder<ShelfController>(
      builder: (c) {
        final enabled = (pumping ? c.pumpingSince : c.feedingSince) != null;
        final interval = pumping ? c.pumpingMinutes : c.feedingMinutes;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Panel([
              SwitchListTile.adaptive(
                title: Text(pumping ? '吸奶器提醒' : '喂奶提醒'),
                value: enabled,
                onChanged:
                    (value) => c.setMilkReminder(value, pumping: pumping),
              ),
              if (enabled)
                ListTile(
                  title: const Text('提醒间隔'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('每 ${_intervals[interval]}'),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () async {
                    final label = await choose(
                      '提醒间隔',
                      _intervals.values.toList(),
                    );
                    if (label == null) return;
                    final minutes =
                        _intervals.entries
                            .firstWhere((e) => e.value == label)
                            .key;
                    await c.setMilkReminder(
                      true,
                      pumping: pumping,
                      minutes: minutes,
                    );
                  },
                ),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Text(
                pumping
                    ? '左右两侧分别从最近一次吸奶时间开始提醒。某侧没有记录时，从开启提醒时算起。'
                    : '从最近一次喂奶时间开始，每隔设定的时间提醒一次。没有喂奶记录时，从开启提醒时算起。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            if (enabled && c.status != '已授权')
              ListTile(
                title: Text('通知 · ${c.status}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => ios.invokeMethod('settings'),
              ),
          ],
        );
      },
    ),
  );
}
