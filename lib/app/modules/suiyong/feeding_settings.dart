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
  Future<void> setFeedingReminder(bool enabled, {int? minutes}) =>
      guard(() async {
        if (enabled &&
            feedingSince == null &&
            await ios.invokeMethod<bool>('authorize') != true) {
          toast('请在系统设置中允许通知后再开启喂奶提醒');
          syncReminders();
          return;
        }
        final since = enabled ? feedingSince ?? currentTime : null;
        final interval = minutes ?? feedingMinutes;
        await ios.invokeMethod('feedingSettings', {
          'since': since?.millisecondsSinceEpoch ?? 0,
          'minutes': interval,
        });
        feedingSince = since;
        feedingMinutes = interval;
        syncReminders();
      });

  List<RowData> feedingReminders(DateTime now) {
    final since = feedingSince;
    if (since == null) return [];
    DateTime? latest;
    for (final row in rows) {
      if (row['kind'] != feedingKind) continue;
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
    final step = Duration(minutes: feedingMinutes);
    final first = now.difference(anchor).inSeconds ~/ step.inSeconds + 1;
    return [
      for (var i = 0; i < Duration.minutesPerDay ~/ feedingMinutes; i++)
        {
          'id': 'feeding.$i',
          'at': anchor.add(step * (first + i)).millisecondsSinceEpoch,
          'body': '到提醒时间了，记得查看宝宝的喂奶情况。',
        },
    ];
  }
}

class _FeedingSettingsPage extends StatelessWidget {
  const _FeedingSettingsPage();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('喂奶设置')),
    body: GetBuilder<ShelfController>(
      builder: (c) {
        final enabled = c.feedingSince != null;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Panel([
              SwitchListTile.adaptive(
                title: const Text('喂奶提醒'),
                value: enabled,
                onChanged: c.setFeedingReminder,
              ),
              if (enabled)
                ListTile(
                  title: const Text('提醒间隔'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('每 ${_intervals[c.feedingMinutes]}'),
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
                    await c.setFeedingReminder(true, minutes: minutes);
                  },
                ),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Text(
                '从最近一次喂奶时间开始，每隔设定的时间提醒一次。没有喂奶记录时，从开启提醒时算起。',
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
