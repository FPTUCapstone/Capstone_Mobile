import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/mapbox_navigation_map.dart';

NavigationCoordinate _c(double lat, [double lng = 108.2]) =>
    NavigationCoordinate(latitude: lat, longitude: lng);

void main() {
  group('navigationRouteGeoJson', () {
    test(
      'returns an empty FeatureCollection when route is null or too short',
      () {
        final emptyNull =
            json.decode(navigationRouteGeoJson(null)) as Map<String, dynamic>;
        expect(emptyNull['type'], 'FeatureCollection');
        expect(emptyNull['features'], isEmpty);

        final single = NavigationRoute(
          geometry: [_c(16.0)],
          distanceMeters: 0,
          durationSeconds: 0,
          steps: const [],
        );
        final emptySingle =
            json.decode(navigationRouteGeoJson(single)) as Map<String, dynamic>;
        expect(emptySingle['features'], isEmpty);
      },
    );

    test('encodes route geometry as [longitude, latitude] LineString', () {
      final route = NavigationRoute(
        geometry: [_c(16.01, 108.25), _c(16.02, 108.26)],
        distanceMeters: 1500,
        durationSeconds: 180,
        steps: const [],
      );

      final parsed =
          json.decode(navigationRouteGeoJson(route)) as Map<String, dynamic>;
      final features = parsed['features'] as List<dynamic>;
      expect(features, hasLength(1));
      final geometry =
          (features.first as Map<String, dynamic>)['geometry']
              as Map<String, dynamic>;
      expect(geometry['type'], 'LineString');
      expect(geometry['coordinates'], [
        [108.25, 16.01],
        [108.26, 16.02],
      ]);
    });
  });

  group('navigationCameraPadding', () {
    test(
      'keeps puck centered between top and bottom overlays when expanded and collapsed',
      () {
        final expanded = navigationCameraPadding(
          viewportHeight: 800,
          topOverlayHeight: 170,
          bottomOverlayHeight: 280,
        );
        final collapsed = navigationCameraPadding(
          viewportHeight: 800,
          topOverlayHeight: 170,
          bottomOverlayHeight: 100,
        );

        expect(expanded.top, greaterThanOrEqualTo(170));
        expect(expanded.bottom, greaterThanOrEqualTo(280));
        expect(collapsed.bottom, lessThan(expanded.bottom));
        expect(collapsed.bottom, greaterThanOrEqualTo(100));
        expect(800 - expanded.top - expanded.bottom, greaterThanOrEqualTo(120));
      },
    );

    test(
      'clamps padding proportionally on compact viewports so safe band stays open',
      () {
        final compact = navigationCameraPadding(
          viewportHeight: 420,
          topOverlayHeight: 220,
          bottomOverlayHeight: 260,
        );

        expect(420 - compact.top - compact.bottom, greaterThanOrEqualTo(119.9));
        expect(compact.top, greaterThan(0));
        expect(compact.bottom, greaterThan(0));
      },
    );
  });
}
