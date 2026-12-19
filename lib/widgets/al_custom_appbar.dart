import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

typedef BackAction = void Function();

class AlCustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? centerWidget;
  final List<Widget>? rightActions;
  final BackAction? back;
  final Color backgroundColor;
  final PreferredSizeWidget? bottom;
  final bool canBack;
  final double rightPadding;

  const AlCustomAppBar({
    super.key,
    this.centerWidget,
    this.rightActions,
    this.back,
    this.backgroundColor = Colors.white,
    this.bottom,
    this.canBack = true,
    this.rightPadding = 0,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: backgroundColor,
      toolbarHeight: 56.h,
      automaticallyImplyLeading: false,
      leading: canBack ? BackButton(onPressed: back) : null,
      title: centerWidget,
      centerTitle: true,
      actions: [
        ...?rightActions,
        if (rightPadding > 0) SizedBox(width: rightPadding),
      ],
      bottom: bottom,
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(56.h + (bottom?.preferredSize.height ?? 0));
}
