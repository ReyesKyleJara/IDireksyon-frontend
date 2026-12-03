import 'package:flutter/material.dart';

/// A single continuous scrim avoids seams between separate translucent panels.
class TutorialSpotlight extends StatelessWidget {
  const TutorialSpotlight({super.key, this.target, this.blockTarget = false});

  static const dimColor = Color(0x66000000);
  final Rect? target;
  final bool blockTarget;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: ClipPath(
          clipper: _SpotlightClipper(target),
          child: const ColoredBox(
            color: dimColor,
            child: AbsorbPointer(child: SizedBox.expand()),
          ),
        ),
      ),
      if (target case final rect?)
        Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            ignoring: !blockTarget,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFFFD576), width: 3.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: blockTarget
                  ? const AbsorbPointer(child: SizedBox.expand())
                  : null,
            ),
          ),
        ),
    ],
  );
}

class _SpotlightClipper extends CustomClipper<Path> {
  const _SpotlightClipper(this.target);
  final Rect? target;

  @override
  Path getClip(Size size) {
    final path = Path()..fillType = PathFillType.evenOdd;
    path.addRect(Offset.zero & size);
    if (target case final rect?) {
      path.addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(12)));
    }
    return path;
  }

  @override
  bool shouldReclip(_SpotlightClipper oldClipper) =>
      oldClipper.target != target;
}
