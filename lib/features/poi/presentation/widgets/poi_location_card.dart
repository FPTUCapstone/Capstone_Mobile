import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_section_card.dart';

/// UC-12 "Show on Map": a small map with the place, a full-screen map, and the
/// address to copy for a Grab or taxi driver. No routing: the app never calls
/// the Mapbox Directions API from here.
class PoiLocationCard extends StatelessWidget {
  const PoiLocationCard({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.address,
    super.key,
  });

  final String name;
  final double latitude;
  final double longitude;
  final String? address;

  String get _copyText =>
      address ??
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  @override
  Widget build(BuildContext context) {
    return PoiSectionCard(
      title: 'Vị trí',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 180,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: PoiLocationMap(
                        name: name,
                        latitude: latitude,
                        longitude: longitude,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _openFullMap(context),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openFullMap(context),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text(
                    'Xem trên bản đồ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _copy(context),
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text(
                    'Sao chép địa chỉ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _copyText));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Đã sao chép địa chỉ.')));
  }

  Future<void> _openFullMap(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            leading: IconButton(
              tooltip: 'Đóng bản đồ',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ),
          body: PoiLocationMap(
            name: name,
            latitude: latitude,
            longitude: longitude,
            interactive: true,
          ),
        ),
      ),
    );
  }
}

/// Mapbox map centred on one place. Widget tests and builds without a valid
/// `pk.` token get a plain placeholder instead of the native view.
class PoiLocationMap extends StatelessWidget {
  const PoiLocationMap({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.interactive = false,
    super.key,
  });

  final String name;
  final double latitude;
  final double longitude;
  final bool interactive;

  static bool get _isWidgetTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  bool get _validCoordinates =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      !(latitude == 0 && longitude == 0);

  @override
  Widget build(BuildContext context) {
    final token = locateOptional<AppConfig>()?.mapboxAccessToken;
    final ready =
        !kIsWeb && token != null && token.startsWith('pk.') && !_isWidgetTest;
    if (!_validCoordinates || !ready) {
      return _Placeholder(
        key: const ValueKey('poi-location-map-placeholder'),
        message: _validCoordinates
            ? 'Bản đồ chưa khả dụng trên bản cài này.'
            : 'Toạ độ của địa điểm đang được cập nhật.',
      );
    }
    final center = Point(coordinates: Position(longitude, latitude));
    return Semantics(
      label: 'Bản đồ vị trí $name',
      child: MapWidget(
        key: ValueKey('poi-location-map-$interactive'),
        viewport: CameraViewportState(center: center, zoom: 15),
        onMapCreated: (map) async {
          try {
            final circles = await map.annotations
                .createCircleAnnotationManager();
            await circles.create(
              CircleAnnotationOptions(
                geometry: center,
                circleRadius: 9,
                circleColor: PoiPalette.tealDark.toARGB32(),
                circleStrokeColor: Colors.white.toARGB32(),
                circleStrokeWidth: 3,
              ),
            );
            await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
          } catch (error) {
            debugPrint('[Mapbox] POI location marker failed: $error');
          }
        },
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: PoiPalette.land,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.place, color: PoiPalette.tealDark, size: 30),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: PoiPalette.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
