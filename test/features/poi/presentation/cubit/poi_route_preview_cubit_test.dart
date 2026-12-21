import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_state.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

import '../../helpers/poi_directions_fakes.dart';

void main() {
  late FakeRouteDirections directions;
  late FakeRouteOriginService origin;
  final computedAt = DateTime.utc(2026, 12, 21, 14);
  final vehicle = straightRouteTo(chuaCau);
  final walking = straightRouteTo(chuaCau, meters: 1800, seconds: 1500);

  PoiRoutePreviewCubit build() => PoiRoutePreviewCubit(
    destination: chuaCau,
    directions: directions,
    originService: origin,
    clock: () => computedAt,
  );

  setUp(() {
    directions = FakeRouteDirections()
      ..byMode[TransportMode.motorbike] = vehicle
      ..byMode[TransportMode.walking] = walking;
    origin = FakeRouteOriginService();
  });

  test('starts idle with the vehicle route selected', () {
    final cubit = build();
    expect(cubit.state.status, PoiRoutePreviewStatus.idle);
    expect(cubit.state.selected, TransportMode.motorbike);
    expect(cubit.state.route, isNull);
    cubit.close();
  });

  group('autoPreview', () {
    test('without permission stays idle and never prompts', () async {
      final cubit = build();
      await cubit.autoPreview();
      expect(cubit.state.status, PoiRoutePreviewStatus.idle);
      expect(origin.requestCount, 0);
      expect(directions.calls, isEmpty);
      await cubit.close();
    });

    test(
      'with permission and within 50 km computes the walking and vehicle routes',
      () async {
        origin.permitted = northOf(chuaCau, 3000);
        final cubit = build();
        await cubit.autoPreview();
        expect(cubit.state.status, PoiRoutePreviewStatus.ready);
        expect(cubit.state.vehicleRoute, vehicle);
        expect(cubit.state.walkingRoute, walking);
        expect(cubit.state.route, vehicle, reason: 'vehicle is drawn first');
        expect(cubit.state.origin, origin.permitted);
        expect(cubit.state.computedAt, computedAt);
        expect(directions.calls.map((c) => c.mode), [
          TransportMode.motorbike,
          TransportMode.walking,
        ]);
        expect(directions.calls.every((c) => c.destination == chuaCau), true);
        await cubit.close();
      },
    );

    test('beyond 50 km only shows the straight-line distance', () async {
      origin.permitted = northOf(chuaCau, 80000);
      final cubit = build();
      await cubit.autoPreview();
      expect(cubit.state.status, PoiRoutePreviewStatus.far);
      expect(cubit.state.straightDistanceMeters, closeTo(80000, 200));
      expect(directions.calls, isEmpty);
      await cubit.close();
    });

    test('without a Mapbox token reports directions unavailable', () async {
      directions = FakeRouteDirections(isAvailable: false);
      origin.permitted = northOf(chuaCau, 3000);
      final cubit = build();
      await cubit.autoPreview();
      expect(cubit.state.status, PoiRoutePreviewStatus.unavailable);
      expect(directions.calls, isEmpty);
      await cubit.close();
    });
  });

  group('preview (user asked)', () {
    test('asks for permission then computes both routes', () async {
      origin.requested = PoiRouteOrigin(
        access: NavigationLocationAccess.granted,
        coordinate: northOf(chuaCau, 3000),
      );
      final cubit = build();
      final states = <PoiRoutePreviewStatus>[];
      final sub = cubit.stream.listen((s) => states.add(s.status));
      await cubit.preview();
      await pumpEventQueue();
      expect(origin.requestCount, 1);
      expect(states, [
        PoiRoutePreviewStatus.locating,
        PoiRoutePreviewStatus.routing,
        PoiRoutePreviewStatus.ready,
      ]);
      expect(directions.calls, hasLength(2));
      await sub.cancel();
      await cubit.close();
    });

    test('routes even beyond 50 km when the user asks', () async {
      origin.requested = PoiRouteOrigin(
        access: NavigationLocationAccess.granted,
        coordinate: northOf(chuaCau, 80000),
      );
      final cubit = build();
      await cubit.preview();
      expect(cubit.state.status, PoiRoutePreviewStatus.ready);
      await cubit.close();
    });

    test('permission denied (MSG46)', () async {
      origin.requested = const PoiRouteOrigin(
        access: NavigationLocationAccess.deniedForever,
      );
      final cubit = build();
      await cubit.preview();
      expect(cubit.state.status, PoiRoutePreviewStatus.permissionDenied);
      expect(directions.calls, isEmpty);
      await cubit.openSettings();
      expect(origin.appSettingsOpened, 1);
      await cubit.close();
    });

    test('location service off', () async {
      origin.requested = const PoiRouteOrigin(
        access: NavigationLocationAccess.serviceDisabled,
      );
      final cubit = build();
      await cubit.preview();
      expect(cubit.state.status, PoiRoutePreviewStatus.serviceDisabled);
      await cubit.openSettings();
      expect(origin.locationSettingsOpened, 1);
      await cubit.close();
    });

    test('no position (MSG36)', () async {
      final cubit = build();
      await cubit.preview();
      expect(cubit.state.status, PoiRoutePreviewStatus.locationUnavailable);
      await cubit.close();
    });

    test('both modes failing keeps the origin so the user can retry', () async {
      origin.requested = PoiRouteOrigin(
        access: NavigationLocationAccess.granted,
        coordinate: northOf(chuaCau, 3000),
      );
      directions.byMode.clear();
      directions.answers.addAll([
        const NetworkFailure(),
        const NetworkFailure(),
        vehicle,
      ]);
      final cubit = build();
      await cubit.preview();
      expect(cubit.state.status, PoiRoutePreviewStatus.failure);
      expect(cubit.state.failure, isA<NetworkFailure>());
      expect(cubit.state.route, isNull);
      expect(cubit.state.origin, isNotNull);
      await cubit.retry();
      expect(cubit.state.status, PoiRoutePreviewStatus.ready);
      expect(origin.requestCount, 1, reason: 'retry reuses the position');
      await cubit.close();
    });
  });

  group('one mode failing', () {
    setUp(() => origin.permitted = northOf(chuaCau, 3000));

    test('a walking failure keeps the vehicle route', () async {
      directions.byMode[TransportMode.walking] = const RoutingProviderFailure();
      final cubit = build();
      await cubit.autoPreview();
      expect(cubit.state.status, PoiRoutePreviewStatus.ready);
      expect(cubit.state.walkingRoute, isNull);
      expect(cubit.state.walkingFailure, isA<RoutingProviderFailure>());
      expect(cubit.state.selected, TransportMode.motorbike);
      expect(cubit.state.route, vehicle);
      await cubit.close();
    });

    test('a vehicle failure draws the walking route instead', () async {
      directions.byMode[TransportMode.motorbike] = const NetworkFailure();
      final cubit = build();
      await cubit.autoPreview();
      expect(cubit.state.status, PoiRoutePreviewStatus.ready);
      expect(cubit.state.vehicleFailure, isA<NetworkFailure>());
      expect(cubit.state.selected, TransportMode.walking);
      expect(cubit.state.route, walking);
      await cubit.close();
    });
  });

  group('select', () {
    setUp(() => origin.permitted = northOf(chuaCau, 3000));

    test('draws the walking route without routing again', () async {
      final cubit = build();
      await cubit.autoPreview();
      cubit.select(TransportMode.walking);
      expect(cubit.state.selected, TransportMode.walking);
      expect(cubit.state.route, walking);
      expect(directions.calls, hasLength(2));
      await cubit.close();
    });

    test('ignores a mode that has no route', () async {
      directions.byMode[TransportMode.walking] = const NetworkFailure();
      final cubit = build();
      await cubit.autoPreview();
      cubit.select(TransportMode.walking);
      expect(cubit.state.selected, TransportMode.motorbike);
      expect(cubit.state.route, vehicle);
      await cubit.close();
    });
  });

  test('a late answer from an older request is ignored', () async {
    origin.permitted = northOf(chuaCau, 3000);
    final slowVehicle = Completer<NavigationRoute>();
    final slowWalking = Completer<NavigationRoute>();
    directions.byMode.clear();
    directions.answers.addAll([slowVehicle, slowWalking, vehicle, walking]);
    final cubit = build();
    unawaited(cubit.autoPreview());
    await pumpEventQueue();
    await cubit.retry();
    slowVehicle.complete(straightRouteTo(chuaCau, meters: 9999));
    slowWalking.complete(straightRouteTo(chuaCau, meters: 8888));
    await pumpEventQueue();
    expect(cubit.state.vehicleRoute, vehicle);
    expect(cubit.state.walkingRoute, walking);
    await cubit.close();
  });
}
