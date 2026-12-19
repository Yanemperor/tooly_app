import 'package:flutter/material.dart';

class AlText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool softWrap;
  final BorderRadius? borderRadius;
  final double? lineHeight;
  final double? lineHeightPx;
  final double? width;
  final double? height;
  final double? size;

  const AlText(
    this.text, {
    super.key,
    this.style,
    this.backgroundColor,
    this.padding,
    this.onTap,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
    this.softWrap = true,
    this.borderRadius,
    this.lineHeight,
    this.lineHeightPx,
    this.width,
    this.height,
    this.size,
  });

  @override
  Widget build(BuildContext context) {
    final fontSize = style?.fontSize ?? 14.0;
    final effectiveLineHeight =
        lineHeightPx != null ? lineHeightPx! / fontSize : lineHeight;

    final effectiveStyle = (style ?? const TextStyle()).copyWith(
      height: effectiveLineHeight,
    );

    Widget child = Text(
      text,
      style: effectiveStyle,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: softWrap,
    );

    if (padding != null || backgroundColor != null) {
      child = Container(
        padding: padding,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: borderRadius,
        ),
        child: child,
      );
    }

    // 宽高控制
    if (size != null || width != null || height != null) {
      child = SizedBox(
        width: size ?? width,
        height: size ?? height,
        child: child,
      );
    }

    // 限制最大宽度为屏幕宽
    child = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width),
      child: child,
    );

    if (onTap != null) {
      child = GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.translucent,
        child: child,
      );
    }

    return child;
  }
}
