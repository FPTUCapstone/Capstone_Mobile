import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';

/// A single point sampled along a route polyline together with the matching
/// compass heading and Web Mercator `line-trim-offset` fraction.
final class RoutePathSample extends Equatable {
  const RoutePathSample({
    required this.coordinate,
    required this.bearingDegrees,
    required this.trimFraction,
    required this.alongMeters,
  });

  final NavigationCoordinate coordinate;
  final double bearingDegrees;
  final double trimFraction;
  final double alongMeters;

  @override
  List<Object?> get props => [
    coordinate,
    bearingDegrees,
    trimFraction,
    alongMeters,
  ];
}

final class RoutePathProjection extends Equatable {
  const RoutePathProjection({
    required this.alongMeters,
    required this.distanceFromRouteMeters,
    required this.sample,
  });

  final double alongMeters;
  final double distanceFromRouteMeters;
  final RoutePathSample sample;

  @override
  List<Object?> get props => [alongMeters, distanceFromRouteMeters, sample];
}

/// Precomputed cumulative distances along a [NavigationRoute] polyline, both in
/// real meters (for motion pacing) and Web Mercator units (matching Mapbox
/// `GeoJsonSource(lineMetrics: true)` `line-trim-offset`).
final class RoutePathMetric {
  RoutePathMetric(List<NavigationCoordinate> points)
    : points = List<NavigationCoordinate>.unmodifiable(points) {
    final n = this.points.length;
    _cumulativeMeters = List<double>.filled(n, 0);
    _cumulativeMercator = List<double>.filled(n, 0);
    for (var i = 1; i < n; i++) {
      final prev = this.points[i - 1];
      final curr = this.points[i];
      _cumulativeMeters[i] =
          _cumulativeMeters[i - 1] + distanceMeters(prev, curr);
      _cumulativeMercator[i] =
          _cumulativeMercator[i - 1] + _mercatorDistance(prev, curr);
    }
  }

  static const _bearingLookAheadMeters = 8.0;

  final List<NavigationCoordinate> points;
  late final List<double> _cumulativeMeters;
  late final List<double> _cumulativeMercator;

  double get totalMeters =>
      _cumulativeMeters.isEmpty ? 0.0 : _cumulativeMeters.last;

  double get _totalMercator =>
      _cumulativeMercator.isEmpty ? 0.0 : _cumulativeMercator.last;

  bool get isValid =>
      points.length >= 2 && totalMeters > 0 && _totalMercator > 0;

  /// Projects [point] onto the polyline. When [nearMeters] is given, segments
  /// overlapping `[nearMeters - localWindowBehindMeters, nearMeters +
  /// localWindowAheadMeters]` are preferred if their cross-track distance is
  /// within [localPreferenceMarginMeters] of the global best, avoiding jumps
  /// onto crossing or return legs.
  RoutePathProjection project(
    NavigationCoordinate point, {
    double? nearMeters,
    double localWindowBehindMeters = 30.0,
    double localWindowAheadMeters = 120.0,
    double localPreferenceMarginMeters = 15.0,
  }) {
    if (!isValid) {
      final fallback = points.isEmpty ? point : points.first;
      return RoutePathProjection(
        alongMeters: 0,
        distanceFromRouteMeters: distanceMeters(point, fallback),
        sample: RoutePathSample(
          coordinate: fallback,
          bearingDegrees: 0,
          trimFraction: 0,
          alongMeters: 0,
        ),
      );
    }

    var globalDistance = double.infinity;
    var globalAlong = 0.0;

    var localDistance = double.infinity;
    var localAlong = 0.0;
    final windowMin = nearMeters == null
        ? null
        : nearMeters - localWindowBehindMeters;
    final windowMax = nearMeters == null
        ? null
        : nearMeters + localWindowAheadMeters;

    for (var i = 0; i < points.length - 1; i++) {
      final projection = projectOntoSegment(point, points[i], points[i + 1]);
      final segStart = _cumulativeMeters[i];
      final segEnd = _cumulativeMeters[i + 1];
      final along = segStart + projection.fraction * (segEnd - segStart);

      if (projection.distanceMeters < globalDistance) {
        globalDistance = projection.distanceMeters;
        globalAlong = along;
      }

      if (windowMin != null &&
          windowMax != null &&
          segEnd >= windowMin &&
          segStart <= windowMax &&
          projection.distanceMeters < localDistance) {
        localDistance = projection.distanceMeters;
        localAlong = along;
      }
    }

    final useLocal =
        localDistance.isFinite &&
        localDistance <= globalDistance + localPreferenceMarginMeters;
    final bestAlong = useLocal ? localAlong : globalAlong;
    final bestDistance = useLocal ? localDistance : globalDistance;

    return RoutePathProjection(
      alongMeters: bestAlong,
      distanceFromRouteMeters: bestDistance,
      sample: sampleAt(bestAlong),
    );
  }

  /// Samples coordinate, smooth compass bearing, and Web Mercator
  /// `trimFraction` at [alongMeters] strictly along the polyline.
  RoutePathSample sampleAt(double alongMeters) {
    if (!isValid) {
      final fallback = points.isEmpty
          ? const NavigationCoordinate(latitude: 0, longitude: 0)
          : points.first;
      return RoutePathSample(
        coordinate: fallback,
        bearingDegrees: 0,
        trimFraction: 0,
        alongMeters: 0,
      );
    }

    final clamped = alongMeters.clamp(0.0, totalMeters);
    final (:segment, :localT, :coordinate) = _locate(clamped);

    final mercatorSeg =
        _cumulativeMercator[segment + 1] - _cumulativeMercator[segment];
    final mercatorAlong = _cumulativeMercator[segment] + localT * mercatorSeg;
    final trimFraction = (mercatorAlong / _totalMercator).clamp(0.0, 1.0);

    final double heading;
    if (clamped + _bearingLookAheadMeters <= totalMeters) {
      final ahead = _locate(clamped + _bearingLookAheadMeters).coordinate;
      heading = ahead == coordinate
          ? bearingDegrees(points[segment], points[segment + 1])
          : bearingDegrees(coordinate, ahead);
    } else {
      final back = _locate(
        math.max(0.0, totalMeters - _bearingLookAheadMeters),
      ).coordinate;
      heading = back == points.last
          ? bearingDegrees(points[segment], points[segment + 1])
          : bearingDegrees(back, points.last);
    }

    return RoutePathSample(
      coordinate: coordinate,
      bearingDegrees: heading,
      trimFraction: trimFraction,
      alongMeters: clamped,
    );
  }

  ({int segment, double localT, NavigationCoordinate coordinate}) _locate(
    double clampedMeters,
  ) {
    var low = 0;
    var high = points.length - 2;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (_cumulativeMeters[mid] <= clampedMeters) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    final i = low;
    final segStart = _cumulativeMeters[i];
    final segLen = _cumulativeMeters[i + 1] - segStart;
    final localT = segLen <= 0
        ? 0.0
        : ((clampedMeters - segStart) / segLen).clamp(0.0, 1.0);
    final a = points[i];
    final b = points[i + 1];
    return (
      segment: i,
      localT: localT,
      coordinate: NavigationCoordinate(
        latitude: a.latitude + (b.latitude - a.latitude) * localT,
        longitude: a.longitude + (b.longitude - a.longitude) * localT,
      ),
    );
  }

  static double _mercatorDistance(
    NavigationCoordinate a,
    NavigationCoordinate b,
  ) {
    final dx = _mercatorX(b.longitude) - _mercatorX(a.longitude);
    final dy = _mercatorY(b.latitude) - _mercatorY(a.latitude);
    return math.sqrt(dx * dx + dy * dy);
  }

  static double _mercatorX(double lng) => (lng + 180.0) / 360.0;

  static double _mercatorY(double lat) {
    final clamped = lat.clamp(-85.05112878, 85.05112878);
    final rad = clamped * math.pi / 180.0;
    return (1.0 - math.log(math.tan(rad) + 1.0 / math.cos(rad)) / math.pi) /
        2.0;
  }
}
