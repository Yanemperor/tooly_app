part of 'home.dart';

class _Dashboard extends StatelessWidget {
  const _Dashboard(this.c);
  final ShelfController c;

  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('home'),
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    children: [
      for (final kind in [0, 1, feedingKind]) ...[
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => c._open(kind),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Row(
              children: [
                Text(tabs[kind], style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
        if (kind == feedingKind) const FeedingEntry() else preview(kind),
        const SizedBox(height: 12),
      ],
    ],
  );

  Widget preview(int kind) {
    final items = c.list(kind).take(4).toList();
    if (items.isEmpty) {
      return OutlinedButton.icon(
        onPressed: () => c.edit(fresh(kind)),
        icon: const Icon(Icons.add),
        label: Text('新增${tabs[kind]}'),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < 4; i++)
          Expanded(child: i < items.length ? tile(items[i]) : const SizedBox()),
      ],
    );
  }

  Widget tile(RowData row) {
    final int kind = row['kind'];
    return Card.filled(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => c._open(kind),
        child: Padding(
          padding:
              kind == 0
                  ? const EdgeInsets.fromLTRB(4, 12, 4, 4)
                  : const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                row['name'],
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (kind == 0)
                FilledButton.tonal(
                  style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: row['text'] == '' ? null : () => c.copy(row),
                  child: const Text('复制'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Features extends StatelessWidget {
  const _Features(this.c);
  final ShelfController c;

  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('features'),
    padding: const EdgeInsets.all(16),
    children: [
      for (int kind = 0; kind < tabs.length; kind++)
        Card.filled(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: Icon(
              icons[kind],
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(tabs[kind]),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => c._open(kind),
          ),
        ),
    ],
  );
}
