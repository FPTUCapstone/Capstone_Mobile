import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/traveler/data/datasources/offline_map_data_source.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/offline_trip_manifest_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/offline_trip_manifest.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/offline_trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/active_trip_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/offline_itinerary_map_page.dart';

const _token = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');
const _regionId = 'uc13-danang-uat-v2';

// Tight central Da Nang bounding box covering Dragon Bridge, Cham Museum & Han River Bridge
// (~1.3 km x 1.7 km so it fits comfortably even on 1 GB RAM emulators).
const _daNangPolygon = <String, Object?>{
  'type': 'Polygon',
  'coordinates': [
    [
      [108.2210, 16.0585],
      [108.2335, 16.0585],
      [108.2335, 16.0745],
      [108.2210, 16.0745],
      [108.2210, 16.0585],
    ],
  ],
};

// Real Da Nang landmarks along the Han River.
const _startEastBank = NavigationCoordinate(
  latitude: 16.0610,
  longitude: 108.2315,
);
const _midDragonBridge = NavigationCoordinate(
  latitude: 16.0610,
  longitude: 108.2280,
);
const _dragonBridgeWest = NavigationCoordinate(
  latitude: 16.0610,
  longitude: 108.2248,
);
const _chamMuseum = NavigationCoordinate(
  latitude: 16.0608,
  longitude: 108.2233,
);
const _hanRiverBridge = NavigationCoordinate(
  latitude: 16.0721,
  longitude: 108.2271,
);
const _offRouteTranHungDao = NavigationCoordinate(
  latitude: 16.0680,
  longitude: 108.2310,
);

final _uatNow = DateTime.utc(2026, 11, 29, 2);

OfflineTripSnapshot _buildDaNangSnapshot() {
  final leg1 = NavigationRoute(
    geometry: const [_startEastBank, _midDragonBridge, _dragonBridgeWest],
    distanceMeters: 720,
    durationSeconds: 180,
    steps: const [
      NavigationStep(
        instruction: 'Đi thẳng qua Cầu Rồng',
        direction: ManeuverDirection.straight,
        location: _startEastBank,
        distanceMeters: 370,
      ),
      NavigationStep(
        instruction: 'Rẽ phải vào đường Bạch Đằng',
        direction: ManeuverDirection.turnRight,
        location: _midDragonBridge,
        distanceMeters: 350,
      ),
      NavigationStep(
        instruction: 'Đến Cầu Rồng (Bờ Tây)',
        direction: ManeuverDirection.arrive,
        location: _dragonBridgeWest,
        distanceMeters: 0,
      ),
    ],
  );
  final leg2 = NavigationRoute(
    geometry: const [
      _dragonBridgeWest,
      NavigationCoordinate(latitude: 16.0609, longitude: 108.2240),
      _chamMuseum,
    ],
    distanceMeters: 170,
    durationSeconds: 120,
    steps: const [
      NavigationStep(
        instruction: 'Đi thẳng đường 2 Tháng 9',
        direction: ManeuverDirection.straight,
        location: _dragonBridgeWest,
        distanceMeters: 170,
      ),
      NavigationStep(
        instruction: 'Đến Bảo tàng Điêu khắc Chăm',
        direction: ManeuverDirection.arrive,
        location: _chamMuseum,
        distanceMeters: 0,
      ),
    ],
  );
  final leg3 = NavigationRoute(
    geometry: const [
      _chamMuseum,
      NavigationCoordinate(latitude: 16.0665, longitude: 108.2242),
      NavigationCoordinate(latitude: 16.0721, longitude: 108.2248),
      _hanRiverBridge,
    ],
    distanceMeters: 1520,
    durationSeconds: 360,
    steps: const [
      NavigationStep(
        instruction: 'Đi dọc đường Bạch Đằng về hướng Bắc',
        direction: ManeuverDirection.straight,
        location: _chamMuseum,
        distanceMeters: 1250,
      ),
      NavigationStep(
        instruction: 'Rẽ phải lên Cầu Sông Hàn',
        direction: ManeuverDirection.turnRight,
        location: NavigationCoordinate(latitude: 16.0721, longitude: 108.2248),
        distanceMeters: 270,
      ),
      NavigationStep(
        instruction: 'Đến Cầu Sông Hàn',
        direction: ManeuverDirection.arrive,
        location: _hanRiverBridge,
        distanceMeters: 0,
      ),
    ],
  );

  PoiDetail poi(int id, String name, NavigationCoordinate c) => PoiDetail(
    id: id,
    name: name,
    description: name,
    status: 'Active',
    categoryId: 1,
    categoryName: 'Địa điểm tham quan',
    latitude: c.latitude,
    longitude: c.longitude,
    address: 'Đà Nẵng',
    indoorOutdoor: 'Outdoor',
    averageVisitDurationMinutes: 45,
    hasShelter: false,
    reviewCount: 10,
    isOpenNow: true,
    openingHours: const [],
    photos: const [],
    tags: const [],
    createdAtUtc: _uatNow,
    updatedAtUtc: _uatNow,
  );

  ItineraryDetailItem visit(
    int id,
    int seq,
    int poiId,
    String name,
    NavigationCoordinate c,
    DateTime dep,
  ) => ItineraryDetailItem(
    itemId: id,
    sequenceNo: seq,
    poiId: poiId,
    poiName: name,
    category: 'Tham quan',
    itemKind: ItineraryItemKind.visit,
    plannedArrival: dep.subtract(const Duration(minutes: 45)),
    plannedDeparture: dep,
    travelDurationFromPreviousMinutes: 5,
    stayDurationMinutes: 45,
    estimatedCost: 0,
    isMandatory: false,
    recommendationReason: null,
    isUnavailable: false,
    latitude: c.latitude,
    longitude: c.longitude,
  );

  return OfflineTripSnapshot(
    ownerId: 7,
    requestedItineraryId: 13,
    itinerary: ItineraryDetail(
      itineraryId: 13,
      schedulingRequestId: 9,
      title: 'Khám phá Sông Hàn Đà Nẵng',
      version: 1,
      status: 'Active',
      validFrom: _uatNow,
      validTo: _uatNow.add(const Duration(hours: 8)),
      canManage: false,
      totalEstimatedCost: 0,
      totalDurationMinutes: 240,
      startLocation: ItineraryLocation(
        latitude: _startEastBank.latitude,
        longitude: _startEastBank.longitude,
        address: 'Trần Hưng Đạo, Đà Nẵng',
      ),
      items: [
        visit(
          1,
          1,
          101,
          'Cầu Rồng (Bờ Tây)',
          _dragonBridgeWest,
          _uatNow.add(const Duration(hours: 1)),
        ),
        visit(
          2,
          2,
          102,
          'Bảo tàng Điêu khắc Chăm',
          _chamMuseum,
          _uatNow.add(const Duration(hours: 2)),
        ),
        visit(
          3,
          3,
          103,
          'Cầu Sông Hàn',
          _hanRiverBridge,
          _uatNow.add(const Duration(hours: 3)),
        ),
      ],
    ),
    pois: [
      poi(101, 'Cầu Rồng', _dragonBridgeWest),
      poi(102, 'Bảo tàng Chăm', _chamMuseum),
      poi(103, 'Cầu Sông Hàn', _hanRiverBridge),
    ],
    routes: [leg1, leg2, leg3],
    capturedAtUtc: _uatNow,
  );
}

Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  final steps = (duration.inMilliseconds / 250).ceil();
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'UC-13 F4-TC8 Real Android UAT: downloads Da Nang Mapbox offline region, goes offline, opens real TripMap with OfflineGuidancePanel',
    (tester) async {
      expect(
        _token.startsWith('pk.'),
        isTrue,
        reason: 'Public MAPBOX_ACCESS_TOKEN required for real Mapbox UAT.',
      );
      MapboxOptions.setAccessToken(_token);
      await MapboxOptions.accessToken;

      // 1. Download (or verify cached) real Mapbox offline tiles for Da Nang.
      final mapSource = OfflineMapDataSource();
      await mapSource.initialize();
      OfflineMapDownload region;
      try {
        region = await mapSource.verify(_regionId);
        debugPrint(
          'UC13_EVENT:REGION_VERIFIED style=${region.styleBytes} tiles=${region.tileBytes} total=${region.totalBytes}',
        );
      } catch (_) {
        debugPrint('UC13_EVENT:REGION_DOWNLOAD_START');
        region = await mapSource.download(
          regionId: _regionId,
          geometry: _daNangPolygon,
          maxBytes: 150000000,
        );
        region = await mapSource.verify(_regionId);
        debugPrint(
          'UC13_EVENT:REGION_DOWNLOADED style=${region.styleBytes} tiles=${region.tileBytes} total=${region.totalBytes}',
        );
      }
      expect(region.totalBytes, greaterThan(0));

      // 2. Round-trip manifest through OfflineTripManifestModel encode/decode.
      final rawManifest = OfflineTripManifest(
        snapshot: _buildDaNangSnapshot(),
        generation: 'uc13-uat-gen-1',
        regionId: region.regionId,
        styleUri: region.styleUri,
        styleBytes: region.styleBytes,
        tileBytes: region.tileBytes,
        downloadedAtUtc: _uatNow,
        mapResourcesAvailable: true,
      );
      final persisted = OfflineTripManifestModel.decode(
        OfflineTripManifestModel.encode(rawManifest),
      ).copyWith(mapResourcesAvailable: true);

      // 3. Signal host harness to disable Android Wi-Fi & mobile data (genuine offline!).
      debugPrint('UC13_EVENT:DISABLE_NETWORK');
      await _pumpFor(tester, const Duration(seconds: 6));

      final networkInfo = ConnectivityNetworkInfo(Connectivity());
      final isOnlineAfterDisable = await networkInfo.isConnected;
      debugPrint('UC13_EVENT:NETWORK_STATE online=$isOnlineAfterDisable');

      final offlineRepo = _InMemoryOfflineRepo(persisted);
      final sessionSpy = _OfflineSessionSpy();
      final gps = _DeviceScriptedLocationTracker();
      addTearDown(gps.dispose);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: ActiveTripPage(
            itineraryId: 13,
            title: 'Khám phá Sông Hàn Đà Nẵng',
            sessionRepository: sessionSpy,
            locationTracker: gps,
            offlineRepository: offlineRepo,
            networkInfo: networkInfo,
            clock: () => _uatNow,
            useMapbox: true,
          ),
        ),
      );
      // Give Mapbox native SDK ample time to load offline Da Nang tiles & style.
      await _pumpFor(tester, const Duration(seconds: 8));

      // Step 1: ActiveTripPage seamlessly opens unified Coastal Heritage offline
      // guidance directly with REAL Mapbox offline map (no error wall).
      expect(find.byType(OfflineItineraryMapPage), findsOneWidget);
      expect(find.text('Đang đến: Cầu Rồng (Bờ Tây)'), findsOneWidget);
      expect(
        find.text(
          'Ngoại tuyến — chỉ hướng dẫn đường, chưa ghi nhận tiến trình.',
        ),
        findsOneWidget,
      );

      // Emit on-route GPS fix on Dragon Bridge -> maneuver + remaining distance.
      gps.emit(
        NavigationPosition(
          coordinate: const NavigationCoordinate(
            latitude: 16.0610,
            longitude: 108.2295,
          ),
          accuracyMeters: 5,
          timestamp: _uatNow,
        ),
      );
      await _pumpFor(tester, const Duration(seconds: 3));
      expect(find.text('Rẽ phải vào đường Bạch Đằng'), findsOneWidget);
      debugPrint('UC13_EVENT:SHOT:uc13_mumu_2_on_route_map.png');
      await _pumpFor(tester, const Duration(seconds: 5));

      // Step 3: 3 consecutive off-route fixes -> straight-line + compass + network notice.
      for (var i = 1; i <= 3; i++) {
        gps.emit(
          NavigationPosition(
            coordinate: _offRouteTranHungDao,
            accuracyMeters: 5,
            timestamp: _uatNow.add(Duration(seconds: i * 5)),
          ),
        );
        await _pumpFor(tester, const Duration(milliseconds: 500));
      }
      await _pumpFor(tester, const Duration(seconds: 2));
      expect(
        find.textContaining('Bạn đang lệch khỏi tuyến đã lưu.'),
        findsOneWidget,
      );
      expect(find.text('Tính lại tuyến cần kết nối mạng.'), findsOneWidget);
      debugPrint('UC13_EVENT:SHOT:uc13_mumu_3_off_route_map.png');
      await _pumpFor(tester, const Duration(seconds: 5));

      // Step 3b: Return onto saved route -> auto-recovers back to turn-by-turn guidance.
      gps.emit(
        NavigationPosition(
          coordinate: const NavigationCoordinate(
            latitude: 16.0610,
            longitude: 108.2288,
          ),
          accuracyMeters: 5,
          timestamp: _uatNow.add(const Duration(seconds: 20)),
        ),
      );
      await _pumpFor(tester, const Duration(seconds: 3));
      expect(find.text('Rẽ phải vào đường Bạch Đằng'), findsOneWidget);

      // Step 4: Dwell at Dragon Bridge West -> read-only arrival notice.
      gps.emit(
        NavigationPosition(
          coordinate: _dragonBridgeWest,
          accuracyMeters: 5,
          timestamp: _uatNow.add(const Duration(seconds: 30)),
        ),
      );
      await _pumpFor(tester, const Duration(milliseconds: 500));
      gps.emit(
        NavigationPosition(
          coordinate: _dragonBridgeWest,
          accuracyMeters: 5,
          timestamp: _uatNow.add(const Duration(seconds: 55)),
        ),
      );
      await _pumpFor(tester, const Duration(seconds: 2));
      expect(find.text('Đã tới Cầu Rồng (Bờ Tây).'), findsOneWidget);
      debugPrint('UC13_EVENT:SHOT:uc13_mumu_4_arrived_map.png');
      await _pumpFor(tester, const Duration(seconds: 5));

      // Step 5: Advance stops manually -> Cham Museum -> Han River Bridge (no next button).
      await tester.tap(find.text('Điểm tiếp theo'));
      await _pumpFor(tester, const Duration(seconds: 3));
      expect(find.text('Đang đến: Bảo tàng Điêu khắc Chăm'), findsOneWidget);

      await tester.tap(find.text('Điểm tiếp theo'));
      await _pumpFor(tester, const Duration(seconds: 3));
      expect(find.text('Đang đến: Cầu Sông Hàn'), findsOneWidget);
      expect(find.text('Điểm tiếp theo'), findsNothing);

      // BR-40 invariant: zero server-confirmed session mutations were called.
      expect(sessionSpy.mutationCalls, isEmpty);
      debugPrint('UC13_EVENT:UAT_DONE mutations=0');
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}

final class _InMemoryOfflineRepo implements OfflineTripRepository {
  _InMemoryOfflineRepo(this.manifest);
  final OfflineTripManifest manifest;

  @override
  Future<List<OfflineTripManifest>> list() async => [manifest];
  @override
  Future<OfflineTripManifest?> read(int itineraryId) async =>
      itineraryId == manifest.itineraryId ? manifest : null;
  @override
  Future<OfflineTripManifest> download(
    int itineraryId, {
    void Function(OfflineDownloadProgress)? onProgress,
  }) async => manifest;
  @override
  Future<void> cancel() async {}
  @override
  Future<void> remove(int itineraryId) async {}
  @override
  Future<OfflineTripManifest?> checkForUpdate(int itineraryId) async =>
      manifest;
  @override
  Future<List<String>> unreadableGenerations() async => const [];
  @override
  Future<void> removeUnreadable(String generation) async {}
}

final class _OfflineSessionSpy implements NavigationSessionRepository {
  final List<String> mutationCalls = <String>[];

  @override
  Future<NavigationSession> start({
    required int itineraryId,
    required String idempotencyKey,
  }) async => throw const NetworkFailure();
  @override
  Future<NavigationSession> getById(int sessionId) async =>
      throw const NetworkFailure();
  @override
  Future<NavigationSession> reachItem({
    required int sessionId,
    required int itemId,
    required DateTime occurredAt,
  }) async {
    mutationCalls.add('reach:$itemId');
    throw const NetworkFailure();
  }

  @override
  Future<NavigationSession> skipItem({
    required int sessionId,
    required int itemId,
    required DateTime occurredAt,
  }) async {
    mutationCalls.add('skip:$itemId');
    throw const NetworkFailure();
  }

  @override
  Future<NavigationSession> depart({
    required int sessionId,
    required DateTime occurredAt,
  }) async {
    mutationCalls.add('depart');
    throw const NetworkFailure();
  }

  @override
  Future<NavigationSession> complete(int sessionId) async {
    mutationCalls.add('complete');
    throw const NetworkFailure();
  }
}

final class _DeviceScriptedLocationTracker
    implements NavigationLocationTracker {
  final _controller = StreamController<NavigationPosition>.broadcast();

  void emit(NavigationPosition pos) => _controller.add(pos);
  Future<void> dispose() => _controller.close();

  @override
  Future<NavigationLocationAccess> ensureAccess() async =>
      NavigationLocationAccess.granted;

  @override
  Stream<NavigationPosition> watchPosition() => _controller.stream;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}
