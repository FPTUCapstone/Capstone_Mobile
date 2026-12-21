import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_section_card.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/mapbox_navigation_map.dart'
    show navigationRouteGeoJson;

/// UC-12 "Show on Map": a small map with the place, a full-screen map, the
/// address to copy for a Grab or taxi driver, and the [directions] box. Both
/// maps draw [route] from [origin] while one is shown.
class PoiLocationCard extends StatelessWidget {
  const PoiLocationCard({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.address,
    this.route,
    this.origin,
    this.directions,
    super.key,
  });

  final String name;
  final double latitude;
  final double longitude;
  final String? address;
  final NavigationRoute? route;
  final NavigationCoordinate? origin;
  final Widget? directions;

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
                        route: route,
                        origin: origin,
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
          if (directions case final directions?) ...[
            const Divider(height: 28, color: PoiPalette.line),
            directions,
          ],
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
            route: route,
            origin: origin,
            interactive: true,
          ),
        ),
      ),
    );
  }
}

/// Mapbox map centred on one place, with an optional [route] from [origin].
/// Widget tests and builds without a valid `pk.` token get a plain placeholder
/// instead of the native view.
class PoiLocationMap extends StatefulWidget {
  const PoiLocationMap({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.route,
    this.origin,
    this.interactive = false,
    super.key,
  });

  final String name;
  final double latitude;
  final double longitude;
  final NavigationRoute? route;
  final NavigationCoordinate? origin;
  final bool interactive;

  static bool get _isWidgetTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Whether this build can show a native Mapbox map.
  static bool get isMapboxReady {
    final token = locateOptional<AppConfig>()?.mapboxAccessToken;
    return !kIsWeb &&
        token != null &&
        token.startsWith('pk.') &&
        !_isWidgetTest;
  }

  @override
  State<PoiLocationMap> createState() => _PoiLocationMapState();
}

class _PoiLocationMapState extends State<PoiLocationMap> {
  static const _routeSourceId = 'poi-route-source';
  static const _routeCasingLayerId = 'poi-route-casing';
  static const _routeLayerId = 'poi-route-line';

  MapboxMap? _map;
  bool _routeDrawn = false;

  bool get _validCoordinates =>
      widget.latitude.isFinite &&
      widget.longitude.isFinite &&
      widget.latitude.abs() <= 90 &&
      widget.longitude.abs() <= 180 &&
      !(widget.latitude == 0 && widget.longitude == 0);

  @override
  void didUpdateWidget(PoiLocationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new route recreates the native map (see the key in build).
    if (oldWidget.route != widget.route) {
      _map = null;
      _routeDrawn = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_validCoordinates || !PoiLocationMap.isMapboxReady) {
      return _Placeholder(
        key: const ValueKey('poi-location-map-placeholder'),
        message: _validCoordinates
            ? 'Bản đồ chưa khả dụng trên bản cài này.'
            : 'Toạ độ của địa điểm đang được cập nhật.',
      );
    }
    final center = Point(
      coordinates: Position(widget.longitude, widget.latitude),
    );
    return Semantics(
      label: widget.route == null
          ? 'Bản đồ vị trí ${widget.name}'
          : 'Bản đồ tuyến đường đến ${widget.name}',
      child: MapWidget(
        // Routes change rarely (asking for one, changing mode): rebuilding
        // the map is simpler than syncing sources on an existing one.
        key: ValueKey(
          'poi-location-map-${widget.interactive}-'
          '${identityHashCode(widget.route)}',
        ),
        viewport: CameraViewportState(center: center, zoom: 15),
        onMapCreated: (map) async {
          _map = map;
          try {
            await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
            final circles = await map.annotations
                .createCircleAnnotationManager();
            final origin = widget.origin;
            await circles.createMulti([
              CircleAnnotationOptions(
                geometry: center,
                circleRadius: 9,
                circleColor: PoiPalette.tealDark.toARGB32(),
                circleStrokeColor: Colors.white.toARGB32(),
                circleStrokeWidth: 3,
              ),
              if (origin != null && widget.route != null)
                CircleAnnotationOptions(
                  geometry: Point(
                    coordinates: Position(origin.longitude, origin.latitude),
                  ),
                  circleRadius: 7,
                  circleColor: const Color(0xFF2563EB).toARGB32(),
                  circleStrokeColor: Colors.white.toARGB32(),
                  circleStrokeWidth: 3,
                ),
            ]);
            if (await map.isStyleLoaded()) await _drawRoute(map);
          } catch (error) {
            debugPrint('[Mapbox] POI location marker failed: $error');
          }
        },
        onStyleLoadedListener: (_) {
          final map = _map;
          if (map != null) _drawRoute(map);
        },
      ),
    );
  }

  Future<void> _drawRoute(MapboxMap map) async {
    final route = widget.route;
    final origin = widget.origin;
    if (route == null || _routeDrawn || !mounted) return;
    _routeDrawn = true;
    try {
      await map.addSource(
        GeoJsonSource(id: _routeSourceId, data: navigationRouteGeoJson(route)),
      );
      await map.addLayer(
        LineLayer(
          id: _routeCasingLayerId,
          sourceId: _routeSourceId,
          lineColor: Colors.white.toARGB32(),
          lineWidth: 8,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
      );
      await map.addLayer(
        LineLayer(
          id: _routeLayerId,
          sourceId: _routeSourceId,
          lineColor: PoiPalette.teal.toARGB32(),
          lineWidth: 5,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
      );
      final points = [
        for (final p in route.geometry)
          Point(coordinates: Position(p.longitude, p.latitude)),
        if (origin != null)
          Point(coordinates: Position(origin.longitude, origin.latitude)),
        Point(coordinates: Position(widget.longitude, widget.latitude)),
      ];
      final camera = await map.cameraForCoordinatesPadding(
        points,
        CameraOptions(bearing: 0, pitch: 0),
        MbxEdgeInsets(top: 28, left: 28, bottom: 28, right: 28),
        16,
        null,
      );
      if (mounted) await map.setCamera(camera);
    } catch (error) {
      debugPrint('[Mapbox] POI route overlay failed: $error');
    }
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
