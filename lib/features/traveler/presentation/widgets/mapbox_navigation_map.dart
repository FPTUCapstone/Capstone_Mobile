import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter/scheduler.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_puck_controller.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_map.dart';

/// Encodes [route] as a GeoJSON FeatureCollection with a single LineString
/// (`[longitude, latitude]` pairs) for Mapbox `GeoJsonSource(lineMetrics: true)`.
String navigationRouteGeoJson(NavigationRoute? route) {
  final points = route?.geometry;
  if (points == null || points.length < 2) {
    return '{"type":"FeatureCollection","features":[]}';
  }
  return json.encode({
    'type': 'FeatureCollection',
    'features': [
      {
        'type': 'Feature',
        'properties': const <String, Object?>{},
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            for (final p in points) [p.longitude, p.latitude],
          ],
        },
      },
    ],
  });
}

/// Computes camera padding that keeps the navigation puck strictly inside the
/// unobstructed band between the top guidance cards and the bottom trip panel,
/// clamping proportionally on compact screens so Mapbox always has room.
EdgeInsets navigationCameraPadding({
  required double viewportHeight,
  required double topOverlayHeight,
  required double bottomOverlayHeight,
  double horizontal = 32.0,
  double breathingRoom = 16.0,
  double minSafeBandHeight = 120.0,
}) {
  var top = math.max(0.0, topOverlayHeight) + breathingRoom;
  var bottom = math.max(0.0, bottomOverlayHeight) + breathingRoom;
  final maxCombined = math.max(0.0, viewportHeight - minSafeBandHeight);
  final combined = top + bottom;
  if (combined > maxCombined && combined > 0) {
    final scale = maxCombined / combined;
    top *= scale;
    bottom *= scale;
  }
  return EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);
}

/// Mapbox map dedicated to UC-13 online live navigation.
///
/// Renders the route via one `GeoJsonSource(lineMetrics: true)` + two
/// `LineLayer`s (white casing + Coastal Teal fill) trimmed on the GPU via
/// `line-trim-offset`, paired with a custom directional `LocationIndicatorLayer`
/// puck driven by the same single-clock [NavigationPuckController].
class MapboxNavigationMap extends StatefulWidget {
  const MapboxNavigationMap({
    super.key,
    required this.items,
    required this.targetItemId,
    required this.route,
    required this.position,
    this.isOffRoute = false,
    this.cameraPadding = const EdgeInsets.fromLTRB(32, 180, 32, 290),
  });

  final List<NavigationSessionItem> items;
  final int? targetItemId;
  final NavigationRoute? route;
  final NavigationPosition? position;
  final bool isOffRoute;

  /// Insets keeping the followed puck clear of top maneuver banners and the
  /// bottom trip panel (whether expanded or collapsed).
  final EdgeInsets cameraPadding;

  @override
  State<MapboxNavigationMap> createState() => MapboxNavigationMapState();
}

class MapboxNavigationMapState extends State<MapboxNavigationMap>
    with SingleTickerProviderStateMixin {
  static const _routeSourceId = 'tripmate-nav-route-source';
  static const _routeCasingLayerId = 'tripmate-nav-route-casing-layer';
  static const _routeFillLayerId = 'tripmate-nav-route-fill-layer';
  static const _puckLayerId = 'tripmate-nav-puck-layer';
  static const _puckShadowImageId = 'tripmate-nav-puck-shadow';
  static const _puckArrowImageId = 'tripmate-nav-puck-arrow';
  static const _followZoom = 16.0;
  static const _cameraBearingSmoothingRate = 5.0;
  static const _cameraPaddingSmoothingRate = 10.0;

  final _clock = Stopwatch()..start();
  final _controller = NavigationPuckController();
  final _pinImageCache = <String, Uint8List>{};

  late final Ticker _ticker;
  late final ViewportState? _initialViewport;
  late EdgeInsets _renderedPadding;

  MapboxMap? _map;
  PointAnnotationManager? _pinLayer;
  PointAnnotationManager? _labelLayer;
  StreamSubscription<Object?>? _panSubscription;

  bool _styleSetupStarted = false;
  bool _styleReady = false;
  bool _isFollowing = true;
  bool _didLockInitialCamera = false;
  bool _puckVisible = false;
  bool _hasCameraBearing = false;
  double _cameraBearing = 0.0;
  Duration _lastTickTime = Duration.zero;
  Duration _cameraEaseUntil = Duration.zero;

  NavigationRoute? _appliedRoute;
  double? _lastAppliedTrim;
  bool _frameInFlight = false;
  bool _needsAnotherFlush = false;
  Future<void> _styleQueue = Future.value();

  Duration get _now => _clock.elapsed;

  @override
  void initState() {
    super.initState();
    _renderedPadding = widget.cameraPadding;
    _ticker = createTicker(_onTick);
    if (widget.route != null) {
      _controller.setRoute(
        widget.route,
        now: _now,
        isOffRoute: widget.isOffRoute,
      );
    }
    if (widget.position != null) {
      _controller.onPosition(
        widget.position!,
        now: _now,
        isOffRoute: widget.isOffRoute,
      );
    }
    final focus = widget.position?.coordinate ?? _initialFocus();
    _initialViewport = focus == null
        ? null
        : CameraViewportState(
            center: _point(focus),
            zoom: widget.position != null ? _followZoom : 14,
          );
  }

  @override
  void didUpdateWidget(MapboxNavigationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final now = _now;

    if (!listEquals(oldWidget.items, widget.items) ||
        oldWidget.targetItemId != widget.targetItemId) {
      _scheduleMarkersSync();
    }

    var shouldFlush = false;
    if (oldWidget.route != widget.route) {
      _controller.setRoute(
        widget.route,
        now: now,
        isOffRoute: widget.isOffRoute,
      );
      _lastAppliedTrim = null;
      _scheduleRouteSourceSync();
      shouldFlush = true;
    }

    if (oldWidget.position != widget.position ||
        oldWidget.isOffRoute != widget.isOffRoute) {
      final pos = widget.position;
      if (pos != null) {
        _controller.onPosition(pos, now: now, isOffRoute: widget.isOffRoute);
        shouldFlush = true;
      }
    }

    if (oldWidget.cameraPadding != widget.cameraPadding &&
        _isFollowing &&
        _styleReady &&
        _didLockInitialCamera) {
      shouldFlush = true;
    }

    if (shouldFlush) {
      _ensureTickerRunning();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.stop();
    unawaited(_panSubscription?.cancel());
    super.dispose();
  }

  /// Resumes following the Traveler's puck in heading-up 2D mode.
  void recenter() {
    _isFollowing = true;
    final frame = _controller.sample(_now);
    if (frame != null) {
      _cameraBearing = frame.bearingDegrees;
      _hasCameraBearing = true;
    }
    unawaited(_easeCameraToCurrent(durationMs: 500, preserveZoom: false));
  }

  /// Frames all stops, the active route, and the Traveler's current position.
  Future<void> fitAll() async {
    _isFollowing = false;
    final map = _map;
    if (!mounted || map == null) return;

    final fitPoints = <Point>[
      for (final item in widget.items)
        _point(
          NavigationCoordinate(
            latitude: item.latitude,
            longitude: item.longitude,
          ),
        ),
    ];
    final currentFrame = _controller.sample(_now);
    if (currentFrame != null) {
      fitPoints.add(_point(currentFrame.coordinate));
    }
    final routePoints = widget.route?.geometry;
    if (routePoints != null && routePoints.length >= 2) {
      final step = (routePoints.length / 12).ceil().clamp(
        1,
        routePoints.length,
      );
      for (var i = 0; i < routePoints.length; i += step) {
        fitPoints.add(_point(routePoints[i]));
      }
      fitPoints.add(_point(routePoints.last));
    }
    if (fitPoints.isEmpty) return;

    try {
      if (fitPoints.length == 1) {
        await map.easeTo(
          CameraOptions(
            center: fitPoints.first,
            zoom: 14.5,
            bearing: 0,
            pitch: 0,
            padding: _mbxPadding(widget.cameraPadding),
          ),
          MapAnimationOptions(duration: 500),
        );
        return;
      }
      final pad = widget.cameraPadding;
      final camera = await map.cameraForCoordinatesPadding(
        fitPoints,
        CameraOptions(bearing: 0, pitch: 0),
        MbxEdgeInsets(
          top: pad.top + 16,
          left: math.max(pad.left, 48),
          bottom: pad.bottom + 16,
          right: math.max(pad.right, 48),
        ),
        15.5,
        null,
      );
      if (!mounted || _isFollowing) return;
      await map.easeTo(
        CameraOptions(
          center: camera.center,
          zoom: camera.zoom,
          bearing: 0,
          pitch: 0,
        ),
        MapAnimationOptions(duration: 500),
      );
    } catch (_) {
      // Ignore transient camera errors while the map is closing.
    }
  }

  void _releaseCamera() {
    if (!_isFollowing) return;
    _isFollowing = false;
  }

  Future<void> _easeCameraToCurrent({
    required int durationMs,
    required bool preserveZoom,
  }) async {
    final map = _map;
    final frame = _controller.sample(_now);
    if (!mounted || map == null || frame == null || !_isFollowing) return;
    _didLockInitialCamera = true;
    _renderedPadding = widget.cameraPadding;
    _cameraEaseUntil = _now + Duration(milliseconds: durationMs + 30);
    try {
      await map.easeTo(
        CameraOptions(
          center: _point(frame.coordinate),
          zoom: preserveZoom ? null : _followZoom,
          bearing: _hasCameraBearing ? _cameraBearing : frame.bearingDegrees,
          pitch: 0.0,
          padding: _mbxPadding(widget.cameraPadding),
        ),
        MapAnimationOptions(duration: durationMs),
      );
    } catch (_) {
      // Ignore transient camera errors while the map is closing.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MapWidget(
      key: const ValueKey('mapbox-navigation-map'),
      // Android: the default hybrid-composition SurfaceView ignores Flutter
      // clips and can paint over overlays; TextureView under TLHC composites
      // cleanly with Flutter's widget hierarchy.
      textureView: true,
      // The only switch to TLHC; re-check on Mapbox SDK upgrades.
      // ignore: experimental_member_use
      androidHostingMode: AndroidPlatformViewHostingMode.TLHC_HC,
      styleUri: MapboxStyles.MAPBOX_STREETS,
      viewport: _initialViewport,
      onMapCreated: _onMapCreated,
      onStyleLoadedListener: (_) {
        final map = _map;
        if (map != null) unawaited(_ensureStyleLayers(map));
      },
    );
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    _panSubscription = map.gestures.pan.gestureEvents.listen(
      (_) => _releaseCamera(),
    );
    try {
      // Hide the built-in Mapbox puck so only our single-clock custom puck renders.
      await map.location.updateSettings(
        LocationComponentSettings(enabled: false),
      );
      await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
      await map.compass.updateSettings(CompassSettings(enabled: false));
      if (!mounted) return;
      if (await map.isStyleLoaded()) {
        await _ensureStyleLayers(map);
      }
    } catch (_) {
      // The page may be leaving while the native map initializes.
    }
  }

  Future<void> _ensureStyleLayers(MapboxMap map) async {
    if (_styleSetupStarted || !mounted) return;
    _styleSetupStarted = true;
    try {
      // Eliminate Mapbox's default 300 ms style transition so puck location,
      // bearing, and line-trim-offset lock to the exact same rendered frame.
      await map.setStyleTransition(
        TransitionOptions(
          duration: 0,
          delay: 0,
          enablePlacementTransitions: false,
        ),
      );

      final initialGeoJson = navigationRouteGeoJson(widget.route);
      await map.addSource(
        GeoJsonSource(
          id: _routeSourceId,
          data: initialGeoJson,
          lineMetrics: true,
        ),
      );

      // Add layers bottom -> top: white casing, Coastal Teal fill, stop pins &
      // labels, then the custom directional puck on top.
      final casingLayer = LineLayer(
        id: _routeCasingLayerId,
        sourceId: _routeSourceId,
        lineColor: Colors.white.toARGB32(),
        lineWidth: 10.0,
        lineOpacity: 0.96,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineTrimOffset: const [0.0, 0.0],
      );
      await map.addLayer(casingLayer);

      final fillLayer = LineLayer(
        id: _routeFillLayerId,
        sourceId: _routeSourceId,
        lineColor: CoastalPalette.light.primary.toARGB32(),
        lineWidth: 6.5,
        lineOpacity: 0.96,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineTrimOffset: const [0.0, 0.0],
      );
      await map.addLayer(fillLayer);

      // Stop pins & labels sit above the route line.
      final pinLayer = await map.annotations.createPointAnnotationManager();
      await pinLayer.setIconAllowOverlap(true);
      final labelLayer = await map.annotations.createPointAnnotationManager();

      // Custom directional puck sits above both route line and stop markers.
      final shadowImg = await _renderPuckShadowImage();
      final arrowImg = await _renderPuckArrowImage();
      if (!mounted) return;
      await map.addImage(_puckShadowImageId, 2.0, shadowImg);
      await map.addImage(_puckArrowImageId, 2.0, arrowImg);

      final puckLayer = LocationIndicatorLayer(
        id: _puckLayerId,
        shadowImage: _puckShadowImageId,
        shadowImageSize: 1.0,
        bearingImage: _puckArrowImageId,
        bearingImageSize: 1.0,
        location: const [0.0, 0.0, 0.0],
        bearing: 0.0,
        perspectiveCompensation: 0.0,
        visibility: Visibility.NONE,
      );
      await map.addLayer(puckLayer);

      if (!mounted) return;
      _pinLayer = pinLayer;
      _labelLayer = labelLayer;
      _appliedRoute = widget.route;
      _styleReady = true;

      _scheduleMarkersSync();
      // In case route changed while style layers were initializing.
      if (_appliedRoute != widget.route) {
        _scheduleRouteSourceSync();
      }
      _ensureTickerRunning();
    } catch (_) {
      _styleSetupStarted = false;
    }
  }

  void _scheduleRouteSourceSync() {
    if (!_styleReady || _map == null) return;
    _styleQueue = _styleQueue.then((_) => _syncRouteSource()).catchError((
      Object _,
    ) {
      // Next update will retry.
    });
  }

  Future<void> _syncRouteSource() async {
    final map = _map;
    if (!mounted || !_styleReady || map == null) return;
    final route = widget.route;
    if (route == _appliedRoute) return;
    _appliedRoute = route;
    final frame = _controller.sample(_now);
    final trim = (route != null && frame != null) ? frame.trimFraction : 0.0;
    await map.setStyleSourceProperty(
      _routeSourceId,
      'data',
      navigationRouteGeoJson(route),
    );
    await Future.wait([
      map.setStyleLayerProperty(_routeCasingLayerId, 'line-trim-offset', [
        0.0,
        trim,
      ]),
      map.setStyleLayerProperty(_routeFillLayerId, 'line-trim-offset', [
        0.0,
        trim,
      ]),
    ]);
    _lastAppliedTrim = trim;
  }

  void _scheduleMarkersSync() {
    if (!_styleReady || _map == null) return;
    _styleQueue = _styleQueue.then((_) => _syncMarkers()).catchError((
      Object _,
    ) {
      // Next update will retry.
    });
  }

  Future<void> _syncMarkers() async {
    final pinLayer = _pinLayer;
    final labelLayer = _labelLayer;
    if (!mounted || pinLayer == null || labelLayer == null) return;

    await pinLayer.deleteAll();
    await labelLayer.deleteAll();
    final markers = navigationMapMarkers(widget.items, widget.targetItemId);
    if (markers.isEmpty) return;

    final pinOptions = <PointAnnotationOptions>[];
    for (final marker in markers) {
      final badge = marker.badge;
      if (badge == null) continue;
      final cacheKey =
          '$badge|${marker.color.toARGB32()}|${marker.highlighted}';
      final bytes =
          _pinImageCache[cacheKey] ??
          (_pinImageCache[cacheKey] = await renderTripMapPinBitmap(
            badge: badge,
            color: marker.color,
            highlighted: marker.highlighted,
          ));
      if (!mounted) return;
      pinOptions.add(
        PointAnnotationOptions(
          geometry: _point(marker.coordinate),
          image: bytes,
          iconSize: 0.5,
          iconAnchor: IconAnchor.CENTER,
          symbolSortKey: marker.highlighted ? 10.0 : 1.0,
          customData: {'markerId': marker.id},
        ),
      );
    }
    if (pinOptions.isNotEmpty) {
      await pinLayer.createMulti(pinOptions);
    }

    final labeled = markers
        .where((m) => m.showLabel && m.label.isNotEmpty)
        .toList(growable: false);
    if (labeled.isNotEmpty) {
      final labelRows = <String, int>{};
      await labelLayer.createMulti([
        for (final marker in labeled)
          PointAnnotationOptions(
            geometry: _point(marker.coordinate),
            textField: marker.label,
            textSize: 12,
            textOffset: [
              0,
              1.85 +
                  1.3 *
                      (labelRows.update(
                            '${marker.coordinate.latitude},'
                            '${marker.coordinate.longitude}',
                            (row) => row + 1,
                            ifAbsent: () => 1,
                          ) -
                          1),
            ],
            textColor: AppColors.ink.toARGB32(),
            textHaloColor: Colors.white.toARGB32(),
            textHaloWidth: 1.8,
          ),
      ]);
    }
  }

  void _ensureTickerRunning() {
    if (!mounted || !_styleReady) return;
    if (_controller.sample(_now) == null) return;
    _lastTickTime = _now;
    if (!_ticker.isActive) {
      _ticker.start();
    }
    // Also flush immediately so the very first fix renders without waiting a tick.
    _dispatchCurrentFrame(_now);
  }

  void _onTick(Duration _) {
    if (!mounted || !_styleReady) {
      _ticker.stop();
      return;
    }
    final now = _now;
    _dispatchCurrentFrame(now);
  }

  void _dispatchCurrentFrame(Duration now) {
    final frame = _controller.sample(now);
    if (frame == null) {
      if (_ticker.isActive) _ticker.stop();
      return;
    }

    final dtSec = ((now - _lastTickTime).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _lastTickTime = now;
    if (!_hasCameraBearing) {
      _cameraBearing = frame.bearingDegrees;
      _hasCameraBearing = true;
    } else if (dtSec > 0) {
      final alpha = 1.0 - math.exp(-dtSec * _cameraBearingSmoothingRate);
      _cameraBearing = lerpBearingDegrees(
        _cameraBearing,
        frame.bearingDegrees,
        alpha,
      );
    }

    if (dtSec > 0 && _renderedPadding != widget.cameraPadding) {
      final padAlpha = 1.0 - math.exp(-dtSec * _cameraPaddingSmoothingRate);
      _renderedPadding =
          EdgeInsets.lerp(_renderedPadding, widget.cameraPadding, padAlpha) ??
          widget.cameraPadding;
      if (_paddingDelta(_renderedPadding, widget.cameraPadding) < 0.5) {
        _renderedPadding = widget.cameraPadding;
      }
    }

    if (_frameInFlight) {
      _needsAnotherFlush = true;
    } else {
      unawaited(_flushFrame(frame, _cameraBearing, now));
    }

    final bearingDelta =
        ((frame.bearingDegrees - _cameraBearing + 540) % 360 - 180).abs();
    final paddingSettled =
        _paddingDelta(_renderedPadding, widget.cameraPadding) < 0.5;
    final cameraSettled =
        !_isFollowing ||
        (bearingDelta < 0.3 && paddingSettled && now >= _cameraEaseUntil);
    if (!_controller.isAnimating(now) &&
        cameraSettled &&
        !_needsAnotherFlush &&
        _ticker.isActive) {
      _ticker.stop();
    }
  }

  Future<void> _flushFrame(
    NavigationPuckFrame frame,
    double cameraBearing,
    Duration now,
  ) async {
    final map = _map;
    if (!mounted || !_styleReady || map == null) return;
    _frameInFlight = true;
    try {
      final ops = <Future<void>>[];

      if (widget.route != null &&
          (_lastAppliedTrim == null ||
              (frame.trimFraction - _lastAppliedTrim!).abs() > 1e-6)) {
        final offset = [0.0, frame.trimFraction];
        ops
          ..add(
            map.setStyleLayerProperty(
              _routeCasingLayerId,
              'line-trim-offset',
              offset,
            ),
          )
          ..add(
            map.setStyleLayerProperty(
              _routeFillLayerId,
              'line-trim-offset',
              offset,
            ),
          );
        _lastAppliedTrim = frame.trimFraction;
      }

      ops
        ..add(
          map.setStyleLayerProperty(_puckLayerId, 'location', [
            frame.coordinate.latitude,
            frame.coordinate.longitude,
            0.0,
          ]),
        )
        ..add(
          map.setStyleLayerProperty(
            _puckLayerId,
            'bearing',
            frame.bearingDegrees,
          ),
        );

      if (!_puckVisible) {
        _puckVisible = true;
        ops.add(
          map.setStyleLayerProperty(_puckLayerId, 'visibility', 'visible'),
        );
      }

      if (_isFollowing && now >= _cameraEaseUntil) {
        if (!_didLockInitialCamera) {
          _didLockInitialCamera = true;
          _renderedPadding = widget.cameraPadding;
          _cameraEaseUntil = now + const Duration(milliseconds: 520);
          ops.add(
            map.easeTo(
              CameraOptions(
                center: _point(frame.coordinate),
                zoom: _followZoom,
                bearing: cameraBearing,
                pitch: 0.0,
                padding: _mbxPadding(_renderedPadding),
              ),
              MapAnimationOptions(duration: 500),
            ),
          );
        } else {
          ops.add(
            map.setCamera(
              CameraOptions(
                center: _point(frame.coordinate),
                bearing: cameraBearing,
                pitch: 0.0,
                padding: _mbxPadding(_renderedPadding),
              ),
            ),
          );
        }
      }

      await Future.wait(ops);
    } catch (_) {
      // Ignore transient platform channel errors if the map is disposing.
    } finally {
      _frameInFlight = false;
      if (_needsAnotherFlush && mounted) {
        _needsAnotherFlush = false;
        _ensureTickerRunning();
      }
    }
  }

  NavigationCoordinate? _initialFocus() {
    NavigationSessionItem? focus;
    for (final item in widget.items) {
      if (item.itemId == widget.targetItemId) focus = item;
    }
    focus ??= widget.items.isEmpty ? null : widget.items.first;
    return focus == null
        ? null
        : NavigationCoordinate(
            latitude: focus.latitude,
            longitude: focus.longitude,
          );
  }

  static double _paddingDelta(EdgeInsets a, EdgeInsets b) => math.max(
    math.max((a.top - b.top).abs(), (a.bottom - b.bottom).abs()),
    math.max((a.left - b.left).abs(), (a.right - b.right).abs()),
  );

  static MbxEdgeInsets _mbxPadding(EdgeInsets padding) => MbxEdgeInsets(
    top: padding.top,
    left: padding.left,
    bottom: padding.bottom,
    right: padding.right,
  );

  static Point _point(NavigationCoordinate coordinate) =>
      Point(coordinates: Position(coordinate.longitude, coordinate.latitude));

  /// Soft Coastal Teal outer halo + subtle elevation shadow under the puck.
  static Future<StyleImage> _renderPuckShadowImage() async {
    const size = 96;
    const center = Offset(size / 2, size / 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    canvas
      ..drawCircle(
        center,
        42,
        Paint()..color = CoastalPalette.light.primary.withValues(alpha: 0.16),
      )
      ..drawCircle(
        center.translate(0, 2),
        29,
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );

    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    try {
      return await StyleImage.fromImage(image);
    } finally {
      image.dispose();
    }
  }

  /// Crisp white circular badge with directional navigation dart pointing north
  /// (`0°`), rotated dynamically by `LocationIndicatorLayer.bearing`.
  static Future<StyleImage> _renderPuckArrowImage() async {
    const size = 96;
    const center = Offset(size / 2, size / 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Solid crisp white disc so the puck stands out cleanly over the teal route.
    canvas
      ..drawCircle(center, 27, Paint()..color = Colors.white)
      ..drawCircle(
        center,
        27,
        Paint()
          ..color = const Color(0x22174B4A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

    // Sleek Google-Maps-style navigation chevron dart pointing straight up
    // (long nose, narrow wings, deep rear notch so orientation stays obvious
    // at every turn angle).
    final dart = Path()
      ..moveTo(center.dx, center.dy - 19.5)
      ..lineTo(center.dx + 11.5, center.dy + 13.5)
      ..lineTo(center.dx, center.dy + 4.5)
      ..lineTo(center.dx - 11.5, center.dy + 13.5)
      ..close();
    canvas.drawPath(
      dart,
      Paint()
        ..color = CoastalPalette.light.primary
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    try {
      return await StyleImage.fromImage(image);
    } finally {
      image.dispose();
    }
  }
}

/// Coastal Heritage navigation stop markers: numbered pins with emerald check
/// for reached stops and a highlighted deep-teal pin for the active target.
List<TripMapMarker> navigationMapMarkers(
  List<NavigationSessionItem> items,
  int? targetItemId,
) => [
  for (final item in items)
    TripMapMarker(
      id: item.itemId,
      coordinate: NavigationCoordinate(
        latitude: item.latitude,
        longitude: item.longitude,
      ),
      label: '${item.displayNumber}. ${item.poiName}',
      badge: item.isReached ? '✓' : '${item.displayNumber}',
      highlighted: item.itemId == targetItemId,
      radius: item.itemId == targetItemId ? 12 : 9,
      color: item.itemId == targetItemId
          ? CoastalPalette.light.primary
          : switch (item.status) {
              NavigationItemStatus.reached => CoastalPalette.light.success,
              NavigationItemStatus.skipped => const Color(0xFFD97706),
              NavigationItemStatus.pending => CoastalPalette.light.secondary,
            },
    ),
];
