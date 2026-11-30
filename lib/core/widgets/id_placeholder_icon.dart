import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The IDireksyon logo tinted to match the surrounding ID placeholder.
class IdPlaceholderIcon extends StatelessWidget {
  const IdPlaceholderIcon({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/idireksyon-logo.svg',
    width: size * .7,
    height: size * .7,
    fit: BoxFit.contain,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}
