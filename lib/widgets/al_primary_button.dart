import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../common/app_colors.dart';

class AlPrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final double? width;
  final double? height;
  final Color? textColor;
  final double? fontSize;
  final double? opacity;
  final FontWeight? fontWeight;
  final Widget? child; // 新增：可以传入自定义 Widget

  const AlPrimaryButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.width,
    this.height,
    this.textColor,
    this.fontSize,
    this.opacity,
    this.fontWeight,
    this.child, // 外部可传 Widget
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width ?? double.infinity,
      height: height ?? 48.w,
      child: Opacity(
        opacity: opacity ?? 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(24.r),
          ),
          child: ElevatedButton(
            onPressed: onPressed,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24.r),
              ),
              padding: EdgeInsets.zero,
              splashFactory: NoSplash.splashFactory,
              overlayColor: Colors.transparent,
            ),
            child:
                child ??
                Text(
                  text,
                  style: TextStyle(
                    color: textColor ?? Colors.white,
                    fontSize: fontSize ?? 16.sp,
                    fontWeight: fontWeight ?? FontWeight.bold,
                  ),
                ),
          ),
        ),
      ),
    );
  }
}
