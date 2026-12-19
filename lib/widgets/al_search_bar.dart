import 'package:flutter/material.dart';

class AlSearchBar extends StatefulWidget {
  const AlSearchBar({
    super.key,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.hintText = '搜索',
    this.leading,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hintText;
  final Widget? leading;

  @override
  State<AlSearchBar> createState() => _AlSearchBarState();
}

class _AlSearchBarState extends State<AlSearchBar> {
  final _local = TextEditingController();

  @override
  void dispose() {
    _local.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller ?? _local;
    return TextField(
      controller: controller,
      focusNode: widget.focusNode,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: widget.leading ?? const Icon(Icons.search),
        hintText: widget.hintText,
        suffixIcon: ValueListenableBuilder(
          valueListenable: controller,
          builder:
              (_, value, __) =>
                  value.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                        tooltip: '清空',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          controller.clear();
                          widget.onChanged?.call('');
                        },
                      ),
        ),
      ),
    );
  }
}
