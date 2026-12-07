import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_puck_controller.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/route_path_metric.dart';

const _origin = NavigationCoordinate(latitude: 16.0, longitude: 108.2);

NavigationCoordinate _offset({double northMeters = 0, double eastMeters = 0}) {
  // At lat 16 deg, cos(16 deg) ~= 0.9612617.
  const metersPerLatDeg = 111195.0;
  const metersPerLngDeg = 111195.0 * 0.9612616959383189;
  return NavigationCoordinate(
    latitude: _origin.latitude + northMeters / metersPerLatDeg,
    longitude: _origin.longitude + eastMeters / metersPerLngDeg,
  );
}

void main() {
  group('bearingDegrees and lerpBearingDegrees', () {
    test('computes cardinal compass bearings clockwise from north', () {
      expect(bearingDegrees(_origin, _offset(northMeters: 100)), closeTo(0, 1));
      expect(bearingDegrees(_origin, _offset(eastMeters: 100)), closeTo(90, 1));
      expect(
        bearingDegrees(_origin, _offset(northMeters: -100)),
        closeTo(180, 1),
      );
      expect(
        bearingDegrees(_origin, _offset(eastMeters: -100)),
        closeTo(270, 1),
      );
    });

    test('interpolates angles across the 350 -> 10 degree wrap via north', () {
      expect(lerpBearingDegrees(350, 10, 0.5), closeTo(0, 1e-6));
      expect(lerpBearingDegrees(10, 350, 0.5), closeTo(0, 1e-6));
      expect(lerpBearingDegrees(350, 10, 0.25), closeTo(355, 1e-6));
      expect(lerpBearingDegrees(350, 10, 0.75), closeTo(5, 1e-6));
    });
  });

  group('RoutePathMetric', () {
    // 100 m north, then 90 deg right turn 100 m east.
    final corner = _offset(northMeters: 100);
    final end = _offset(northMeters: 100, eastMeters: 100);
    final lRoute = [_origin, corner, end];

    test('samples along a 90 degree corner without cutting across it', () {
      final path = RoutePathMetric(lRoute);

      expect(path.totalMeters, closeTo(200, 1.5));

      final beforeCorner = path.sampleAt(50);
      expect(
        distanceMeters(beforeCorner.coordinate, _offset(northMeters: 50)),
        lessThan(1.0),
      );
      expect(beforeCorner.bearingDegrees, closeTo(0, 1.5));
      expect(beforeCorner.trimFraction, closeTo(0.25, 0.01));

      final atCorner = path.sampleAt(path.totalMeters / 2);
      expect(distanceMeters(atCorner.coordinate, corner), lessThan(1.0));
      expect(atCorner.trimFraction, closeTo(0.5, 0.01));

      final afterCorner = path.sampleAt(150);
      expect(
        distanceMeters(
          afterCorner.coordinate,
          _offset(northMeters: 100, eastMeters: 50),
        ),
        lessThan(1.0),
      );
      expect(afterCorner.bearingDegrees, closeTo(90, 1.5));
      expect(afterCorner.trimFraction, closeTo(0.75, 0.01));

      final atEnd = path.sampleAt(9999);
      expect(distanceMeters(atEnd.coordinate, end), lessThan(0.5));
      expect(atEnd.trimFraction, 1.0);
    });

    test('prefers the nearby leg on an overlapping out-and-back route', () {
      // Out 200 m north, then straight back 200 m south on the same road.
      final turn = _offset(northMeters: 200);
      final path = RoutePathMetric([_origin, turn, _origin]);

      final proj = path.project(_offset(northMeters: 40), nearMeters: 30);

      expect(proj.alongMeters, closeTo(40, 1.5));
      expect(proj.distanceFromRouteMeters, lessThan(1.0));
    });

    test('handles degenerate geometry safely without NaN', () {
      final empty = RoutePathMetric(const []);
      expect(empty.isValid, isFalse);

      final zeroLength = RoutePathMetric([_origin, _origin]);
      expect(zeroLength.isValid, isFalse);
      final sample = zeroLength.sampleAt(10);
      expect(sample.trimFraction, 0.0);
      expect(sample.coordinate, _origin);
    });
  });

  group('NavigationPuckController', () {
    final corner = _offset(northMeters: 100);
    final end = _offset(northMeters: 100, eastMeters: 100);
    final lRoute = NavigationRoute(
      geometry: [_origin, corner, end],
      distanceMeters: 200,
      durationSeconds: 40,
      steps: const [],
    );

    NavigationPosition fix(
      NavigationCoordinate coordinate,
      int milliseconds, {
      double? accuracyMeters = 0,
    }) => NavigationPosition(
      coordinate: coordinate,
      timestamp: DateTime.utc(
        2026,
        1,
        1,
      ).add(Duration(milliseconds: milliseconds)),
      accuracyMeters: accuracyMeters,
    );

    test(
      'shows puck at raw GPS without a route, derives bearing from fixes, and holds bearing when stationary',
      () {
        final controller = NavigationPuckController();
        expect(controller.sample(Duration.zero), isNull);

        controller.onPosition(
          fix(_origin, 0),
          now: Duration.zero,
          isOffRoute: false,
        );
        final first = controller.sample(Duration.zero)!;
        expect(first.coordinate, _origin);
        expect(first.isSnappedToRoute, isFalse);
        expect(first.trimFraction, 0.0);
        expect(first.bearingDegrees, 0.0);

        // Move 20 m east after 1 s -> bearing becomes ~90 deg.
        final east20 = _offset(eastMeters: 20);
        controller.onPosition(
          fix(east20, 1000),
          now: const Duration(milliseconds: 1000),
          isOffRoute: false,
        );
        final arrived = controller.sample(const Duration(milliseconds: 3000))!;
        expect(distanceMeters(arrived.coordinate, east20), lessThan(0.5));
        expect(arrived.bearingDegrees, closeTo(90, 2));
        expect(arrived.isSnappedToRoute, isFalse);

        // Tiny 0.5 m GPS jitter north while stationary -> keeps ~90 deg bearing.
        controller.onPosition(
          fix(_offset(northMeters: 0.5, eastMeters: 20), 2000),
          now: const Duration(milliseconds: 4000),
          isOffRoute: false,
        );
        final stationary = controller.sample(
          const Duration(milliseconds: 6000),
        )!;
        expect(stationary.bearingDegrees, closeTo(90, 2));
      },
    );

    test(
      'glides continuously around a 90 degree corner with puck and trimFraction locked together',
      () {
        final controller = NavigationPuckController();
        final metric = RoutePathMetric(lRoute.geometry);
        controller.setRoute(lRoute, now: Duration.zero);

        // Start mid-route at 80 m with 6 m lateral GPS noise: snaps immediately.
        controller.onPosition(
          fix(_offset(northMeters: 80, eastMeters: 6), 0),
          now: Duration.zero,
          isOffRoute: false,
        );
        final start = controller.sample(Duration.zero)!;
        expect(start.isSnappedToRoute, isTrue);
        expect(
          metric.project(start.coordinate).distanceFromRouteMeters,
          lessThan(0.5),
        );
        expect(
          start.trimFraction,
          closeTo(metric.sampleAt(80).trimFraction, 0.01),
        );

        // Fix 1 at 1500 ms: past the 100 m corner (20 m east along second leg -> 120 m along).
        controller.onPosition(
          fix(_offset(northMeters: 103, eastMeters: 20), 1500),
          now: const Duration(milliseconds: 1500),
          isOffRoute: false,
        );

        // Just before next 1500 ms fix arrives (elapsed 1450 ms): still moving, not stopped early.
        expect(
          controller.isAnimating(const Duration(milliseconds: 2950)),
          isTrue,
        );

        // Sample mid-glide (around the 100 m corner): stays on the polyline, never cuts corner!
        final mid = controller.sample(const Duration(milliseconds: 2340))!;
        expect(mid.isSnappedToRoute, isTrue);
        final projMid = metric.project(mid.coordinate);
        expect(projMid.distanceFromRouteMeters, lessThan(0.5));
        expect(mid.trimFraction, closeTo(projMid.sample.trimFraction, 1e-4));

        // Corner coordinate itself should be visited (distance to corner small at 50% of 80->120).
        expect(distanceMeters(mid.coordinate, corner), lessThan(4.0));

        // After animation completes with no further fix, stops cleanly at target.
        final endFrame = controller.sample(const Duration(milliseconds: 5000))!;
        expect(
          controller.isAnimating(const Duration(milliseconds: 5000)),
          isFalse,
        );
        expect(
          distanceMeters(
            endFrame.coordinate,
            _offset(northMeters: 100, eastMeters: 20),
          ),
          lessThan(1.0),
        );
      },
    );

    test(
      'suppresses small backward GPS jitter but allows genuine backtracking',
      () {
        final controller = NavigationPuckController();
        controller.setRoute(lRoute, now: Duration.zero);

        controller.onPosition(
          fix(_offset(northMeters: 80), 0),
          now: Duration.zero,
          isOffRoute: false,
        );
        final at80 = controller.sample(Duration.zero)!;

        // 8 m backward jitter (< 15 m): ignored, route does not regrow.
        controller.onPosition(
          fix(_offset(northMeters: 72), 1000),
          now: const Duration(milliseconds: 1000),
          isOffRoute: false,
        );
        final afterJitter = controller.sample(
          const Duration(milliseconds: 3000),
        )!;
        expect(afterJitter.trimFraction, closeTo(at80.trimFraction, 1e-4));
        expect(
          distanceMeters(afterJitter.coordinate, at80.coordinate),
          lessThan(0.5),
        );

        // Genuine 25 m backtrack (>= 15 m): updates backward.
        controller.onPosition(
          fix(_offset(northMeters: 55), 2000),
          now: const Duration(milliseconds: 4000),
          isOffRoute: false,
        );
        final afterBacktrack = controller.sample(
          const Duration(milliseconds: 7000),
        )!;
        expect(afterBacktrack.trimFraction, lessThan(at80.trimFraction - 0.1));
      },
    );

    test('applies accuracy-aware hysteresis and detaches to raw GPS when off-route', () {
      final controller = NavigationPuckController();
      controller.setRoute(lRoute, now: Duration.zero);

      // On route at 40 m.
      controller.onPosition(
        fix(_offset(northMeters: 40), 0, accuracyMeters: 0),
        now: Duration.zero,
        isOffRoute: false,
      );
      final snapped = controller.sample(Duration.zero)!;
      expect(snapped.isSnappedToRoute, isTrue);

      // 22 m lateral offset (<= 25 m exit): remains snapped.
      controller.onPosition(
        fix(_offset(northMeters: 45, eastMeters: 22), 1000, accuracyMeters: 0),
        now: const Duration(milliseconds: 1000),
        isOffRoute: false,
      );
      expect(
        controller.sample(const Duration(milliseconds: 2500))!.isSnappedToRoute,
        isTrue,
      );

      // 35 m lateral offset with 20 m GPS accuracy -> exit threshold = 25 + 20 = 45 m: stays snapped!
      controller.onPosition(
        fix(_offset(northMeters: 50, eastMeters: 35), 2000, accuracyMeters: 20),
        now: const Duration(milliseconds: 3000),
        isOffRoute: false,
      );
      final stillSnapped = controller.sample(
        const Duration(milliseconds: 5000),
      )!;
      expect(stillSnapped.isSnappedToRoute, isTrue);
      final frozenTrim = stillSnapped.trimFraction;

      // 28 m lateral offset with 0 m accuracy (> 25 m exit): detaches to raw GPS!
      final offPoint = _offset(northMeters: 55, eastMeters: 28);
      controller.onPosition(
        fix(offPoint, 3000, accuracyMeters: 0),
        now: const Duration(milliseconds: 6000),
        isOffRoute: false,
      );
      final detached = controller.sample(const Duration(milliseconds: 8000))!;
      expect(detached.isSnappedToRoute, isFalse);
      expect(distanceMeters(detached.coordinate, offPoint), lessThan(0.5));
      expect(detached.trimFraction, closeTo(frozenTrim, 1e-6));

      // 21 m lateral offset while detached (> 18 m enter): stays detached (hysteresis).
      controller.onPosition(
        fix(_offset(northMeters: 60, eastMeters: 21), 4000, accuracyMeters: 0),
        now: const Duration(milliseconds: 9000),
        isOffRoute: false,
      );
      expect(
        controller
            .sample(const Duration(milliseconds: 11000))!
            .isSnappedToRoute,
        isFalse,
      );

      // 15 m lateral offset while detached (<= 18 m enter): re-snaps!
      controller.onPosition(
        fix(_offset(northMeters: 65, eastMeters: 15), 5000, accuracyMeters: 0),
        now: const Duration(milliseconds: 12000),
        isOffRoute: false,
      );
      expect(
        controller
            .sample(const Duration(milliseconds: 14000))!
            .isSnappedToRoute,
        isTrue,
      );

      // Cubit off-route flag forces immediate detach even near old route.
      controller.onPosition(
        fix(_offset(northMeters: 70, eastMeters: 10), 6000, accuracyMeters: 0),
        now: const Duration(milliseconds: 15000),
        isOffRoute: true,
      );
      expect(
        controller
            .sample(const Duration(milliseconds: 17000))!
            .isSnappedToRoute,
        isFalse,
      );

      // Poor accuracy allowance is capped at 30 m (max exit = 55 m): 60 m still detaches.
      controller.onPosition(
        fix(_offset(northMeters: 72), 7000, accuracyMeters: 0),
        now: const Duration(milliseconds: 18000),
        isOffRoute: false,
      );
      expect(
        controller
            .sample(const Duration(milliseconds: 20000))!
            .isSnappedToRoute,
        isTrue,
      );
      controller.onPosition(
        fix(
          _offset(northMeters: 75, eastMeters: -60),
          8000,
          accuracyMeters: 100,
        ),
        now: const Duration(milliseconds: 21000),
        isOffRoute: false,
      );
      expect(
        controller
            .sample(const Duration(milliseconds: 23000))!
            .isSnappedToRoute,
        isFalse,
      );
    });

    test(
      'snaps smoothly onto route when route arrives after initial raw GPS fix',
      () {
        final controller = NavigationPuckController();
        // GPS arrives first, 8 m off route (no route loaded yet).
        final rawStart = _offset(northMeters: 20, eastMeters: 8);
        controller.onPosition(
          fix(rawStart, 0),
          now: Duration.zero,
          isOffRoute: false,
        );
        final beforeRoute = controller.sample(Duration.zero)!;
        expect(beforeRoute.isSnappedToRoute, isFalse);
        expect(beforeRoute.coordinate, rawStart);

        // Route arrives 500 ms later.
        controller.setRoute(
          lRoute,
          now: const Duration(milliseconds: 500),
          isOffRoute: false,
        );
        // Smoothly blends onto route over modeTransitionDuration.
        expect(
          controller.isAnimating(const Duration(milliseconds: 600)),
          isTrue,
        );
        final afterSnap = controller.sample(
          const Duration(milliseconds: 1000),
        )!;
        expect(afterSnap.isSnappedToRoute, isTrue);
        expect(
          distanceMeters(afterSnap.coordinate, _offset(northMeters: 20)),
          lessThan(1.0),
        );
        expect(afterSnap.trimFraction, closeTo(0.1, 0.01));
      },
    );

    test(
      'replaces route cleanly after reroute and keeps raw puck when route is cleared',
      () {
        final controller = NavigationPuckController();
        controller.setRoute(lRoute, now: Duration.zero);

        controller.onPosition(
          fix(_offset(northMeters: 60), 0),
          now: Duration.zero,
          isOffRoute: false,
        );
        // Drift 50 m east -> off route.
        final diverted = _offset(northMeters: 60, eastMeters: 50);
        controller.onPosition(
          fix(diverted, 1000),
          now: const Duration(milliseconds: 1000),
          isOffRoute: true,
        );
        final offFrame = controller.sample(const Duration(milliseconds: 3000))!;
        expect(offFrame.isSnappedToRoute, isFalse);
        expect(offFrame.trimFraction, greaterThan(0.2));

        // Reroute returns a new route starting at diverted -> end.
        final rerouted = NavigationRoute(
          geometry: [diverted, end],
          distanceMeters: distanceMeters(diverted, end),
          durationSeconds: 20,
          steps: const [],
        );
        controller.setRoute(
          rerouted,
          now: const Duration(milliseconds: 3500),
          isOffRoute: false,
        );
        final afterReroute = controller.sample(
          const Duration(milliseconds: 3500),
        )!;
        expect(afterReroute.isSnappedToRoute, isTrue);
        expect(afterReroute.trimFraction, closeTo(0.0, 0.01));
        expect(
          distanceMeters(afterReroute.coordinate, diverted),
          lessThan(1.0),
        );

        // Clearing route keeps puck visible at raw GPS.
        controller.setRoute(null, now: const Duration(milliseconds: 4000));
        final cleared = controller.sample(const Duration(milliseconds: 4000))!;
        expect(cleared.isSnappedToRoute, isFalse);
        expect(cleared.trimFraction, 0.0);
        expect(distanceMeters(cleared.coordinate, diverted), lessThan(1.0));
      },
    );
  });
}
