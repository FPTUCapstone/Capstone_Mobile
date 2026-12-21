import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_navigation_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_navigation_state.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

import '../../helpers/poi_directions_fakes.dart';

void main() {
  late FakeRouteDirections directions;
  late FakeLocationTracker tracker;
  late DateTime now;

  PoiNavigationCubit build({TransportMode mode = TransportMode.motorbike}) =>
      PoiNavigationCubit(
        destination: chuaCau,
        tracker: tracker,
        directions: directions,
        initialMode: mode,
        clock: () => now,
      );

  setUp(() {
    directions = FakeRouteDirections();
    tracker = FakeLocationTracker();
    now = DateTime.utc(2026, 12, 21, 9);
  });

  /// Starts guidance and delivers a first fix 2 km north of Chùa Cầu.
  Future<PoiNavigationCubit> started({
    TransportMode mode = TransportMode.motorbike,
  }) async {
    final cubit = build(mode: mode);
    await cubit.start();
    tracker.emit(northOf(chuaCau, 2000));
    await pumpEventQueue();
    return cubit;
  }

  group('location access', () {
    test('denied shows MSG46 and does not watch the position', () async {
      tracker.access = NavigationLocationAccess.denied;
      final cubit = build();
      await cubit.start();
      expect(cubit.state.status, PoiNavigationStatus.permissionDenied);
      expect(tracker.watchCount, 0);
      await cubit.openSettings();
      expect(tracker.appSettingsOpened, 1);
      await cubit.close();
    });

    test('service off opens the location settings', () async {
      tracker.access = NavigationLocationAccess.serviceDisabled;
      final cubit = build();
      await cubit.start();
      expect(cubit.state.status, PoiNavigationStatus.serviceDisabled);
      await cubit.openSettings();
      expect(tracker.locationSettingsOpened, 1);
      await cubit.close();
    });

    test('granted waits for the first position', () async {
      final cubit = build();
      await cubit.start();
      expect(cubit.state.status, PoiNavigationStatus.acquiring);
      expect(tracker.isWatching, isTrue);
      await cubit.close();
    });
  });

  group('guidance', () {
    test('first fix fetches a route from there with the chosen mode', () async {
      final cubit = await started(mode: TransportMode.walking);
      expect(cubit.state.status, PoiNavigationStatus.navigating);
      expect(directions.calls.single.origin, northOf(chuaCau, 2000));
      expect(directions.calls.single.destination, chuaCau);
      expect(directions.calls.single.mode, TransportMode.walking);
      expect(cubit.state.remainingDistanceMeters, closeTo(2000, 5));
      expect(cubit.state.remainingDurationSeconds, closeTo(600, 5));
      expect(cubit.state.maneuver?.direction, ManeuverDirection.turnLeft);
      expect(cubit.state.maneuver?.instruction, 'Rẽ trái vào Trần Phú');
      expect(cubit.state.maneuver?.distanceMeters, closeTo(1000, 5));
      await cubit.close();
    });

    test('progress follows the position', () async {
      final cubit = await started();
      tracker.emit(northOf(chuaCau, 500));
      await pumpEventQueue();
      expect(cubit.state.remainingDistanceMeters, closeTo(500, 5));
      expect(cubit.state.remainingDurationSeconds, closeTo(150, 5));
      expect(cubit.state.maneuver?.direction, ManeuverDirection.arrive);
      expect(directions.calls, hasLength(1));
      await cubit.close();
    });

    test('three fixes far from the route request a new one', () async {
      final cubit = await started();
      final away = eastOf(northOf(chuaCau, 1500), 200);
      for (var i = 0; i < 2; i++) {
        tracker.emit(away);
        await pumpEventQueue();
      }
      expect(directions.calls, hasLength(1));
      tracker.emit(away);
      await pumpEventQueue();
      expect(directions.calls, hasLength(2));
      expect(directions.calls.last.origin, away);
      expect(cubit.state.isRerouting, isFalse);
      expect(cubit.state.status, PoiNavigationStatus.navigating);
      await cubit.close();
    });

    test('a failed reroute keeps the old route', () async {
      directions.answers.addAll([
        straightRouteTo(chuaCau),
        const NetworkFailure(),
      ]);
      final cubit = await started();
      final route = cubit.state.route;
      final away = eastOf(northOf(chuaCau, 1500), 200);
      for (var i = 0; i < 3; i++) {
        tracker.emit(away);
        await pumpEventQueue();
      }
      expect(cubit.state.status, PoiNavigationStatus.navigating);
      expect(cubit.state.route, route);
      expect(cubit.state.rerouteFailed, isTrue);
      await cubit.close();
    });

    test('a failed first route shows MSG47 and can retry', () async {
      directions.answers.addAll([
        const NetworkFailure(),
        straightRouteTo(chuaCau),
      ]);
      final cubit = await started();
      expect(cubit.state.status, PoiNavigationStatus.failure);
      expect(cubit.state.failure, isA<NetworkFailure>());
      expect(tracker.isWatching, isTrue);
      await cubit.retry();
      expect(cubit.state.status, PoiNavigationStatus.navigating);
      expect(directions.calls.last.origin, northOf(chuaCau, 2000));
      await cubit.close();
    });

    test('changing mode re-routes from the last position', () async {
      final cubit = await started();
      await cubit.changeMode(TransportMode.car);
      expect(cubit.state.mode, TransportMode.car);
      expect(directions.calls.last.mode, TransportMode.car);
      expect(directions.calls, hasLength(2));
      await cubit.close();
    });
  });

  group('arrival', () {
    test('within 50 m on an accurate fix ends guidance', () async {
      final cubit = await started();
      tracker.emit(northOf(chuaCau, 30), accuracy: 10);
      await pumpEventQueue();
      expect(cubit.state.status, PoiNavigationStatus.arrived);
      expect(tracker.isWatching, isFalse);
      await cubit.close();
    });

    test('an inaccurate fix near the POI is not an arrival', () async {
      final cubit = await started();
      tracker.emit(northOf(chuaCau, 30), accuracy: 60);
      await pumpEventQueue();
      expect(cubit.state.status, PoiNavigationStatus.navigating);
      await cubit.close();
    });

    test('already at the POI: no route is requested', () async {
      final cubit = build();
      await cubit.start();
      tracker.emit(northOf(chuaCau, 10), accuracy: 5);
      await pumpEventQueue();
      expect(cubit.state.status, PoiNavigationStatus.arrived);
      expect(directions.calls, isEmpty);
      await cubit.close();
    });
  });

  group('GPS signal (MSG36)', () {
    test('20 seconds without a fix is a lost signal; a fix clears it', () {
      fakeAsync((async) {
        final cubit = build();
        cubit.start();
        async.flushMicrotasks();
        tracker.emit(northOf(chuaCau, 2000));
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 19));
        expect(cubit.state.isSignalLost, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(cubit.state.isSignalLost, isTrue);
        tracker.emit(northOf(chuaCau, 1900));
        async.flushMicrotasks();
        expect(cubit.state.isSignalLost, isFalse);
        cubit.close();
        async.flushMicrotasks();
      });
    });

    test('a position stream error is a lost signal', () async {
      final cubit = await started();
      tracker.controller!.addError(StateError('gps'));
      await pumpEventQueue();
      expect(cubit.state.isSignalLost, isTrue);
      expect(cubit.state.status, PoiNavigationStatus.navigating);
      await cubit.close();
    });
  });

  test('stop and close release the GPS', () async {
    final cubit = await started();
    await cubit.stop();
    expect(tracker.isWatching, isFalse);
    await cubit.close();
  });
}
