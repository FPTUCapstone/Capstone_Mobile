import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/offline_itinerary_map_page.dart';
import '../../support/offline_fixture.dart';
import '../../support/offline_guidance_fixture.dart';

void main() {
  test('an endpoint-only cached trip starts inside its downloaded area', () {
    final manifest = offlineFixture(
      startLocation: const ItineraryLocation(
        latitude: 16.04,
        longitude: 108.22,
      ),
    );
    expect(
      offlineMapInitialFocus(manifest),
      const NavigationCoordinate(latitude: 16.04, longitude: 108.22),
    );
  });
  testWidgets(
    'cached map uses saved style and remains readable after denied GPS',
    (tester) async {
      final repo = FakeOfflineRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: OfflineItineraryMapPage(
            itineraryId: 10,
            repository: repo,
            locationTracker: _DeniedLocation(),
            mapBuilder: (_, manifest, showLocation) =>
                Text('Saved style: ${manifest.styleUri}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('mapbox://styles/mapbox/standard'),
        findsOneWidget,
      );
      expect(repo.calls, ['read']);
      await tester.tap(find.byTooltip('Vị trí của tôi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa có quyền vị trí'), findsOneWidget);
      expect(find.textContaining('Saved style:'), findsOneWidget);
    },
  );

  testWidgets(
    'UC-13 BR-40: opened for guidance it guides along the saved leg offline',
    (tester) async {
      final repo = FakeOfflineRepository()
        ..manifest = offlineFixture(snapshot: gSnapshot());
      final gps = _GrantedLocation();
      addTearDown(gps.positions.close);
      await tester.pumpWidget(
        MaterialApp(
          home: OfflineItineraryMapPage(
            itineraryId: 10,
            repository: repo,
            locationTracker: gps,
            startGuidance: true,
            clock: () => gNow,
            mapBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đang đến: Điểm 1'), findsOneWidget);
      expect(
        find.text(
          'Ngoại tuyến — chỉ hướng dẫn đường, chưa ghi nhận tiến trình.',
        ),
        findsOneWidget,
      );

      gps.positions.add(
        gFix(const NavigationCoordinate(latitude: 16.0, longitude: 108.002)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rẽ phải vào Nguyễn Văn Linh'), findsOneWidget);

      await tester.tap(find.text('Điểm tiếp theo'));
      await tester.pumpAndSettle();
      expect(find.text('Đang đến: Điểm 2'), findsOneWidget);
    },
  );

  testWidgets('guidance starts only when the Traveler asks for it', (
    tester,
  ) async {
    final repo = FakeOfflineRepository()
      ..manifest = offlineFixture(snapshot: gSnapshot());
    await tester.pumpWidget(
      MaterialApp(
        home: OfflineItineraryMapPage(
          itineraryId: 10,
          repository: repo,
          locationTracker: _GrantedLocation(),
          mapBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Đang đến:'), findsNothing);

    await tester.tap(find.byTooltip('Dẫn đường ngoại tuyến'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đang đến:'), findsOneWidget);
    expect(find.byTooltip('Dẫn đường ngoại tuyến'), findsNothing);
  });

  testWidgets('stops modal sheet allows switching guidance target read-only', (
    tester,
  ) async {
    final repo = FakeOfflineRepository()
      ..manifest = offlineFixture(snapshot: gSnapshot());
    final gps = _GrantedLocation();
    addTearDown(gps.positions.close);
    await tester.pumpWidget(
      MaterialApp(
        home: OfflineItineraryMapPage(
          itineraryId: 10,
          repository: repo,
          locationTracker: gps,
          startGuidance: true,
          clock: () => gNow,
          mapBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Đang đến: Điểm 1'), findsOneWidget);
    await tester.tap(find.text('Danh sách (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Các điểm trong gói ngoại tuyến'), findsOneWidget);

    await tester.tap(find.text('Điểm 2'));
    await tester.pumpAndSettle();
    expect(find.text('Đang đến: Điểm 2'), findsOneWidget);
  });
}

class _GrantedLocation implements NavigationLocationTracker {
  final positions = StreamController<NavigationPosition>.broadcast();
  @override
  Future<NavigationLocationAccess> ensureAccess() async =>
      NavigationLocationAccess.granted;
  @override
  Stream<NavigationPosition> watchPosition() => positions.stream;
  @override
  Future<bool> openAppSettings() async => false;
  @override
  Future<bool> openLocationSettings() async => false;
}

class _DeniedLocation implements NavigationLocationTracker {
  @override
  Future<NavigationLocationAccess> ensureAccess() async =>
      NavigationLocationAccess.denied;
  @override
  Stream<NavigationPosition> watchPosition() => const Stream.empty();
  @override
  Future<bool> openAppSettings() async => false;
  @override
  Future<bool> openLocationSettings() async => false;
}
