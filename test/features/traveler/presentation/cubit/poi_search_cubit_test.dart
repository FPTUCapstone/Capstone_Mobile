import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_state.dart';

void main() {
  blocTest<PoiSearchCubit, PoiSearchState>(
    'uses the device location only after the traveler requests it',
    build: () => PoiSearchCubit(
      locationService: _LocationService(),
      repository: _PoiRepository(),
    ),
    act: (cubit) => cubit.useCurrentLocation(),
    expect: () => const [
      PoiSearchState.locating(),
      PoiSearchState.locationReady(
        DeviceLocation(latitude: 16.0544, longitude: 108.2022),
      ),
    ],
  );

  test('asks every page and the favorites for the trip day (DN-01)', () async {
    final repository = _VisitDateRepository();
    final cubit = PoiSearchCubit(
      locationService: _LocationService(),
      repository: repository,
    );
    final monday = DateTime(2026, 12, 28, 8);

    await cubit.search(query: 'bảo tàng', visitDate: monday);
    await cubit.loadMore();
    await cubit.loadFavorites(visitDate: monday);
    await cubit.search(query: 'bảo tàng');

    expect(repository.visitDates, [monday, monday, monday, null]);
    await cubit.close();
  });

  test('reports a failure when no location fix arrives in time', () async {
    final locationService = _ControlledLocationService();
    final cubit = PoiSearchCubit(
      locationService: locationService,
      repository: _PoiRepository(),
    );

    final locating = cubit.useCurrentLocation();
    locationService.completer.completeError(TimeoutException('no fix'));
    await locating;

    expect(cubit.state.status, PoiSearchStatus.failure);
    expect(
      cubit.state.message,
      'Không thể xác định vị trí hiện tại của bạn. Vui lòng chọn một địa điểm.',
    );
    await cubit.close();
  });

  test('does not emit a late GPS result after the cubit is closed', () async {
    final locationService = _ControlledLocationService();
    final cubit = PoiSearchCubit(
      locationService: locationService,
      repository: _PoiRepository(),
    );

    final locating = cubit.useCurrentLocation();
    await cubit.close();
    locationService.completer.complete(
      const DeviceLocation(latitude: 16.0544, longitude: 108.2022),
    );
    await locating;

    expect(cubit.state.status, PoiSearchStatus.locating);
  });

  test('ignores GPS completion after a newer POI search', () async {
    final locationService = _ControlledLocationService();
    final repository = _ControlledPoiRepository();
    final cubit = PoiSearchCubit(
      locationService: locationService,
      repository: repository,
    );

    final locating = cubit.useCurrentLocation();
    final search = cubit.search(query: 'newer');
    repository.complete('newer', [
      const SelectablePoi(
        id: 2,
        name: 'Newer result',
        latitude: 16,
        longitude: 108,
        averageVisitDurationMinutes: 30,
        openingHoursKnown: true,
        hasShelter: true,
      ),
    ]);
    await search;
    locationService.completer.complete(
      const DeviceLocation(latitude: 16.0544, longitude: 108.2022),
    );
    await locating;

    expect(cubit.state.status, PoiSearchStatus.ready);
    expect(cubit.state.results.single.name, 'Newer result');
    await cubit.close();
  });

  test(
    'ignores an older search result that completes after the latest query',
    () async {
      final repository = _ControlledPoiRepository();
      final cubit = PoiSearchCubit(
        locationService: _LocationService(),
        repository: repository,
      );

      final first = cubit.search(query: 'first');
      final second = cubit.search(query: 'second');
      repository.complete('second', [
        const SelectablePoi(
          id: 2,
          name: 'Second result',
          latitude: 16,
          longitude: 108,
          averageVisitDurationMinutes: 30,
          openingHoursKnown: true,
          hasShelter: true,
        ),
      ]);
      await second;
      repository.complete('first', [
        const SelectablePoi(
          id: 1,
          name: 'Stale result',
          latitude: 16,
          longitude: 108,
          averageVisitDurationMinutes: 30,
          openingHoursKnown: true,
          hasShelter: true,
        ),
      ]);
      await first;

      expect(cubit.state.results.single.name, 'Second result');
      await cubit.close();
    },
  );

  blocTest<PoiSearchCubit, PoiSearchState>(
    'searches without coordinates when location is unavailable',
    build: () => PoiSearchCubit(
      locationService: _LocationService(),
      repository: _PoiRepository(),
    ),
    act: (cubit) => cubit.search(query: 'Cham'),
    expect: () => [
      const PoiSearchState.searching(scope: PoiSearchScope()),
      isA<PoiSearchState>()
          .having((state) => state.status, 'status', PoiSearchStatus.ready)
          .having((state) => state.scope, 'scope', const PoiSearchScope())
          .having((state) => state.results, 'results', hasLength(1)),
    ],
  );

  test('prepareScope resets state when scope changes', () async {
    final repository = _PoiRepository();
    final cubit = PoiSearchCubit(
      locationService: _LocationService(),
      repository: repository,
    );

    await cubit.search(query: 'Cham');
    expect(cubit.state.status, PoiSearchStatus.ready);
    expect(cubit.state.results, isNotEmpty);

    cubit.prepareScope(
      near: const DeviceLocation(latitude: 16.0, longitude: 108.2),
      radiusKm: 10,
    );

    expect(cubit.state.status, PoiSearchStatus.initial);
    expect(cubit.state.results, isEmpty);
    expect(
      cubit.state.scope,
      const PoiSearchScope(latitude: 16.0, longitude: 108.2, radiusKm: 10),
    );
    await cubit.close();
  });

  test(
    'searching around a place without a radius leaves radiusKm null for unlimited search',
    () async {
      final repository = _PoiRepository();
      final cubit = PoiSearchCubit(
        locationService: _LocationService(),
        repository: repository,
      );

      await cubit.search(
        query: 'Hue',
        near: const DeviceLocation(latitude: 16.0544, longitude: 108.2022),
      );

      expect(repository.lastRadiusKm, isNull);
      expect(cubit.state.scope?.radiusKm, isNull);
      expect(repository.lastExcludeFoodAndDrink, isFalse);
      await cubit.close();
    },
  );

  test('must-see searches leave restaurants out', () async {
    final repository = _PoiRepository();
    final cubit = PoiSearchCubit(
      locationService: _LocationService(),
      repository: repository,
    );
    addTearDown(cubit.close);

    await cubit.search(query: 'Museum', excludeFoodAndDrink: true);

    expect(repository.lastExcludeFoodAndDrink, isTrue);
  });

  test(
    'appends the next POI page and keeps the accommodation filter',
    () async {
      final repository = _PagedPoiRepository();
      final cubit = PoiSearchCubit(
        locationService: _LocationService(),
        repository: repository,
      );

      await cubit.search(query: 'Da Nang', excludeAccommodation: true);
      await cubit.loadMore();

      expect(repository.pages, [1, 2]);
      expect(repository.excludeAccommodationByPage, [true, true]);
      expect(cubit.state.scope?.excludeAccommodation, isTrue);
      expect(cubit.state.results.map((poi) => poi.id), [1, 2]);
      expect(cubit.state.totalCount, 2);
      await cubit.close();
    },
  );

  test(
    'loadFavorites requests favoritesOnly without radius and exposes hiddenFavoriteCount',
    () async {
      final repository = _FavoritesPoiRepository();
      final cubit = PoiSearchCubit(
        locationService: _LocationService(),
        repository: repository,
      );
      addTearDown(cubit.close);

      await cubit.loadFavorites(
        near: const DeviceLocation(latitude: 16.06, longitude: 108.22),
        excludeAccommodation: true,
      );

      expect(repository.calls.single.favoritesOnly, isTrue);
      expect(repository.calls.single.radiusKm, isNull);
      expect(repository.calls.single.pageSize, 20);
      expect(repository.calls.single.excludeAccommodation, isTrue);
      expect(cubit.state.favoritesStatus, PoiSearchStatus.ready);
      expect(cubit.state.favorites.map((p) => p.id), [1, 2]);
      expect(cubit.state.favoritesTotalCount, 3);
      expect(cubit.state.hiddenFavoriteCount, 1);

      await cubit.loadMoreFavorites();
      expect(repository.calls, hasLength(2));
      expect(repository.calls.last.page, 2);
      expect(cubit.state.favorites.map((p) => p.id), [1, 2, 3]);
    },
  );

  test('loadFavorites failure sets favoritesStatus failure cleanly', () async {
    final cubit = PoiSearchCubit(
      locationService: _LocationService(),
      repository: _FavoritesPoiRepository(shouldFail: true),
    );
    addTearDown(cubit.close);

    await cubit.loadFavorites();

    expect(cubit.state.favoritesStatus, PoiSearchStatus.failure);
    expect(cubit.state.favoritesMessage, isNotNull);
  });
}

final class _LocationService implements DeviceLocationService {
  @override
  Future<DeviceLocation> getCurrentLocation() async =>
      const DeviceLocation(latitude: 16.0544, longitude: 108.2022);

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.always;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.always;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

final class _ControlledLocationService implements DeviceLocationService {
  final completer = Completer<DeviceLocation>();

  @override
  Future<DeviceLocation> getCurrentLocation() => completer.future;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.always;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.always;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

final class _VisitDateRepository implements PointOfInterestRepository {
  final visitDates = <DateTime?>[];

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    visitDates.add(visitDate);
    return SelectablePoiSearchResult(
      items: [
        SelectablePoi(
          id: page,
          name: 'POI $page',
          latitude: 16,
          longitude: 108,
          averageVisitDurationMinutes: 30,
          openingHoursKnown: true,
          hasShelter: true,
        ),
      ],
      totalCount: 2,
    );
  }
}

final class _PoiRepository implements PointOfInterestRepository {
  int? lastRadiusKm;
  bool? lastExcludeFoodAndDrink;

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    lastRadiusKm = radiusKm;
    lastExcludeFoodAndDrink = excludeFoodAndDrink;
    return const SelectablePoiSearchResult(
      items: [
        SelectablePoi(
          id: 1,
          name: 'Cham Museum',
          latitude: 16.0,
          longitude: 108.2,
          averageVisitDurationMinutes: 90,
          openingHoursKnown: true,
          hasShelter: true,
        ),
      ],
      totalCount: 1,
    );
  }
}

final class _ControlledPoiRepository implements PointOfInterestRepository {
  final _completers = <String, Completer<SelectablePoiSearchResult>>{};

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) => (_completers[query ?? ''] ??= Completer<SelectablePoiSearchResult>())
      .future;

  void complete(String query, List<SelectablePoi> results) {
    _completers[query]!.complete(
      SelectablePoiSearchResult(items: results, totalCount: results.length),
    );
  }
}

final class _PagedPoiRepository implements PointOfInterestRepository {
  final pages = <int>[];
  final excludeAccommodationByPage = <bool>[];

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    pages.add(page);
    excludeAccommodationByPage.add(excludeAccommodation);
    return SelectablePoiSearchResult(
      items: [
        SelectablePoi(
          id: page,
          name: 'POI $page',
          latitude: 16,
          longitude: 108,
          averageVisitDurationMinutes: 30,
          openingHoursKnown: true,
          hasShelter: true,
        ),
      ],
      totalCount: 2,
    );
  }
}

final class _FavoritesPoiRepository implements PointOfInterestRepository {
  _FavoritesPoiRepository({this.shouldFail = false});

  final bool shouldFail;
  final calls =
      <
        ({
          int page,
          int pageSize,
          int? radiusKm,
          bool excludeAccommodation,
          bool favoritesOnly,
        })
      >[];

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    calls.add((
      page: page,
      pageSize: pageSize,
      radiusKm: radiusKm,
      excludeAccommodation: excludeAccommodation,
      favoritesOnly: favoritesOnly,
    ));
    if (shouldFail) throw Exception('network error');
    final items = page == 1
        ? const [
            SelectablePoi(
              id: 1,
              name: 'Fav 1',
              latitude: 16.06,
              longitude: 108.22,
              averageVisitDurationMinutes: 45,
              openingHoursKnown: true,
              hasShelter: false,
            ),
            SelectablePoi(
              id: 2,
              name: 'Fav 2',
              latitude: 16.07,
              longitude: 108.23,
              averageVisitDurationMinutes: 60,
              openingHoursKnown: true,
              hasShelter: true,
            ),
          ]
        : const [
            SelectablePoi(
              id: 3,
              name: 'Fav 3',
              latitude: 15.88,
              longitude: 108.33,
              averageVisitDurationMinutes: 90,
              openingHoursKnown: true,
              hasShelter: false,
            ),
          ];
    return SelectablePoiSearchResult(
      items: items,
      totalCount: 3,
      hiddenFavoriteCount: 1,
    );
  }
}
