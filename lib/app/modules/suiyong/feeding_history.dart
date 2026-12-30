part of 'home.dart';

typedef _Feed = ({DateTime time, int ml});

class FeedingHistoryPage extends StatefulWidget {
  const FeedingHistoryPage({super.key});

  @override
  State<FeedingHistoryPage> createState() => _FeedingHistoryPageState();
}

class _FeedingHistoryPageState extends State<FeedingHistoryPage> {
  // Index calendar dates in UTC so daylight saving never skips a page.
  static final first = DateTime.utc(1970);
  static final last = DateTime.utc(9999, 12, 31);
  late int index =
      dateOnly(
        Get.find<ShelfController>().currentTime,
      ).difference(first).inDays;
  late final pages = PageController(initialPage: index);

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final day = first.add(Duration(days: index));
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(day.year, day.month, day.day),
      firstDate: first,
      lastDate: last,
    );
    if (picked != null && mounted) {
      pages.jumpToPage(dateOnly(picked).difference(first).inDays);
    }
  }

  void step(int delta) => pages.animateToPage(
    index + delta,
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOutCubic,
  );

  // Keep the grouped records when only the date header changes.
  late final Widget dailyPages = GetBuilder<ShelfController>(
    builder: (c) {
      final byDay = <DateTime, List<_Feed>>{};
      for (final row in c.rows) {
        if (row['kind'] != feedingKind) continue;
        final time = _feedingTime(row);
        (byDay[dateOnly(time)] ??= []).add((
          time: time,
          ml: row['milkMl'] as int,
        ));
      }
      return PageView.builder(
        controller: pages,
        reverse: true,
        itemCount: last.difference(first).inDays + 1,
        onPageChanged: (value) => setState(() => index = value),
        itemBuilder: (_, i) {
          final day = first.add(Duration(days: i));
          final feeds = byDay[day] ?? <_Feed>[];
          feeds.sort((a, b) => a.time.compareTo(b.time));
          return _DailyFeeds(feeds, key: ValueKey(day));
        },
      );
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('喂奶历史')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: '前一天',
                  onPressed: index > 0 ? () => step(-1) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Flexible(
                  child: TextButton.icon(
                    onPressed: pickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      ymd(first.add(Duration(days: index))),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '后一天',
                  onPressed:
                      index < last.difference(first).inDays
                          ? () => step(1)
                          : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          Expanded(child: dailyPages),
        ],
      ),
    ),
  );
}

class _DailyFeeds extends StatelessWidget {
  const _DailyFeeds(this.feeds, {super.key});
  final List<_Feed> feeds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = feeds.fold<int>(0, (sum, f) => sum + f.ml);
    Widget metric(String label, String value) => Expanded(
      child: Column(
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
    Widget row(String time, String amount, String gap, {bool header = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: DefaultTextStyle(
            style: (header
                    ? theme.textTheme.bodySmall!
                    : theme.textTheme.bodyMedium!)
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            child: Row(
              children: [
                Expanded(child: Text(time)),
                Expanded(child: Text(amount, textAlign: TextAlign.center)),
                Expanded(child: Text(gap, textAlign: TextAlign.end)),
              ],
            ),
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(
              children: [
                metric('喂奶次数', '${feeds.length} 次'),
                const SizedBox(height: 40, child: VerticalDivider(width: 1)),
                metric('总奶量', '$total ml'),
              ],
            ),
          ),
        ),
        if (feeds.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 72),
            child: Center(child: Text('当天暂无喂奶记录')),
          )
        else ...[
          const _Heading('奶量变化 (ml)'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Semantics(
                label: '横轴为当天时间，纵轴为每次奶量，单位毫升。详细数据见下方表格。',
                child: CustomPaint(
                  size: const Size(double.infinity, 180),
                  painter: _MilkChart(
                    feeds,
                    theme.colorScheme,
                    theme.textTheme.bodySmall!,
                  ),
                ),
              ),
            ),
          ),
          const _Heading('喂奶明细'),
          _Panel([
            row('时间', '奶量 (ml)', '间隔', header: true),
            for (int i = feeds.length - 1; i >= 0; i--)
              row(
                feeds[i].time.toIso8601String().substring(11, 19),
                feeds[i].ml.toString(),
                i == 0
                    ? '—'
                    : feedingInterval(
                      feeds[i].time.difference(feeds[i - 1].time),
                    ),
              ),
          ]),
        ],
      ],
    );
  }
}

class _MilkChart extends CustomPainter {
  const _MilkChart(this.feeds, this.colors, this.axisStyle);
  final TextStyle axisStyle;
  final List<_Feed> feeds;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final peak = feeds.map((f) => f.ml).reduce((a, b) => a > b ? a : b);
    final step = (peak / 40).ceil() * 10;
    final plot = Rect.fromLTRB(38, 12, size.width - 18, size.height - 28);
    final grid = Paint()..color = colors.outlineVariant;
    void label(String text, Offset at, {bool center = false}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: axisStyle.copyWith(fontSize: 11)),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        at -
            Offset(
              center ? painter.width / 2 : painter.width,
              painter.height / 2,
            ),
      );
      painter.dispose();
    }

    for (int i = 0; i <= 4; i++) {
      final y = plot.bottom - i * plot.height / 4;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      label('${i * step}', Offset(plot.left - 8, y));
      label(
        '${(i * 6).toString().padLeft(2, '0')}:00',
        Offset(plot.left + i * plot.width / 4, plot.bottom + 18),
        center: true,
      );
    }
    final points = [
      for (final f in feeds)
        Offset(
          plot.left +
              plot.width *
                  (f.time.hour * 3600 + f.time.minute * 60 + f.time.second) /
                  Duration.secondsPerDay,
          plot.bottom - plot.height * f.ml / (4 * step),
        ),
    ];
    final line =
        Paint()
          ..color = colors.primary
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(Path()..addPolygon(points, false), line);
    final fill = Paint()..color = colors.surface;
    for (final point in points) {
      canvas.drawCircle(point, 4, fill);
      canvas.drawCircle(point, 4, line);
    }
  }

  @override
  bool shouldRepaint(_MilkChart old) =>
      old.axisStyle != axisStyle || old.feeds != feeds || old.colors != colors;
}
