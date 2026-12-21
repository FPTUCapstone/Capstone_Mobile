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

  PoiRoutePreviewCubit build() => PoiRoutePreviewCubit(
    destination: chuaCau,
    directions: directions,
    originService: origin,
  );

  setUp(() {
    directions = FakeRouteDirections();
    origin = FakeRouteOriginService();
  });

  test('starts idle with motorbike selected', () {
    final cubit = build();
    expect(cubit.state.status, PoiRoutePreviewStatus.idle);
    expect(cubit.state.mode, TransportMode.motorbike);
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

    test('with permission and within 50 km draws the route', () async {
      origin.permitted = northOf(chuaCau, 3000);
      final cubit = build();
      await cubit.autoPreview();
      expect(cubit.state.status, PoiRoutePreviewStatus.ready);
      expect(cubit.state.route, isNotNull);
      expect(cubit.state.origin, origin.permitted);
      expect(directions.calls.single.mode, TransportMode.motorbike);
      expect(directions.calls.single.destination, chuaCau);
      await cubit.close();
    });

    test('beyond 50 km only shows the distance', () async {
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
    test('asks for permission then draws the route', () async {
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

    test('network failure keeps the origin so the user can retry', () async {
      origin.requested = PoiRouteOrigin(
        access: NavigationLocationAccess.granted,
        coordinate: northOf(chuaCau, 3000),
      );
      directions.answers.addAll([
        const NetworkFailure(),
        straightRouteTo(chuaCau),
      ]);
      final cubit = build();
      await cubit.preview();
      expect(cubit.state.status, PoiRoutePreviewStatus.failure);
      expect(cubit.state.failure, isA<NetworkFailure>());
      expect(cubit.state.origin, isNotNull);
      await cubit.retry();
      expect(cubit.state.status, PoiRoutePreviewStatus.ready);
      expect(origin.requestCount, 1, reason: 'retry reuses the position');
      await cubit.close();
    });
  });

  group('changeMode', () {
    test('re-routes with the new mode once a route is shown', () async {
      origin.permitted = northOf(chuaCau, 3000);
      final cubit = build();
      await cubit.autoPreview();
      await cubit.changeMode(TransportMode.walking);
      expect(cubit.state.mode, TransportMode.walking);
      expect(directions.calls.map((c) => c.mode), [
        TransportMode.motorbike,
        TransportMode.walking,
      ]);
      expect(cubit.state.status, PoiRoutePreviewStatus.ready);
      await cubit.close();
    });

    test('before any route only remembers the mode', () async {
      final cubit = build();
      await cubit.changeMode(TransportMode.car);
      expect(cubit.state.mode, TransportMode.car);
      expect(cubit.state.status, PoiRoutePreviewStatus.idle);
      expect(directions.calls, isEmpty);
      await cubit.close();
    });

    test('a late answer for the old mode is ignored', () async {
      origin.permitted = northOf(chuaCau, 3000);
      final slow = Completer<NavigationRoute>();
      final walking = straightRouteTo(chuaCau, meters: 2500);
      directions.answers.addAll([slow, walking]);
      final cubit = build();
      unawaited(cubit.autoPreview());
      await pumpEventQueue();
      await cubit.changeMode(TransportMode.walking);
      slow.complete(straightRouteTo(chuaCau, meters: 9999));
      await pumpEventQueue();
      expect(cubit.state.route, walking);
      expect(cubit.state.mode, TransportMode.walking);
      await cubit.close();
    });
  });
}
