import 'package:flutter/material.dart';

class JourneyFlagIcon extends StatelessWidget {
  const JourneyFlagIcon({super.key, required this.color, this.size = 24});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _JourneyFlagPainter(color));
}

class _JourneyFlagPainter extends CustomPainter {
  const _JourneyFlagPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    drawJourneyFlag(canvas, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_JourneyFlagPainter oldDelegate) =>
      color != oldDelegate.color;
}

/// Draws the Journey flag on a canvas scaled to a 24×24 icon.
void drawJourneyFlag(Canvas canvas, Paint fill, {Paint? outline}) {
  final flag = Path()
    ..moveTo(7, 5)
    ..cubicTo(12, 2, 15, 8, 20, 5)
    ..quadraticBezierTo(21, 4.5, 21, 6)
    ..lineTo(21, 13)
    ..cubicTo(16, 16, 12, 10, 7, 13)
    ..close();
  final poleRadius = outline == null ? 1.5 : outline.strokeWidth / 2;
  canvas.drawPath(flag, outline ?? fill);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTRB(6 - poleRadius, 2, 6 + poleRadius, 20),
      Radius.circular(poleRadius),
    ),
    fill,
  );
  canvas.drawCircle(const Offset(6, 20), 2.5, fill);
}
