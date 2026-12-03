import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/offline_store.dart';

/// The square picture of an ID or document. Shows [fallback] while there is no
/// image, while it loads, and if it cannot be loaded.
class CatalogImage extends StatelessWidget {
  const CatalogImage({
    super.key,
    required this.url,
    required this.size,
    required this.fallback,
    this.radius = 14,
    this.fit = BoxFit.cover,
  });

  final String? url;
  final double size;
  final double radius;
  final BoxFit fit;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final address = url;
    return SizedBox.square(
      dimension: size,
      child: address == null
          ? fallback
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Image.network(
                address,
                width: size,
                height: size,
                fit: fit,
                excludeFromSemantics: true,
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : fallback,
                errorBuilder: (_, _, _) => FutureBuilder<Map<String, dynamic>?>(
                  future: OfflineStore.catalog(),
                  builder: (context, snapshot) {
                    final images = snapshot.data?['images'];
                    final data = images is Map ? images[address] : null;
                    if (data is! String) return fallback;
                    try {
                      return Image.memory(
                        base64Decode(data),
                        width: size,
                        height: size,
                        fit: fit,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => fallback,
                      );
                    } on FormatException {
                      return fallback;
                    }
                  },
                ),
              ),
            ),
    );
  }
}
