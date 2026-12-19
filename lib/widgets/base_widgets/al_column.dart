import 'package:flutter/material.dart';

class AlColumn extends StatelessWidget {
  final List<Widget> children;
  final Color backgroundColor;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final bool scrollable;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisSize mainAxisSize;
  final VoidCallback? onTap;

  const AlColumn({
    super.key,
    required this.children,
    this.backgroundColor = Colors.transparent,
    this.width,
    this.height,
    this.padding,
    this.scrollable = true,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.mainAxisSize = MainAxisSize.min,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Widget columnContent = Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: mainAxisSize,
      children: children,
    );

    // 如果允许滚动，用 Flexible + SingleChildScrollView 包裹
    if (scrollable) {
      columnContent = SingleChildScrollView(child: columnContent);
    }

    Widget container = Container(
      width: width ?? double.infinity,
      height: height,
      color: backgroundColor,
      padding: padding,
      child: columnContent,
    );

    // 包裹 GestureDetector
    if (onTap != null) {
      container = GestureDetector(onTap: onTap, child: container);
    }

    // 如果没有固定高度，让 Column 自动撑满剩余空间，避免 overflow
    if (height == null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight),
            child: container,
          );
        },
      );
    } else {
      return container;
    }
  }
}
