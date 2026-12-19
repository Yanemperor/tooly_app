import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../common/app_colors.dart';

enum AlTextAlign { left, center, right }

class AlTextField extends StatefulWidget {
  final String? hintText;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final bool obscureText;
  final double? width;
  final double? height;
  final AlTextAlign textAlign;
  final int? maxLength;

  // 新增属性
  final Color? backgroundColor;
  final EdgeInsets? padding;
  final double borderRadius; // 圆角半径
  final Color? borderColor; // 边框颜色
  final double borderWidth; // 边框宽度

  const AlTextField({
    super.key,
    this.hintText,
    this.controller,
    this.onChanged,
    this.keyboardType,
    this.obscureText = false,
    this.width,
    this.height,
    this.textAlign = AlTextAlign.left,
    this.maxLength,
    this.backgroundColor,
    this.padding,
    this.borderRadius = 0.0,
    this.borderColor,
    this.borderWidth = 0.0,
  });

  @override
  State<AlTextField> createState() => _AlTextFieldState();
}

class _AlTextFieldState extends State<AlTextField> {
  final _local = TextEditingController();
  TextEditingController get _controller => widget.controller ?? _local;

  @override
  void dispose() {
    _local.dispose();
    super.dispose();
  }

  void _clearText() {
    _controller.clear();
    widget.onChanged?.call("");
  }

  TextAlign _getTextAlign() {
    switch (widget.textAlign) {
      case AlTextAlign.center:
        return TextAlign.center;
      case AlTextAlign.right:
        return TextAlign.right;
      case AlTextAlign.left:
        return TextAlign.left;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.width,
      height: widget.height,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? Colors.transparent,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border:
            widget.borderColor != null
                ? Border.all(
                  color: widget.borderColor!,
                  width: widget.borderWidth,
                )
                : null,
      ),
      alignment: Alignment.center,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              keyboardType: widget.keyboardType,
              obscureText: widget.obscureText,
              textAlign: _getTextAlign(),
              maxLength: widget.maxLength,
              style: TextStyle(
                fontSize: 14.sp,
                height: 1.2,
                color: AppColors.title,
              ),
              decoration: InputDecoration(
                hintText: widget.hintText ?? '',
                hintStyle: TextStyle(fontSize: 14.sp, color: AppColors.hint),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                counterText: '',
              ),
              onChanged: widget.onChanged,
            ),
          ),
          ValueListenableBuilder(
            valueListenable: _controller,
            builder:
                (_, value, __) =>
                    value.text.isEmpty
                        ? const SizedBox.shrink()
                        : GestureDetector(
                          onTap: _clearText,
                          child: Container(
                            width: 18.w,
                            height: 18.w,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.highlight_off,
                              size: 14.sp,
                              color: AppColors.text,
                            ),
                          ),
                        ),
          ),
        ],
      ),
    );
  }
}
