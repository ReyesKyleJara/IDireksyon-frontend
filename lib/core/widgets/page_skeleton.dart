import 'package:flutter/material.dart';

import 'app_motion.dart';

enum SkeletonLayout {
  directory,
  results,
  offices,
  inventory,
  selection,
  roadmapSelection,
  confirmation,
  roadmap,
  roadmapLanding,
  startup,
}

/// Placeholders mirror the content that will replace them after loading.
class PageSkeleton extends StatefulWidget {
  const PageSkeleton({
    super.key,
    this.label = 'Loading page',
    this.layout = SkeletonLayout.startup,
    this.scrollable = true,
    this.lightBackground = false,
    this.showSectionHeadings = true,
    this.padding = const EdgeInsets.all(20),
  });

  final String label;
  final SkeletonLayout layout;
  final bool scrollable;
  final bool lightBackground;
  final bool showSectionHeadings;
  final EdgeInsetsGeometry padding;

  @override
  State<PageSkeleton> createState() => _PageSkeletonState();
}

class _PageSkeletonState extends State<PageSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _shimmer.reset();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PageSkeleton(
      :layout,
      :lightBackground,
      :padding,
      :showSectionHeadings,
      :label,
      :scrollable,
    ) = widget;
    final dark =
        !lightBackground && Theme.of(context).brightness == Brightness.dark;
    final block = dark ? const Color(0xFF34465A) : const Color(0xFFDCE6F0);
    final highlight = dark ? const Color(0xFF465D73) : const Color(0xFFF0F5FA);
    final card = dark
        ? Theme.of(context).colorScheme.surfaceContainer
        : Colors.white;
    Widget shape(double width, double height, {double radius = 6}) => SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _ShimmerBlock(_shimmer, block, highlight, radius),
      ),
    );
    Widget lines({bool badge = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        shape(150, 14),
        const SizedBox(height: 8),
        if (badge) ...[shape(105, 18, radius: 8), const SizedBox(height: 8)],
        shape(double.infinity, 10),
        const SizedBox(height: 7),
        shape(125, 10),
      ],
    );
    Widget cardBox(
      Widget child, {
      EdgeInsetsGeometry inside = const EdgeInsets.all(14),
    }) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: inside,
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
    Widget sectionHeading() => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [shape(170, 18), const SizedBox(height: 8), shape(230, 10)],
      ),
    );
    Widget recordRow({bool badge = false, bool check = false}) => cardBox(
      Row(
        children: [
          shape(check ? 40 : 56, check ? 40 : 56, radius: 10),
          const SizedBox(width: 12),
          Expanded(child: lines(badge: badge)),
          const SizedBox(width: 12),
          shape(check ? 20 : 8, check ? 20 : 14, radius: 5),
        ],
      ),
    );
    Widget listGroup() => cardBox(
      Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            Row(
              children: [
                shape(36, 36, radius: 9),
                const SizedBox(width: 12),
                Expanded(child: shape(double.infinity, 12)),
                const SizedBox(width: 12),
                shape(20, 20),
              ],
            ),
          ],
        ],
      ),
    );
    Widget gridCard() => Expanded(
      child: cardBox(
        Column(
          children: [
            shape(72, 72, radius: 12),
            const SizedBox(height: 10),
            shape(85, 12),
            const SizedBox(height: 6),
            shape(60, 10),
          ],
        ),
      ),
    );
    Widget officeCard() => cardBox(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: shape(180, 16)),
              const SizedBox(width: 12),
              shape(8, 14),
            ],
          ),
          const SizedBox(height: 12),
          shape(double.infinity, 10),
          const SizedBox(height: 8),
          shape(180, 10),
          const SizedBox(height: 14),
          shape(110, 22, radius: 11),
        ],
      ),
    );
    Widget controls() => Column(
      children: [
        shape(double.infinity, 38, radius: 12),
        const SizedBox(height: 10),
        shape(double.infinity, 48, radius: 14),
        const SizedBox(height: 12),
      ],
    );
    final content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (layout == SkeletonLayout.startup) ...[
            Row(
              key: const ValueKey('home-skeleton-header'),
              children: [
                shape(50, 50, radius: 25),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      shape(115, 12),
                      const SizedBox(height: 6),
                      shape(165, 23),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              key: const ValueKey('home-skeleton-banner'),
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  shape(105, 10),
                  const SizedBox(height: 12),
                  shape(30, 4),
                  const SizedBox(height: 12),
                  shape(170, 24),
                  const SizedBox(height: 6),
                  shape(145, 24),
                  const SizedBox(height: 12),
                  shape(170, 11),
                  const SizedBox(height: 7),
                  shape(145, 11),
                  const SizedBox(height: 20),
                  shape(130, 46, radius: 12),
                ],
              ),
            ),
            const SizedBox(height: 28),
            shape(125, 20),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                Widget action() => Container(
                  key: const ValueKey('home-skeleton-action'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      shape(48, 48, radius: 12),
                      const SizedBox(height: 14),
                      shape(100, 16),
                      const SizedBox(height: 8),
                      shape(double.infinity, 11),
                      const SizedBox(height: 7),
                      shape(75, 11),
                    ],
                  ),
                );
                if (MediaQuery.textScalerOf(context).scale(1) >= 1.4) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [action(), const SizedBox(height: 12), action()],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: action()),
                    const SizedBox(width: 12),
                    Expanded(child: action()),
                  ],
                );
              },
            ),
            const SizedBox(height: 28),
            shape(190, 20),
            const SizedBox(height: 8),
            shape(210, 11),
            const SizedBox(height: 16),
            for (var i = 0; i < 2; i++)
              cardBox(
                Row(
                  children: [
                    shape(76, 76, radius: 14),
                    const SizedBox(width: 14),
                    Expanded(child: lines()),
                    const SizedBox(width: 6),
                    shape(8, 16),
                  ],
                ),
              ),
          ] else if (layout == SkeletonLayout.directory) ...[
            sectionHeading(),
            for (var i = 0; i < 3; i++) recordRow(badge: true),
            sectionHeading(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [gridCard(), const SizedBox(width: 10), gridCard()],
            ),
            sectionHeading(),
            recordRow(),
          ] else if (layout == SkeletonLayout.results) ...[
            if (showSectionHeadings) sectionHeading(),
            for (var i = 0; i < 4; i++) recordRow(),
          ] else if (layout == SkeletonLayout.offices) ...[
            for (var i = 0; i < 3; i++) officeCard(),
          ] else if (layout == SkeletonLayout.inventory) ...[
            controls(),
            listGroup(),
          ] else if (layout == SkeletonLayout.selection) ...[
            sectionHeading(),
            shape(double.infinity, 48, radius: 14),
            const SizedBox(height: 16),
            for (var i = 0; i < 5; i++)
              cardBox(
                Row(
                  children: [
                    shape(24, 24),
                    const SizedBox(width: 12),
                    Expanded(child: shape(double.infinity, 14)),
                  ],
                ),
              ),
          ] else if (layout == SkeletonLayout.roadmapSelection) ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF174B85),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  shape(90, 10),
                  const SizedBox(height: 10),
                  shape(180, 22),
                  const SizedBox(height: 10),
                  shape(double.infinity, 10),
                  const SizedBox(height: 6),
                  shape(200, 10),
                  const SizedBox(height: 16),
                  shape(double.infinity, 48, radius: 14),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                shape(60, 32, radius: 16),
                const SizedBox(width: 8),
                shape(60, 32, radius: 16),
                const SizedBox(width: 8),
                shape(90, 32, radius: 16),
              ],
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < 4; i++) recordRow(check: true),
          ] else if (layout == SkeletonLayout.confirmation) ...[
            sectionHeading(),
            listGroup(),
            sectionHeading(),
            listGroup(),
          ] else if (layout == SkeletonLayout.roadmapLanding) ...[
            if (showSectionHeadings) ...[
              shape(175, 28),
              const SizedBox(height: 8),
              shape(260, 13),
              const SizedBox(height: 20),
            ],
            Container(
              key: const ValueKey('roadmap-skeleton-tabs'),
              height: 40,
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(child: shape(double.infinity, 40, radius: 24)),
                  const Expanded(child: SizedBox()),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Container(
              key: const ValueKey('roadmap-skeleton-banner'),
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  shape(160, 23),
                  const SizedBox(height: 8),
                  shape(130, 23),
                  const SizedBox(height: 16),
                  shape(200, 11),
                  const SizedBox(height: 8),
                  shape(150, 11),
                  const SizedBox(height: 20),
                  shape(175, 46, radius: 12),
                ],
              ),
            ),
            const SizedBox(height: 28),
            shape(135, 20),
            const SizedBox(height: 14),
            Container(
              key: const ValueKey('roadmap-skeleton-steps'),
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(height: 18),
                    Row(
                      children: [
                        shape(30, 30, radius: 15),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              shape(150, 14),
                              const SizedBox(height: 7),
                              shape(double.infinity, 10),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            recordRow(),
          ] else if (layout == SkeletonLayout.roadmap) ...[
            cardBox(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  shape(180, 18),
                  const SizedBox(height: 12),
                  shape(double.infinity, 10),
                  const SizedBox(height: 16),
                  shape(double.infinity, 8),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < 3; i++) recordRow(check: true),
          ] else ...[
            sectionHeading(),
            for (var i = 0; i < 3; i++) recordRow(),
          ],
        ],
      ),
    );
    return Semantics(
      label: label,
      liveRegion: true,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: scrollable ? SingleChildScrollView(child: content) : content,
        ),
      ),
    );
  }
}

class _ShimmerBlock extends CustomPainter {
  _ShimmerBlock(this.progress, this.base, this.highlight, this.radius)
    : super(repaint: progress);

  final Animation<double> progress;
  final Color base;
  final Color highlight;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final paint = Paint()..color = base;
    if (progress.value > 0) {
      final bandWidth = size.width * .85;
      final left = (size.width + bandWidth) * progress.value - bandWidth;
      paint.shader = LinearGradient(colors: [base, highlight, base])
          .createShader(Rect.fromLTWH(left, 0, bandWidth, size.height));
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ShimmerBlock oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.base != base ||
      oldDelegate.highlight != highlight ||
      oldDelegate.radius != radius;
}
