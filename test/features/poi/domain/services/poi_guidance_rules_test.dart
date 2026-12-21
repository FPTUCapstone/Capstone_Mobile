import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/domain/services/poi_guidance_rules.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';

void main() {
  const chuaCau = NavigationCoordinate(latitude: 15.8771, longitude: 108.3262);

  // ~0.00009° latitude ≈ 10 m.
  NavigationCoordinate north(double meters) => NavigationCoordinate(
    latitude: chuaCau.latitude + meters / 111195,
    longitude: chuaCau.longitude,
  );

  group('hasArrivedAtPoi', () {
    test('arrives within 50 m when the fix is accurate', () {
      expect(hasArrivedAtPoi(north(40), 10, chuaCau), isTrue);
      expect(hasArrivedAtPoi(north(40), null, chuaCau), isTrue);
    });

    test('does not arrive beyond 50 m', () {
      expect(hasArrivedAtPoi(north(70), 5, chuaCau), isFalse);
    });

    test('ignores fixes less accurate than 30 m', () {
      expect(hasArrivedAtPoi(north(10), 45, chuaCau), isFalse);
    });
  });

  group('isWithinAutoPreviewRange', () {
    test('50 km is the limit for drawing a route without asking', () {
      expect(isWithinAutoPreviewRange(49000), isTrue);
      expect(isWithinAutoPreviewRange(50000), isTrue);
      expect(isWithinAutoPreviewRange(50001), isFalse);
    });
  });

  group('PoiOffRouteMonitor', () {
    final start = DateTime.utc(2026, 12, 21, 9);

    test('asks for a new route after three fixes beyond 60 m', () {
      final monitor = PoiOffRouteMonitor();
      expect(monitor.observe(80, 10, start), isFalse);
      expect(
        monitor.observe(80, 10, start.add(const Duration(seconds: 1))),
        isFalse,
      );
      expect(
        monitor.observe(80, 10, start.add(const Duration(seconds: 2))),
        isTrue,
      );
    });

    test('a fix back on the route resets the count', () {
      final monitor = PoiOffRouteMonitor();
      monitor
        ..observe(80, 10, start)
        ..observe(80, 10, start);
      expect(monitor.observe(20, 10, start), isFalse);
      expect(monitor.observe(80, 10, start), isFalse);
      expect(monitor.observe(80, 10, start), isFalse);
      expect(monitor.observe(80, 10, start), isTrue);
    });

    test('ignores fixes less accurate than 50 m', () {
      final monitor = PoiOffRouteMonitor();
      for (var i = 0; i < 5; i++) {
        expect(monitor.observe(200, 80, start), isFalse);
      }
    });

    test('waits 30 seconds between two reroutes', () {
      final monitor = PoiOffRouteMonitor();
      for (var i = 0; i < 3; i++) {
        monitor.observe(80, 10, start);
      }
      final soon = start.add(const Duration(seconds: 10));
      for (var i = 0; i < 3; i++) {
        expect(monitor.observe(80, 10, soon), isFalse);
      }
      final later = start.add(const Duration(seconds: 31));
      expect(monitor.observe(80, 10, later), isTrue);
    });

    test('reset forgets the consecutive count', () {
      final monitor = PoiOffRouteMonitor()
        ..observe(80, 10, start)
        ..observe(80, 10, start)
        ..reset();
      expect(monitor.observe(80, 10, start), isFalse);
    });
  });
}
