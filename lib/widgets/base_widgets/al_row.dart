import 'package:flutter/material.dart';

class AlRow extends StatelessWidget {
  /// Row 子组件
  final List<Widget> children;

  /// 主轴对齐方式
  final MainAxisAlignment mainAxisAlignment;

  /// 交叉轴对齐方式
  final CrossAxisAlignment crossAxisAlignment;

  /// 文字方向
  final TextDirection? textDirection;

  /// 垂直方向
  final VerticalDirection verticalDirection;

  /// 主轴尺寸
  final MainAxisSize mainAxisSize;

  /// 背景色
  final Color? backgroundColor;

  /// 内边距
  final EdgeInsetsGeometry? padding;

  /// 点击事件
  final VoidCallback? onTap;

  /// 宽度
  final double? width;

  /// 高度
  final double? height;

  const AlRow({
    super.key,
    required this.children,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.textDirection,
    this.verticalDirection = VerticalDirection.down,
    this.mainAxisSize = MainAxisSize.max,
    this.backgroundColor,
    this.padding,
    this.onTap,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    Widget row = Row(
      mainAxisAlignment: mainAxisAlignment,
      crossAxisAlignment: crossAxisAlignment,
      textDirection: textDirection,
      verticalDirection: verticalDirection,
      mainAxisSize: mainAxisSize,
      children: children,
    );

    row = Container(
      width: width ?? double.infinity, // 默认最大宽度
      height: height, // 可选高度
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width, // 最大宽度 = 屏幕宽度
      ),
      padding: padding,
      color: backgroundColor,
      child: row,
    );

    if (onTap != null) {
      row = GestureDetector(onTap: onTap, child: row);
    }

    return row;
  }
}
