import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../common/app_colors.dart';

class AlOutlinedButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final double? width;
  final double? height;
  final Color? textColor;
  final double? fontSize;
  final bool isBold;
  final Color? borderColor;

  const AlOutlinedButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.width,
    this.height,
    this.textColor,
    this.fontSize,
    this.isBold = false,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height ?? 48.h,
      width: width ?? double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: BorderSide(color: borderColor ?? AppColors.line, width: 1.h),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(38.r),
          ),
          padding: EdgeInsets.zero,
        ),
        child: Text(
          text,
          style: TextStyle(
            color: textColor ?? AppColors.title,
            fontSize: fontSize ?? 16.sp,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
