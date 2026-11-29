import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Background of the Home banners: a bright blue gradient with soft waves and
/// a faint government-building outline.
const homeBannerGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF15397A), Color(0xFF1E57B0), Color(0xFF3786E0)],
  stops: [0, .55, 1],
);

/// Small cyan line under the banner's eyebrow label.
class BannerAccentDash extends StatelessWidget {
  const BannerAccentDash({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 3,
    decoration: BoxDecoration(
      color: const Color(0xFF63D4F7),
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

/// Waves and the building outline, drawn over [homeBannerGradient].
class BannerArtPainter extends CustomPainter {
  const BannerArtPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    Paint fill(double alpha) =>
        Paint()..color = Colors.white.withValues(alpha: alpha);

    // Soft light sweep across the top right.
    canvas.drawPath(
      Path()
        ..moveTo(w * .42, 0)
        ..cubicTo(w * .58, h * .32, w * .8, h * .1, w, h * .4)
        ..lineTo(w, 0)
        ..close(),
      fill(.07),
    );

    _building(canvas, size, fill);

    // Rolling hills along the bottom, in front of the building's base.
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .8)
        ..cubicTo(w * .3, h * .64, w * .62, h * .98, w, h * .72)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      fill(.06),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .92)
        ..cubicTo(w * .34, h * .82, w * .66, h * 1.02, w, h * .86)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      fill(.06),
    );
  }

  void _building(Canvas canvas, Size size, Paint Function(double) fill) {
    final bw = math.min(size.width * .36, 150.0);
    final bh = bw * .62;
    final cx = size.width * .56;
    final base = size.height * .9;
    final paint = fill(.09);

    // Low wings with windows on both sides.
    for (final side in [-1, 1]) {
      final wingW = bw * .42;
      final left = side < 0 ? cx - bw * .5 - wingW : cx + bw * .5;
      final top = base - bh * .42;
      canvas.drawRect(Rect.fromLTWH(left, top, wingW, bh * .42), fill(.05));
      for (var i = 0; i < 3; i++) {
        canvas.drawRect(
          Rect.fromLTWH(
            left + wingW * (.12 + i * .3),
            top + bh * .12,
            wingW * .16,
            bh * .14,
          ),
          fill(.07),
        );
      }
    }

    // Steps.
    canvas.drawRect(
      Rect.fromLTWH(cx - bw * .52, base - bh * .07, bw * 1.04, bh * .07),
      paint,
    );

    // Columns.
    final colTop = base - bh * .62;
    const count = 6;
    final colW = bw * .07;
    final span = bw * .8 - colW;
    for (var i = 0; i < count; i++) {
      canvas.drawRect(
        Rect.fromLTWH(
          cx - bw * .4 + span * i / (count - 1),
          colTop,
          colW,
          base - bh * .07 - colTop,
        ),
        paint,
      );
    }

    // Beam and roof.
    final beamTop = colTop - bh * .1;
    canvas.drawRect(
      Rect.fromLTWH(cx - bw * .47, beamTop, bw * .94, bh * .1),
      paint,
    );
    final peak = beamTop - bh * .24;
    canvas.drawPath(
      Path()
        ..moveTo(cx - bw * .5, beamTop)
        ..lineTo(cx, peak)
        ..lineTo(cx + bw * .5, beamTop)
        ..close(),
      paint,
    );

    // Flag.
    final poleTop = peak - bh * .32;
    canvas.drawRect(Rect.fromLTWH(cx - 1, poleTop, 2, peak - poleTop), paint);
    canvas.drawRect(Rect.fromLTWH(cx + 1, poleTop, bw * .13, bh * .1), paint);
  }

  @override
  bool shouldRepaint(covariant BannerArtPainter oldDelegate) => false;
}

/// Folder with a document peeking out, for the My Inventory tile.
class InventoryArt extends StatelessWidget {
  const InventoryArt({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 58,
      height: 52,
      child: Stack(
        children: [
          Positioned(
            left: 20,
            top: 0,
            child: Transform.rotate(
              angle: .12,
              child: Container(
                width: 26,
                height: 32,
                padding: const EdgeInsets.fromLTRB(5, 7, 5, 0),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFBCD6F5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final f in const [1.0, .8, 1.0, .6]) ...[
                      FractionallySizedBox(
                        widthFactor: f,
                        child: Container(
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: const Color(0xFF7FB0EA),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -2,
            bottom: -6,
            child: ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF3A8CEB), Color(0xFF174B9E)],
              ).createShader(rect),
              child: const Icon(
                Icons.folder_rounded,
                size: 56,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Red pin over a folded map, for the Office Finder tile.
class OfficeFinderArt extends StatelessWidget {
  const OfficeFinderArt({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 58,
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: -3,
            child: ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFA9D0FA), Color(0xFF5E9FE8)],
              ).createShader(rect),
              child: const Icon(
                Icons.map_rounded,
                size: 46,
                color: Colors.white,
              ),
            ),
          ),
          Positioned(
            top: 0,
            child: ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF2635F), Color(0xFFC93A3A)],
              ).createShader(rect),
              child: const Icon(
                Icons.location_on_rounded,
                size: 34,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
