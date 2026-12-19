import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart';

class AlTabIndicator extends Decoration {
  final double width;
  final double height;
  final double radius;
  final double bottomPadding;
  final Color color;

  const AlTabIndicator({
    required this.width,
    required this.height,
    required this.radius,
    required this.bottomPadding,
    required this.color,
  });

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) {
    return _RoundedTabIndicatorPainter(this);
  }
}

class _RoundedTabIndicatorPainter extends BoxPainter {
  final AlTabIndicator decoration;

  _RoundedTabIndicatorPainter(this.decoration);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final Paint paint =
        Paint()
          ..color = decoration.color
          ..isAntiAlias = true;

    final double tabWidth = configuration.size?.width ?? 0;
    final double dx = offset.dx + (tabWidth - decoration.width) / 2;
    final double dy =
        offset.dy +
        (configuration.size?.height ?? 0) -
        decoration.bottomPadding -
        decoration.height;

    final Rect rect = Rect.fromLTWH(
      dx,
      dy,
      decoration.width,
      decoration.height,
    );

    final RRect rRect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(decoration.radius),
    );
    canvas.drawRRect(rRect, paint);
  }
}
