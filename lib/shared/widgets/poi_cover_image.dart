import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';

/// Resolves a bundled destination image asset in `assets/images/destinations/`
/// matching Vietnamese or English place names when no remote URL is available.
String? bundledLandmarkAsset(String? rawName, {String? extraContext}) {
  final haystack = '${rawName ?? ''} ${extraContext ?? ''}'
      .trim()
      .toLowerCase();
  if (haystack.isEmpty) return null;

  if (haystack.contains('marble mountain') ||
      haystack.contains('ngũ hành sơn') ||
      haystack.contains('thuy son') ||
      haystack.contains('thủy sơn') ||
      haystack.contains('am phu') ||
      haystack.contains('âm phủ')) {
    return 'assets/images/destinations/marble_mountains.jpg';
  }
  if (haystack.contains('son tra') ||
      haystack.contains('sơn trà') ||
      haystack.contains('linh ung') ||
      haystack.contains('linh ứng') ||
      haystack.contains('bãi bụt')) {
    return 'assets/images/destinations/son_tra_pagoda.jpg';
  }
  if (haystack.contains('my khe') || haystack.contains('mỹ khê')) {
    return 'assets/images/destinations/my_khe_beach.jpg';
  }
  if (haystack.contains('dragon bridge') ||
      haystack.contains('cầu rồng') ||
      haystack.contains('hải châu') ||
      haystack.contains('đà nẵng') ||
      haystack.contains('da nang')) {
    return 'assets/images/destinations/danang_dragon_bridge.jpg';
  }
  if (haystack.contains('ba na') ||
      haystack.contains('bà nà') ||
      haystack.contains('golden bridge') ||
      haystack.contains('cầu vàng')) {
    return 'assets/images/destinations/bana_golden_bridge.jpg';
  }
  if (haystack.contains('hoi an') ||
      haystack.contains('hội an') ||
      haystack.contains('phố cổ') ||
      haystack.contains('bạch đằng') ||
      haystack.contains('cửa đại') ||
      haystack.contains('thu bồn')) {
    return 'assets/images/destinations/hoian_ancient_town.jpg';
  }
  if (haystack.contains('ngo mon') ||
      haystack.contains('ngọ môn') ||
      haystack.contains('imperial city') ||
      haystack.contains('đại nội') ||
      haystack.contains('cố đô') ||
      haystack.contains('huế') ||
      haystack.contains('hue') ||
      haystack.contains('lê lợi')) {
    return 'assets/images/destinations/hue_ngo_mon.jpg';
  }
  return null;
}

/// Renders a POI or Stay facility cover image with remote URL + bundled landmark
/// asset fallback, falling back to [fallback] when neither matches.
final class PoiCoverImage extends StatelessWidget {
  const PoiCoverImage({
    required this.name,
    required this.fallback,
    this.imageUrl,
    this.extraContext,
    super.key,
  });

  final String? name;
  final String? extraContext;
  final String? imageUrl;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final bundled = bundledLandmarkAsset(name, extraContext: extraContext);
    final remote = imageUrl?.trim();

    Widget buildBundledOrFallback() {
      if (bundled != null) {
        return Image.asset(
          bundled,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        );
      }
      return fallback;
    }

    if (remote != null && remote.isNotEmpty) {
      if (remote.startsWith('assets/')) {
        return Image.asset(
          remote,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => buildBundledOrFallback(),
        );
      }
      return Image.network(
        remote,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => buildBundledOrFallback(),
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : buildBundledOrFallback(),
      );
    }

    return buildBundledOrFallback();
  }
}

/// Default Coastal banner placeholder when a POI/Stay has no remote or bundled photo.
final class PoiCoverPlaceholder extends StatelessWidget {
  const PoiCoverPlaceholder({
    required this.icon,
    this.bgColor,
    this.iconColor,
    this.iconSize = 36,
    super.key,
  });

  final IconData icon;
  final Color? bgColor;
  final Color? iconColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bgColor ?? palette.softAccent, palette.canvas],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: iconSize,
          color: (iconColor ?? palette.primary).withValues(alpha: 0.72),
        ),
      ),
    );
  }
}
