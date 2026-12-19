import 'package:flutter/material.dart';

class AlTabSwitch extends StatefulWidget {
  const AlTabSwitch({
    super.key,
    required this.tabs,
    this.initialIndex = 0,
    required this.onTabSelected,
  });

  final List<String> tabs;
  final int initialIndex;
  final ValueChanged<int> onTabSelected;

  @override
  State<AlTabSwitch> createState() => _AlTabSwitchState();
}

class _AlTabSwitchState extends State<AlTabSwitch> {
  late int _index = widget.initialIndex;

  @override
  void didUpdateWidget(AlTabSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.tabs.length) _index = 0;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tabs.isEmpty) return const SizedBox.shrink();
    return SegmentedButton<int>(
      showSelectedIcon: false,
      segments: [
        for (final entry in widget.tabs.asMap().entries)
          ButtonSegment(value: entry.key, label: Text(entry.value)),
      ],
      selected: {_index.clamp(0, widget.tabs.length - 1)},
      onSelectionChanged: (values) {
        setState(() => _index = values.single);
        widget.onTabSelected(_index);
      },
    );
  }
}
