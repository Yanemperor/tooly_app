import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

typedef BackAction = void Function();

class AlAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String? title;
  final Widget? centerWidget; // ✅ 新增支持中间自定义组件
  final List<Widget>? rightActions;
  final BackAction? back;
  final Color backgroundColor;
  final Color titleTextColor;
  final Color backIconColor;
  final PreferredSizeWidget? bottom;
  final bool canBack;
  final TextStyle? titleStyle;

  const AlAppBar({
    super.key,
    this.title,
    this.centerWidget,
    this.rightActions,
    this.back,
    this.backgroundColor = Colors.white,
    this.titleTextColor = Colors.black,
    this.backIconColor = Colors.black,
    this.bottom,
    this.canBack = true,
    this.titleStyle,
  });

  @override
  Widget build(BuildContext context) {
    final titleWidget =
        title != null
            ? Text(
              title!,
              style:
                  titleStyle ??
                  TextStyle(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.bold,
                    color: titleTextColor,
                  ),
            )
            : null;

    return AppBar(
      backgroundColor: backgroundColor,
      elevation: 0,
      automaticallyImplyLeading: false,
      scrolledUnderElevation: 0.0,
      leading:
          canBack
              ? IconButton(
                icon: Image.asset(
                  'assets/images/app_bar_back_icon.png',
                  width: 16.w,
                  height: 16.w,
                  color: backIconColor,
                ),
                onPressed: () {
                  if (back != null) {
                    back!();
                  } else {
                    Get.back(); // 默认使用 GetX 返回
                  }
                },
              )
              : null,
      title: centerWidget ?? titleWidget, // ✅ 这里支持 centerWidget 优先
      centerTitle: true,
      actions: rightActions,
      bottom: bottom,
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));
}
