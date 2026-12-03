import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A short dotted route ending at a gold flag, like the journey it leads to.
class JourneyRouteArt extends StatelessWidget {
  const JourneyRouteArt({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 92,
      child: Center(
        child: SizedBox(
          width: 92,
          height: 120,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _RoutePainter())),
              Positioned(
                right: 0,
                top: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.accentGold,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const SizedBox.square(
                    dimension: 40,
                    child: Icon(
                      Icons.flag_rounded,
                      size: 22,
                      color: Color(0xFF163F65),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(8, size.height - 8);
    final middle = Offset(size.width * .46, size.height * .56);
    final route = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        size.width * .62,
        size.height * .98,
        size.width * .02,
        size.height * .62,
        middle.dx,
        middle.dy,
      )
      ..cubicTo(
        size.width * .78,
        size.height * .5,
        size.width * .78,
        size.height * .46,
        size.width - 20,
        36,
      );
    final dash = Paint()
      ..color = Colors.white.withValues(alpha: .5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final metric in route.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 3), dash);
      }
    }
    final dot = Paint()..color = Colors.white;
    canvas.drawCircle(start, 6, dot);
    canvas.drawCircle(middle, 6, dot);
  }

  @override
  bool shouldRepaint(_RoutePainter oldDelegate) => false;
}
