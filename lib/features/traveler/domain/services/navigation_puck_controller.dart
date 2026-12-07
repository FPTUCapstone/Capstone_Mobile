import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/route_path_metric.dart';

/// Synchronized puck and route-trim frame emitted from a single animation clock.
final class NavigationPuckFrame extends Equatable {
  const NavigationPuckFrame({
    required this.coordinate,
    required this.bearingDegrees,
    required this.trimFraction,
    required this.isSnappedToRoute,
  });

  final NavigationCoordinate coordinate;
  final double bearingDegrees;

  /// Fraction `[0.0, 1.0]` of the active route to hide from the origin.
  final double trimFraction;
  final bool isSnappedToRoute;

  @override
  List<Object?> get props => [
    coordinate,
    bearingDegrees,
    trimFraction,
    isSnappedToRoute,
  ];
}

enum _MotionKind { alongRoute, rawCoordinate, snapIn }

/// Pure motion engine that drives both the custom navigation puck and the
/// Mapbox `line-trim-offset` from a single monotonic clock.
///
/// While on-route, position, heading, and `trimFraction` all derive from one
/// `alongMeters` value interpolated linearly along the polyline so the puck
/// and line head stay locked together even through sharp corners. When truly
/// off-route (or while no route is loaded), the puck smoothly detaches to raw
/// GPS with heading inferred from consecutive fixes.
final class NavigationPuckController {
  NavigationPuckController({
    this.snapEnterMeters = 18.0,
    this.snapExitMeters = 25.0,
    this.maxAccuracyAllowanceMeters = 30.0,
    this.backwardJitterToleranceMeters = 15.0,
    this.minBearingMoveMeters = 2.0,
    this.minAnimationDuration = const Duration(milliseconds: 900),
    this.maxAnimationDuration = const Duration(milliseconds: 2500),
    this.defaultAnimationDuration = const Duration(milliseconds: 1350),
    this.modeTransitionDuration = const Duration(milliseconds: 280),
  });

  static const _intervalCushionFactor = 1.22;
  static const _minMeasuredIntervalMs = 200;
  static const _maxMeasuredIntervalMs = 4000;
  static const _instantSnapDistanceMeters = 2.0;

  final double snapEnterMeters;
  final double snapExitMeters;
  final double maxAccuracyAllowanceMeters;
  final double backwardJitterToleranceMeters;
  final double minBearingMoveMeters;
  final Duration minAnimationDuration;
  final Duration maxAnimationDuration;
  final Duration defaultAnimationDuration;
  final Duration modeTransitionDuration;

  NavigationRoute? _route;
  RoutePathMetric? _path;
  NavigationPosition? _lastPosition;
  bool _lastIsOffRoute = false;
  Duration? _lastFixTime;
  double? _smoothedIntervalMs;

  bool _hasPosition = false;
  bool _isSnapped = false;
  double? _currentAlongMeters;
  double _lastTrimFraction = 0.0;
  double _lastBearingDegrees = 0.0;
  NavigationCoordinate? _lastRawBearingOrigin;

  _MotionKind _motion = _MotionKind.rawCoordinate;
  Duration _animStartTime = Duration.zero;
  Duration _animDuration = Duration.zero;
  double _startAlong = 0.0;
  double _targetAlong = 0.0;
  NavigationCoordinate _startCoord = const NavigationCoordinate(
    latitude: 0,
    longitude: 0,
  );
  NavigationCoordinate _targetCoord = const NavigationCoordinate(
    latitude: 0,
    longitude: 0,
  );
  double _startBearing = 0.0;
  double _targetBearing = 0.0;

  /// Whether the animation clock still has motion left to render at [now].
  bool isAnimating(Duration now) =>
      _hasPosition &&
      _animDuration > Duration.zero &&
      now - _animStartTime < _animDuration;

  /// Replaces the active route (e.g. initial load, next stop, reroute, or
  /// cleared when arriving/exploring).
  void setRoute(
    NavigationRoute? route, {
    required Duration now,
    bool? isOffRoute,
  }) {
    if (route == _route) return;

    final effectiveOffRoute = isOffRoute ?? _lastIsOffRoute;
    final current = sample(now);
    _route = route;
    _path = (route != null && route.geometry.length >= 2)
        ? RoutePathMetric(route.geometry)
        : null;
    _lastIsOffRoute = effectiveOffRoute;
    _currentAlongMeters = null;
    _lastTrimFraction = 0.0;

    final lastPos = _lastPosition;
    if (lastPos == null) {
      _isSnapped = false;
      _animDuration = Duration.zero;
      return;
    }

    final path = _path;
    if (path != null && path.isValid && !effectiveOffRoute) {
      final proj = path.project(lastPos.coordinate);
      final allowance = _accuracyAllowance(lastPos.accuracyMeters);
      if (proj.distanceFromRouteMeters <= snapEnterMeters + allowance) {
        _isSnapped = true;
        _currentAlongMeters = proj.alongMeters;
        _lastTrimFraction = proj.sample.trimFraction;
        _lastBearingDegrees = proj.sample.bearingDegrees;
        if (current == null ||
            distanceMeters(current.coordinate, proj.sample.coordinate) <=
                _instantSnapDistanceMeters) {
          _motion = _MotionKind.alongRoute;
          _startAlong = proj.alongMeters;
          _targetAlong = proj.alongMeters;
          _animStartTime = now;
          _animDuration = Duration.zero;
        } else {
          _motion = _MotionKind.snapIn;
          _startCoord = current.coordinate;
          _targetCoord = proj.sample.coordinate;
          _startBearing = current.bearingDegrees;
          _targetBearing = proj.sample.bearingDegrees;
          _targetAlong = proj.alongMeters;
          _animStartTime = now;
          _animDuration = modeTransitionDuration;
        }
        return;
      }
    }

    // Route cleared, invalid, or still off-route: keep raw GPS puck visible.
    _isSnapped = false;
    _motion = _MotionKind.rawCoordinate;
    _targetCoord = lastPos.coordinate;
    _targetBearing = _lastBearingDegrees;
    _animStartTime = now;
    if (current == null ||
        distanceMeters(current.coordinate, lastPos.coordinate) <=
            _instantSnapDistanceMeters) {
      _startCoord = lastPos.coordinate;
      _startBearing = _lastBearingDegrees;
      _animDuration = Duration.zero;
    } else {
      _startCoord = current.coordinate;
      _startBearing = current.bearingDegrees;
      _animDuration = modeTransitionDuration;
    }
  }

  /// Feeds a new GPS fix at monotonic time [now].
  void onPosition(
    NavigationPosition position, {
    required Duration now,
    required bool isOffRoute,
  }) {
    final current = sample(now);
    _recordFixCadence(now);

    double? derivedRawBearing;
    if (_lastRawBearingOrigin == null) {
      _lastRawBearingOrigin = position.coordinate;
    } else if (distanceMeters(_lastRawBearingOrigin!, position.coordinate) >=
        minBearingMoveMeters) {
      derivedRawBearing = bearingDegrees(
        _lastRawBearingOrigin!,
        position.coordinate,
      );
      _lastRawBearingOrigin = position.coordinate;
    }

    _lastPosition = position;
    _lastIsOffRoute = isOffRoute;
    _hasPosition = true;

    final path = _path;
    final allowance = _accuracyAllowance(position.accuracyMeters);
    RoutePathProjection? projection;
    var nextSnapped = false;
    if (path != null && path.isValid && !isOffRoute) {
      projection = path.project(
        position.coordinate,
        nearMeters: _currentAlongMeters,
      );
      final threshold =
          (_isSnapped ? snapExitMeters : snapEnterMeters) + allowance;
      nextSnapped = projection.distanceFromRouteMeters <= threshold;
    }

    // First GPS fix ever: place immediately without gliding from origin (0, 0).
    if (current == null) {
      _animStartTime = now;
      _animDuration = Duration.zero;
      if (nextSnapped && projection != null) {
        _isSnapped = true;
        _motion = _MotionKind.alongRoute;
        _startAlong = projection.alongMeters;
        _targetAlong = projection.alongMeters;
        _currentAlongMeters = projection.alongMeters;
        _lastTrimFraction = projection.sample.trimFraction;
        _lastBearingDegrees = projection.sample.bearingDegrees;
      } else {
        _isSnapped = false;
        _motion = _MotionKind.rawCoordinate;
        _startCoord = position.coordinate;
        _targetCoord = position.coordinate;
        _startBearing = _lastBearingDegrees;
        _targetBearing = _lastBearingDegrees;
        _lastTrimFraction = 0.0;
      }
      return;
    }

    if (_isSnapped && nextSnapped && projection != null) {
      final liveAlong = _currentAlongMeters ?? projection.alongMeters;
      final delta = projection.alongMeters - liveAlong;
      if (delta < 0 && -delta < backwardJitterToleranceMeters) {
        // Ignore small backward GPS jitter so puck & trimmed line never jump back.
        return;
      }

      _motion = _MotionKind.alongRoute;
      _startAlong = liveAlong;
      _targetAlong = projection.alongMeters;
      _animStartTime = now;
      _animDuration = (_targetAlong - _startAlong).abs() < 0.05
          ? Duration.zero
          : _currentAnimationDuration();
      return;
    }

    if (!_isSnapped && nextSnapped && projection != null) {
      _isSnapped = true;
      _currentAlongMeters = projection.alongMeters;
      _lastTrimFraction = projection.sample.trimFraction;
      _lastBearingDegrees = projection.sample.bearingDegrees;
      _animStartTime = now;
      if (distanceMeters(current.coordinate, projection.sample.coordinate) <=
          _instantSnapDistanceMeters) {
        _motion = _MotionKind.alongRoute;
        _startAlong = projection.alongMeters;
        _targetAlong = projection.alongMeters;
        _animDuration = Duration.zero;
      } else {
        _motion = _MotionKind.snapIn;
        _startCoord = current.coordinate;
        _targetCoord = projection.sample.coordinate;
        _startBearing = current.bearingDegrees;
        _targetBearing = projection.sample.bearingDegrees;
        _targetAlong = projection.alongMeters;
        _animDuration = modeTransitionDuration;
      }
      return;
    }

    // Detached from route (or no route): glide to raw GPS and keep last trim.
    final wasSnapped = _isSnapped;
    _isSnapped = false;
    _lastTrimFraction = path != null && path.isValid
        ? current.trimFraction
        : 0.0;
    final nextBearing = derivedRawBearing ?? _lastBearingDegrees;
    _lastBearingDegrees = nextBearing;
    _motion = _MotionKind.rawCoordinate;
    _startCoord = current.coordinate;
    _targetCoord = position.coordinate;
    _startBearing = current.bearingDegrees;
    _targetBearing = nextBearing;
    _animStartTime = now;
    _animDuration = distanceMeters(_startCoord, _targetCoord) < 0.05
        ? Duration.zero
        : (wasSnapped ? modeTransitionDuration : _currentAnimationDuration());
  }

  /// Evaluates the synchronized puck and route-trim state at monotonic [now].
  NavigationPuckFrame? sample(Duration now) {
    if (!_hasPosition) return null;

    final t = _progress(now);
    switch (_motion) {
      case _MotionKind.alongRoute:
        final path = _path;
        if (path == null || !path.isValid) {
          return NavigationPuckFrame(
            coordinate: _targetCoord,
            bearingDegrees: _lastBearingDegrees,
            trimFraction: 0.0,
            isSnappedToRoute: false,
          );
        }
        final along = _startAlong + (_targetAlong - _startAlong) * t;
        final s = path.sampleAt(along);
        _currentAlongMeters = along;
        _lastTrimFraction = s.trimFraction;
        _lastBearingDegrees = s.bearingDegrees;
        return NavigationPuckFrame(
          coordinate: s.coordinate,
          bearingDegrees: s.bearingDegrees,
          trimFraction: s.trimFraction,
          isSnappedToRoute: true,
        );

      case _MotionKind.snapIn:
        final coord = _lerpCoordinate(_startCoord, _targetCoord, t);
        final heading = lerpBearingDegrees(_startBearing, _targetBearing, t);
        _lastBearingDegrees = heading;
        return NavigationPuckFrame(
          coordinate: coord,
          bearingDegrees: heading,
          trimFraction: _lastTrimFraction,
          isSnappedToRoute: true,
        );

      case _MotionKind.rawCoordinate:
        final coord = _lerpCoordinate(_startCoord, _targetCoord, t);
        final heading = lerpBearingDegrees(_startBearing, _targetBearing, t);
        _lastBearingDegrees = heading;
        return NavigationPuckFrame(
          coordinate: coord,
          bearingDegrees: heading,
          trimFraction: _lastTrimFraction,
          isSnappedToRoute: false,
        );
    }
  }

  double _progress(Duration now) {
    if (_animDuration <= Duration.zero) return 1.0;
    final elapsedUs = (now - _animStartTime).inMicroseconds;
    if (elapsedUs <= 0) return 0.0;
    final totalUs = _animDuration.inMicroseconds;
    if (elapsedUs >= totalUs) return 1.0;
    return elapsedUs / totalUs;
  }

  double _accuracyAllowance(double? accuracyMeters) {
    if (accuracyMeters == null || accuracyMeters <= 0) return 0.0;
    return math.min(accuracyMeters, maxAccuracyAllowanceMeters);
  }

  void _recordFixCadence(Duration now) {
    final prev = _lastFixTime;
    _lastFixTime = now;
    if (prev == null) return;
    final measuredMs = (now - prev).inMilliseconds;
    if (measuredMs < _minMeasuredIntervalMs ||
        measuredMs > _maxMeasuredIntervalMs) {
      return;
    }
    final smoothed = _smoothedIntervalMs;
    _smoothedIntervalMs = smoothed == null
        ? measuredMs.toDouble()
        : (0.65 * smoothed + 0.35 * measuredMs);
  }

  Duration _currentAnimationDuration() {
    final smoothed = _smoothedIntervalMs;
    if (smoothed == null) return defaultAnimationDuration;
    final ms = (smoothed * _intervalCushionFactor).round().clamp(
      minAnimationDuration.inMilliseconds,
      maxAnimationDuration.inMilliseconds,
    );
    return Duration(milliseconds: ms);
  }

  static NavigationCoordinate _lerpCoordinate(
    NavigationCoordinate a,
    NavigationCoordinate b,
    double t,
  ) => NavigationCoordinate(
    latitude: a.latitude + (b.latitude - a.latitude) * t,
    longitude: a.longitude + (b.longitude - a.longitude) * t,
  );
}
