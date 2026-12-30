part of 'home.dart';

class _Panel extends StatelessWidget {
  const _Panel(this.children, {this.indent = 16});
  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(indent: indent, endIndent: 16),
          children[i],
        ],
      ],
    ),
  );
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 22, color: colors.onSecondaryContainer),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.onTap});
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    ),
  );
}

class _Dashboard extends StatelessWidget {
  const _Dashboard(this.c);
  final ShelfController c;

  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('home'),
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
    children: [
      if (c.guest && ![0, 1, feedingKind].any(c.showsGroup))
        const Center(child: Text('暂无共享的首页内容')),
      for (final kind in [0, 1, feedingKind])
        if (c.showsGroup(kind)) ...[
          _Heading(tabs[kind], onTap: () => c._open(kind)),
          if (kind == feedingKind) ...[
            if (c.allows(feedingKind)) const FeedingEntry(),
            if (c.allows(leftPumpKind)) const PumpingEntry(),
            if (c.allows(vitaminKind)) const VitaminEntry(),
          ] else
            preview(kind),
          const SizedBox(height: 16),
        ],
    ],
  );

  Widget preview(int kind) {
    final items = c.list(kind).take(4).toList();
    if (items.isEmpty) {
      return Card(
        child: ListTile(
          leading: _Mark(icons[kind]),
          title: Text('新增${tabs[kind]}'),
          trailing: const Icon(Icons.add_rounded),
          onTap: () => c.edit(fresh(kind)),
        ),
      );
    }
    final columns = kind == 1 ? 2 : 4;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Column(
          children: [
            for (int start = 0; start < items.length; start += columns) ...[
              if (start > 0) const Divider(indent: 12, endIndent: 12),
              Row(
                children: [
                  for (int i = start; i < start + columns; i++)
                    Expanded(
                      child:
                          i < items.length ? tile(items[i]) : const SizedBox(),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget tile(RowData row) {
    final int kind = row['kind'];
    final String name = row['name'];
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: kind == 1 ? () => c.openPhoto(row) : () => c._open(kind),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minHeight: 48),
              child: Text(
                kind == 1 ? name.characters.take(6).toString() : name,
                semanticsLabel: name,
                textAlign: TextAlign.center,
                maxLines: kind == 1 ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (kind == 0)
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                ),
                onPressed: row['text'] == '' ? null : () => c.copy(row),
                child: const Text('复制'),
              ),
          ],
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
      _Panel([
        if (c.guest && ![0, 1, 2, feedingKind].any(c.showsGroup))
          const ListTile(title: Text('对方暂未开放任何功能')),
        for (int kind = 0; kind < tabs.length; kind++)
          if (c.showsGroup(kind))
            ListTile(
              leading: _Mark(icons[kind]),
              title: Text(tabs[kind]),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => c._open(kind),
            ),
      ], indent: 68),
    ],
  );
}
