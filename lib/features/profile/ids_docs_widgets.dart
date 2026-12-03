import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/catalog_image.dart';

class IdsDocsHeader extends StatelessWidget {
  const IdsDocsHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.onBack,
  });
  final String title, subtitle;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 40,
          width: 40,
          child: IconButton(
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
            tooltip: 'Back',
            onPressed: onBack ?? () => Navigator.maybePop(context),
            icon: Icon(
              Icons.arrow_back_rounded,
              color: Theme.of(context).colorScheme.onSurface,
              size: 25,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 24,
            height: 1.18,
            letterSpacing: -.65,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class IdsDocsSurface extends StatelessWidget {
  const IdsDocsSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.brightness == Brightness.dark
            ? colors.surfaceContainer
            : Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: .08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: AppTheme.cardBorder(colors).withValues(alpha: .65),
        ),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(18), child: child),
    );
  }
}

class IdsDocsThumbnail extends StatelessWidget {
  const IdsDocsThumbnail({
    super.key,
    this.url,
    required this.document,
    this.size = 46,
  });
  final String? url;
  final bool document;
  final double size;
  @override
  Widget build(BuildContext context) => CatalogImage(
    url: url,
    size: size,
    radius: 6,
    fit: BoxFit.contain,
    fallback: Center(
      child: Container(
        width: document ? size * .65 : size,
        height: document ? size * .82 : size * .64,
        decoration: BoxDecoration(
          color: const Color(0xFFE6F3FF),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: const Color(0xFF9DC9EA)),
        ),
        child: Icon(
          document ? Icons.description_outlined : Icons.badge_outlined,
          size: document ? size * .57 : size * .6,
          color: const Color(0xFF6BAAD3),
        ),
      ),
    ),
  );
}

/// Two lightweight ID illustrations, matching the collection banner.
class IdsDocsCollectionArt extends StatelessWidget {
  const IdsDocsCollectionArt({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 100,
    height: 112,
    child: Stack(
      children: [
        Positioned(
          top: 12,
          left: 4,
          child: Transform.rotate(angle: .14, child: _card()),
        ),
        Positioned(
          bottom: 10,
          right: 0,
          child: Transform.rotate(angle: .08, child: _card()),
        ),
      ],
    ),
  );
  Widget _card() => Container(
    width: 80,
    height: 54,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      boxShadow: [
        BoxShadow(
          color: AppTheme.primaryBlue.withValues(alpha: .17),
          blurRadius: 8,
          offset: const Offset(2, 5),
        ),
      ],
    ),
    child: Row(
      children: [
        Container(
          width: 24,
          height: 33,
          decoration: BoxDecoration(
            color: const Color(0xFFD9EDFF),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Icon(
            Icons.person_rounded,
            color: Color(0xFF8FBEED),
            size: 25,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final width in [1.0, .7, .9])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: FractionallySizedBox(
                    widthFactor: width,
                    alignment: Alignment.centerLeft,
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFBAD7F5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
