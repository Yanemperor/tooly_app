part of 'home.dart';

const _groupKeys = ['text', 'photo', 'friend', 'records'];
const _recordItems = {
  'feeding': '喂奶记录',
  'pumping': '吸奶记录',
  'vitamin': '维生素 AD',
};
const _defaults = <String, dynamic>{
  'text': false,
  'photo': false,
  'friend': false,
  'records': true,
  'feeding': true,
  'pumping': true,
  'vitamin': true,
  'excluded': <String>[],
};

extension ShareAccess on ShelfController {
  RowData get permissions =>
      store.settings['permissions'] as RowData? ?? _defaults;
  bool allows(int kind) {
    if (!guest) return true;
    final p = permissions;
    if (kind < 3) return p[_groupKeys[kind]] == true;
    return p['records'] == true &&
        p[kind == feedingKind
                ? 'feeding'
                : isPumpKind(kind)
                ? 'pumping'
                : 'vitamin'] ==
            true;
  }

  bool showsGroup(int kind) =>
      kind == feedingKind
          ? allows(feedingKind) || allows(leftPumpKind) || allows(vitaminKind)
          : allows(kind);

  Future<void> setPermissions(RowData next) => shareTask(() async {
    if (guest || shares.mine == null || store.upload == null) return;
    await store.save(rows, rows, {...store.settings, 'permissions': next});
  });
}

class _PermissionsPage extends StatelessWidget {
  const _PermissionsPage();

  @override
  Widget build(BuildContext context) => GetBuilder<ShelfController>(
    builder: (c) {
      final enabled = c.shares.mine != null && !c.guest;
      final p = enabled ? c.permissions : _defaults;
      final excluded = Set<String>.from(p['excluded'] ?? []);
      final groups = c.guest ? <RowData>[] : c.rows;
      Widget group(int kind) {
        final key = _groupKeys[kind];
        final on = p[key] == true;
        final childrenEnabled = enabled && on && !c.switching;
        final entries =
            groups.where((r) => r['kind'] == kind).toList()..sort(
              (a, b) => (b['updated'] as int).compareTo(a['updated'] as int),
            );
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _Panel([
            SwitchListTile.adaptive(
              secondary: Icon(icons[kind]),
              title: Text(tabs[kind]),
              value: on,
              onChanged:
                  enabled && !c.switching
                      ? (v) => c.setPermissions({...p, key: v})
                      : null,
            ),
            if (kind == feedingKind)
              for (final item in _recordItems.entries)
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 56,
                    end: 16,
                  ),
                  title: Text(item.value),
                  value: on && p[item.key] == true,
                  onChanged:
                      childrenEnabled
                          ? (v) => c.setPermissions({...p, item.key: v})
                          : null,
                )
            else ...[
              if (entries.isEmpty)
                ListTile(
                  enabled: false,
                  contentPadding: const EdgeInsets.only(left: 56),
                  title: Text('暂无${tabs[kind]}'),
                ),
              for (final row in entries)
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 56,
                    end: 16,
                  ),
                  title: Text(
                    row['name'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle:
                      kind == 1 && !photoUrl(row['text'])
                          ? const Text('没有可共享的链接')
                          : null,
                  value:
                      on &&
                      !excluded.contains(row['id']) &&
                      (kind != 1 || photoUrl(row['text'])),
                  onChanged:
                      childrenEnabled && (kind != 1 || photoUrl(row['text']))
                          ? (v) {
                            final updated = {...excluded};
                            if (v) {
                              updated.remove(row['id']);
                            } else {
                              updated.add(row['id']);
                            }
                            c.setPermissions({
                              ...p,
                              'excluded': updated.toList(),
                            });
                          }
                          : null,
                ),
            ],
          ], indent: 56),
        );
      }

      return PopScope(
        canPop: !c.switching,
        child: Scaffold(
          appBar: AppBar(title: const Text('权限设置')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (c.switching) const LinearProgressIndicator(),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  c.guest
                      ? '请切换到自己后设置共享权限。'
                      : !enabled
                      ? '开启共享后可设置权限，默认仅共享记录。'
                      : '设置对所有接收者生效。开启分类后，已有和新增内容默认共享，可逐条关闭。关闭分类会保留子项选择。',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              for (int i = 0; i < tabs.length; i++) group(i),
            ],
          ),
        ),
      );
    },
  );
}
