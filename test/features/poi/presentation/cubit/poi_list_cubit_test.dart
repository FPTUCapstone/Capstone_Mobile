import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_category_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_location.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_discovery_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_favorite_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_location_service.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_location_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_pois_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/poi_discovery_use_cases.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/set_poi_favorite_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_state.dart';

void main() {
  group('PoiListCubit original tests', () {
    blocTest<PoiListCubit, PoiListState>(
      'appends the next page and removes duplicate ids',
      build: () => PoiListCubit(getPois: GetPoisUseCase(_PagingRepository())),
      act: (cubit) async {
        await cubit.loadInitial();
        await cubit.loadNextPage();
      },
      verify: (cubit) {
        expect(cubit.state.items.map((item) => item.id), [1, 2]);
        expect(cubit.state.page, 2);
      },
    );

    blocTest<PoiListCubit, PoiListState>(
      'keeps valid results when a validation failure occurs',
      build: () =>
          PoiListCubit(getPois: GetPoisUseCase(_ValidationRepository())),
      act: (cubit) async {
        await cubit.loadInitial();
        await cubit.submitSearch('invalid');
      },
      verify: (cubit) {
        expect(cubit.state.items, hasLength(1));
        expect(cubit.state.validationFailure, isA<ValidationFailure>());
      },
    );

    blocTest<PoiListCubit, PoiListState>(
      'resetFilters clears submitted filters and returns to the first page',
      build: () => PoiListCubit(getPois: GetPoisUseCase(_PagingRepository())),
      act: (cubit) async {
        await cubit.loadInitial();
        await cubit.submitSearch('Sơn Trà');
        await cubit.selectCategory(3);
        await cubit.setOpenNow(true);
        await cubit.setSort(PoiSort.rating);
        await cubit.resetFilters();
      },
      verify: (cubit) {
        expect(cubit.state.query, const PoiQuery());
        expect(cubit.state.page, 1);
      },
    );
  });

  group('P1-01 Lifecycle (Prevent emit after close)', () {
    test(
      'close while initial loading is pending does not throw on completion',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.loadInitial());
        expect(repo.calls, hasLength(1));

        await cubit.close();
        expect(cubit.isClosed, isTrue);

        expect(
          () => repo.calls[0].completer.complete(_resultFor([_poi(1, 'A')])),
          returnsNormally,
        );
      },
    );

    test(
      'close while request is pending does not throw on error completion',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.loadInitial());
        expect(repo.calls, hasLength(1));

        await cubit.close();
        expect(cubit.isClosed, isTrue);

        expect(
          () => repo.calls[0].completer.completeError(
            const ServerFailure('Network error'),
          ),
          returnsNormally,
        );
      },
    );

    test(
      'close while loadNextPage is pending does not throw on completion',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.loadInitial());
        repo.calls[0].completer.complete(
          _resultFor([_poi(1, 'A')], totalPages: 2),
        );
        await pumpEventQueue();

        unawaited(cubit.loadNextPage());
        expect(repo.calls, hasLength(2));

        await cubit.close();
        expect(cubit.isClosed, isTrue);

        expect(
          () => repo.calls[1].completer.complete(
            _resultFor([_poi(2, 'B')], page: 2, totalPages: 2),
          ),
          returnsNormally,
        );
      },
    );

    test(
      'close while loadNextPage is pending does not throw on error',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.loadInitial());
        repo.calls[0].completer.complete(
          _resultFor([_poi(1, 'A')], totalPages: 2),
        );
        await pumpEventQueue();

        unawaited(cubit.loadNextPage());
        expect(repo.calls, hasLength(2));

        await cubit.close();
        expect(cubit.isClosed, isTrue);

        expect(
          () => repo.calls[1].completer.completeError(
            const ServerFailure('Page load error'),
          ),
          returnsNormally,
        );
      },
    );

    test(
      'close while requestLocation is fetching GPS does not throw on completion',
      () async {
        final repo = _ControlledPoiRepository();
        final locationService = _ControlledLocationService();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(repo),
          getLocation: GetPoiLocationUseCase(locationService),
        );

        unawaited(cubit.requestLocation());
        expect(locationService.calls, hasLength(1));

        await cubit.close();
        expect(cubit.isClosed, isTrue);

        expect(
          () => locationService.calls[0].complete(
            const PoiLocation(latitude: 16.0, longitude: 108.0),
          ),
          returnsNormally,
        );
      },
    );

    test(
      'close while requestLocation is fetching GPS does not throw on location error',
      () async {
        final repo = _ControlledPoiRepository();
        final locationService = _ControlledLocationService();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(repo),
          getLocation: GetPoiLocationUseCase(locationService),
        );

        unawaited(cubit.requestLocation());
        expect(locationService.calls, hasLength(1));

        await cubit.close();
        expect(cubit.isClosed, isTrue);

        expect(
          () => locationService.calls[0].completeError(
            const LocationPermissionFailure('GPS Denied'),
          ),
          returnsNormally,
        );
      },
    );
  });

  group('P1-02 Latest-request-wins Concurrency', () {
    test(
      'concurrent filter: category selection supersedes pending initial request',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.loadInitial());
        expect(repo.calls, hasLength(1));

        unawaited(cubit.selectCategory(2));
        expect(repo.calls, hasLength(2));
        expect(repo.calls[1].query.categoryId, 2);

        // Complete initial request (older) with Item A
        repo.calls[0].completer.complete(_resultFor([_poi(1, 'Initial Item')]));
        await pumpEventQueue();

        // State should NOT have initial item because newer request is in flight
        expect(cubit.state.items, isEmpty);
        expect(cubit.state.query.categoryId, 2);

        // Complete category request (newer) with Item B
        repo.calls[1].completer.complete(
          _resultFor([_poi(2, 'Category 2 Item', categoryId: 2)]),
        );
        await pumpEventQueue();

        expect(cubit.state.items.map((i) => i.id), [2]);
        expect(cubit.state.query.categoryId, 2);
        expect(cubit.state.status, PoiListStatus.success);

        await cubit.close();
      },
    );

    test(
      'rapid interactions: Category A -> B -> C in any completion order preserves C',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.selectCategory(1));
        unawaited(cubit.selectCategory(2));
        unawaited(cubit.selectCategory(3));
        expect(repo.calls, hasLength(3));

        // Complete in reverse: C first, then B, then A
        repo.calls[2].completer.complete(
          _resultFor([_poi(3, 'Cat 3', categoryId: 3)]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [3]);
        expect(cubit.state.query.categoryId, 3);

        repo.calls[1].completer.complete(
          _resultFor([_poi(2, 'Cat 2', categoryId: 2)]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [3]);

        repo.calls[0].completer.complete(
          _resultFor([_poi(1, 'Cat 1', categoryId: 1)]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [3]);

        await cubit.close();
      },
    );

    test(
      'rapid interactions: Search A -> Search B completes B as authoritative',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.submitSearch('Da Nang'));
        unawaited(cubit.submitSearch('Hoi An'));
        expect(repo.calls, hasLength(2));

        // Complete A last
        repo.calls[1].completer.complete(
          _resultFor([_poi(20, 'Hoi An Ancient Town')]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [20]);
        expect(cubit.state.query.search, 'Hoi An');

        repo.calls[0].completer.complete(
          _resultFor([_poi(10, 'Dragon Bridge')]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [20]);
        expect(cubit.state.query.search, 'Hoi An');

        await cubit.close();
      },
    );

    test(
      'rapid interactions: Search -> Sort completes with sort applied',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.submitSearch('Hue'));
        unawaited(cubit.setSort(PoiSort.rating));
        expect(repo.calls, hasLength(2));

        repo.calls[0].completer.complete(_resultFor([_poi(1, 'Hue Unsorted')]));
        await pumpEventQueue();
        expect(cubit.state.query.sort, PoiSort.rating);

        repo.calls[1].completer.complete(
          _resultFor([_poi(2, 'Hue Top Rated')]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [2]);
        expect(cubit.state.query.sort, PoiSort.rating);

        await cubit.close();
      },
    );

    test(
      'rapid interactions: Refresh -> Category change preserves Category results',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.refresh());
        unawaited(cubit.selectCategory(4));
        expect(repo.calls, hasLength(2));

        repo.calls[0].completer.complete(
          _resultFor([_poi(1, 'Refreshed All')]),
        );
        await pumpEventQueue();
        expect(cubit.state.items, isEmpty);

        repo.calls[1].completer.complete(
          _resultFor([_poi(4, 'Museum', categoryId: 4)]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [4]);
        expect(cubit.state.query.categoryId, 4);

        await cubit.close();
      },
    );

    test(
      'pagination -> new filter: obsolete page result is discarded and not appended',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        // Load page 1
        unawaited(cubit.loadInitial());
        repo.calls[0].completer.complete(
          _resultFor(
            [_poi(1, 'Item 1')],
            page: 1,
            totalPages: 3,
            totalCount: 3,
          ),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [1]);

        // Request page 2
        unawaited(cubit.loadNextPage());
        expect(repo.calls, hasLength(2));
        expect(repo.calls[1].query.page, 2);

        // Before page 2 completes, user selects category 5
        unawaited(cubit.selectCategory(5));
        expect(repo.calls, hasLength(3));
        expect(repo.calls[2].query.categoryId, 5);

        // Page 2 of old query finishes
        repo.calls[1].completer.complete(
          _resultFor(
            [_poi(2, 'Item 2 (Old query page 2)')],
            page: 2,
            totalPages: 3,
          ),
        );
        await pumpEventQueue();
        expect(cubit.state.items, [_poi(1, 'Item 1')]);

        // Category 5 finishes
        repo.calls[2].completer.complete(
          _resultFor(
            [_poi(50, 'Cat 5 Item', categoryId: 5)],
            page: 1,
            totalPages: 1,
          ),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [50]);
        expect(cubit.state.query.categoryId, 5);

        await cubit.close();
      },
    );

    test(
      'location request -> newer filter: location does not overwrite newer category',
      () async {
        final repo = _ControlledPoiRepository();
        final locationService = _ControlledLocationService();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(repo),
          getLocation: GetPoiLocationUseCase(locationService),
        );

        unawaited(cubit.requestLocation());
        expect(locationService.calls, hasLength(1));
        expect(cubit.state.isLocating, isTrue);

        // User selects category while GPS is searching
        unawaited(cubit.selectCategory(6));
        expect(repo.calls, hasLength(1));
        expect(cubit.state.isLocating, isFalse);

        // GPS finishes now
        locationService.calls[0].complete(
          const PoiLocation(latitude: 16.5, longitude: 108.5),
        );
        await pumpEventQueue();

        // Location request should be aborted, no new repo call for location
        expect(repo.calls, hasLength(1));
        expect(repo.calls[0].query.categoryId, 6);
        expect(repo.calls[0].query.originLatitude, isNull);

        // Category 6 finishes
        repo.calls[0].completer.complete(
          _resultFor([_poi(6, 'Cat 6 Item', categoryId: 6)]),
        );
        await pumpEventQueue();
        expect(cubit.state.items.map((i) => i.id), [6]);
        expect(cubit.state.query.categoryId, 6);

        await cubit.close();
      },
    );

    test(
      'error ordering: old request failure does not overwrite newer successful state',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.selectCategory(1));
        unawaited(cubit.selectCategory(2));
        expect(repo.calls, hasLength(2));

        // Newer request succeeds
        repo.calls[1].completer.complete(_resultFor([_poi(2, 'Cat 2')]));
        await pumpEventQueue();
        expect(cubit.state.status, PoiListStatus.success);
        expect(cubit.state.items.map((i) => i.id), [2]);

        // Older request fails
        repo.calls[0].completer.completeError(
          const ServerFailure('Timeout on Request 1'),
        );
        await pumpEventQueue();

        // State must remain success with Request 2 items
        expect(cubit.state.status, PoiListStatus.success);
        expect(cubit.state.items.map((i) => i.id), [2]);
        expect(cubit.state.failure, isNull);

        await cubit.close();
      },
    );

    test(
      'error ordering: old request success does not overwrite newer failure state',
      () async {
        final repo = _ControlledPoiRepository();
        final cubit = PoiListCubit(getPois: GetPoisUseCase(repo));

        unawaited(cubit.selectCategory(1));
        unawaited(cubit.selectCategory(2));
        expect(repo.calls, hasLength(2));

        // Newer request fails
        repo.calls[1].completer.completeError(
          const ServerFailure('Server Error on Request 2'),
        );
        await pumpEventQueue();
        expect(cubit.state.status, PoiListStatus.failure);
        expect(cubit.state.failure?.message, 'Server Error on Request 2');

        // Older request succeeds
        repo.calls[0].completer.complete(_resultFor([_poi(1, 'Cat 1')]));
        await pumpEventQueue();

        // State must remain failure from Request 2
        expect(cubit.state.status, PoiListStatus.failure);
        expect(cubit.state.failure?.message, 'Server Error on Request 2');
        expect(cubit.state.items, isEmpty);

        await cubit.close();
      },
    );
  });

  group('Discovery sync, GPS city detection & quick favorites', () {
    test(
      'auto-detects nearby city on GPS when no manual city is selected',
      () async {
        final discovery = _StubDiscoveryRepository();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          getLocation: GetPoiLocationUseCase(
            _FixedLocationService(
              const PoiLocation(latitude: 16.0544, longitude: 108.2022),
            ),
          ),
          discoverPois: DiscoverPoisUseCase(discovery),
          getCities: GetPoiCitiesUseCase(discovery),
          getNearbyCity: GetNearbyPoiCityUseCase(discovery),
          getCategories: GetPoiCategoriesUseCase(discovery),
          getFavoriteStatuses: GetPoiFavoriteStatusesUseCase(discovery),
        );

        await cubit.loadInitial(isTraveler: true);
        await pumpEventQueue();
        expect(cubit.state.feed, PoiFeed.personalized);
        expect(cubit.state.favoriteIds, {1});

        await cubit.toggleLocation();
        expect(cubit.state.query.city, 'Đà Nẵng');
        expect(cubit.state.query.hasOrigin, isTrue);

        await cubit.toggleLocation();
        expect(cubit.state.query.hasOrigin, isFalse);

        await cubit.close();
      },
    );

    test(
      'jumps city filter to detected GPS city even when another city or all-cities was previously selected',
      () async {
        final discovery = _StubDiscoveryRepository();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          getLocation: GetPoiLocationUseCase(
            _FixedLocationService(
              const PoiLocation(latitude: 16.0544, longitude: 108.2022),
            ),
          ),
          discoverPois: DiscoverPoisUseCase(discovery),
          getCities: GetPoiCitiesUseCase(discovery),
          getNearbyCity: GetNearbyPoiCityUseCase(discovery),
        );

        await cubit.loadInitial(isTraveler: true);
        await cubit.selectCity('Hội An');
        expect(cubit.state.query.city, 'Hội An');

        final located = await cubit.requestLocation();
        expect(located, isTrue);
        expect(cubit.state.query.city, 'Đà Nẵng');
        expect(cubit.state.query.hasOrigin, isTrue);

        await cubit.selectCity('Hội An');
        expect(cubit.state.query.city, 'Hội An');

        await cubit.setFeed(PoiFeed.nearby);
        expect(cubit.state.feed, PoiFeed.nearby);
        expect(cubit.state.query.sort, PoiSort.distance);
        expect(cubit.state.query.city, 'Đà Nẵng');

        await cubit.close();
      },
    );

    test(
      'falls back to loaded cities when getNearbyCity fails',
      () async {
        final discovery = _StubDiscoveryRepository()..failNearbyCity = true;
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          getLocation: GetPoiLocationUseCase(
            _FixedLocationService(
              const PoiLocation(latitude: 16.0544, longitude: 108.2022),
            ),
          ),
          discoverPois: DiscoverPoisUseCase(discovery),
          getCities: GetPoiCitiesUseCase(discovery),
          getNearbyCity: GetNearbyPoiCityUseCase(discovery),
        );

        await cubit.loadInitial(isTraveler: true);
        await pumpEventQueue();
        await cubit.selectCity(null);

        final located = await cubit.requestLocation();
        expect(located, isTrue);
        expect(cubit.state.query.city, 'Đà Nẵng');

        await cubit.close();
      },
    );

    test(
      'toggleFavorite updates optimistically and rolls back on failure',
      () async {
        final discovery = _StubDiscoveryRepository();
        final favorites = _StubFavoriteRepository()..shouldFail = true;
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          discoverPois: DiscoverPoisUseCase(discovery),
          getFavoriteStatuses: GetPoiFavoriteStatusesUseCase(discovery),
          setFavorite: SetPoiFavoriteUseCase(favorites),
        );

        await cubit.loadInitial(isTraveler: true);
        await pumpEventQueue();
        expect(cubit.state.favoriteIds, {1});

        await cubit.toggleFavorite(1);
        expect(cubit.state.favoriteIds, {1});
        expect(cubit.state.favoriteErrorMessage, 'Không thể lưu yêu thích');

        await cubit.close();
      },
    );

    test(
      'syncs sort with discovery feeds and switches off personalized on explicit sort',
      () async {
        final discovery = _StubDiscoveryRepository();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          getLocation: GetPoiLocationUseCase(
            _FixedLocationService(
              const PoiLocation(latitude: 16.0544, longitude: 108.2022),
            ),
          ),
          discoverPois: DiscoverPoisUseCase(discovery),
        );

        await cubit.loadInitial(isTraveler: true);
        expect(cubit.state.feed, PoiFeed.personalized);
        expect(cubit.state.query.sort, PoiSort.popular);
        expect(cubit.state.hasActiveFilters, isFalse);

        await cubit.setFeed(PoiFeed.popular);
        expect(cubit.state.feed, PoiFeed.popular);
        expect(cubit.state.query.sort, PoiSort.popular);

        await cubit.setFeed(PoiFeed.nearby);
        expect(cubit.state.feed, PoiFeed.nearby);
        expect(cubit.state.query.sort, PoiSort.distance);
        expect(cubit.state.query.hasOrigin, isTrue);

        await cubit.setMaxDistanceKm(5);
        expect(cubit.state.query.maxDistanceKm, 5);
        await cubit.setMaxDistanceKm(null);
        expect(cubit.state.query.maxDistanceKm, isNull);

        await cubit.setFeed(PoiFeed.personalized);
        await cubit.setSort(PoiSort.rating);
        expect(cubit.state.feed, PoiFeed.popular);
        expect(cubit.state.query.sort, PoiSort.rating);

        await cubit.applyFilters(
          openNow: true,
          categoryId: 2,
          maxDistanceKm: 10,
          sort: PoiSort.popular,
        );
        expect(cubit.state.query.openNow, isTrue);
        expect(cubit.state.query.categoryId, 2);
        expect(cubit.state.query.maxDistanceKm, 10);
        expect(cubit.state.filterSheetCount, 3);
        expect(
          discovery.calledFeeds,
          everyElement(isIn([PoiFeed.personalized, PoiFeed.favorites])),
        );

        await cubit.close();
      },
    );

    test(
      'un-favoriting on favorites feed removes item immediately and rolls back on failure',
      () async {
        final discovery = _StubDiscoveryRepository();
        final favorites = _StubFavoriteRepository();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          discoverPois: DiscoverPoisUseCase(discovery),
          setFavorite: SetPoiFavoriteUseCase(favorites),
        );

        await cubit.loadInitial(isTraveler: true);
        await cubit.setFeed(PoiFeed.favorites);
        expect(cubit.state.items.map((item) => item.id), [1]);
        expect(cubit.state.favoriteIds, contains(1));

        // Failure restores both favoriteIds and items/totalCount
        favorites.shouldFail = true;
        await cubit.toggleFavorite(1);
        expect(cubit.state.items.map((item) => item.id), [1]);
        expect(cubit.state.totalCount, 1);
        expect(cubit.state.favoriteIds, contains(1));

        // Success removes item from favorites list immediately
        favorites.shouldFail = false;
        await cubit.toggleFavorite(1);
        expect(cubit.state.items, isEmpty);
        expect(cubit.state.totalCount, 0);
        expect(cubit.state.favoriteIds, isNot(contains(1)));

        await cubit.close();
      },
    );

    test(
      'guest loadInitial defaults to popular sort with no active filters',
      () async {
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
        );

        await cubit.loadInitial();

        expect(cubit.state.query.sort, PoiSort.popular);
        expect(cubit.state.defaultSort, PoiSort.popular);
        expect(cubit.state.hasActiveFilters, isFalse);

        await cubit.close();
      },
    );

    test(
      'favorites tab does not count as an active filter and resetFilters keeps favorites tab',
      () async {
        final discovery = _StubDiscoveryRepository();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          discoverPois: DiscoverPoisUseCase(discovery),
        );

        await cubit.loadInitial(isTraveler: true);
        await cubit.setFeed(PoiFeed.favorites);
        expect(cubit.state.feed, PoiFeed.favorites);
        expect(cubit.state.hasActiveFilters, isFalse);

        await cubit.selectCity('Đà Nẵng');
        expect(cubit.state.hasActiveFilters, isTrue);

        await cubit.resetFilters();
        expect(cubit.state.feed, PoiFeed.favorites);
        expect(cubit.state.query.city, isNull);
        expect(cubit.state.hasActiveFilters, isFalse);

        await cubit.close();
      },
    );

    test(
      'setFeed(nearby) switches tab immediately while locating and restores previous feed on failure',
      () async {
        final discovery = _StubDiscoveryRepository();
        final locationCompleter = Completer<PoiLocation>();
        final cubit = PoiListCubit(
          getPois: GetPoisUseCase(_PagingRepository()),
          getLocation: GetPoiLocationUseCase(
            _PendingLocationService(locationCompleter),
          ),
          discoverPois: DiscoverPoisUseCase(discovery),
        );

        await cubit.loadInitial(isTraveler: true);
        await cubit.setFeed(PoiFeed.favorites);
        expect(cubit.state.feed, PoiFeed.favorites);

        final pendingNearby = cubit.setFeed(PoiFeed.nearby);
        expect(cubit.state.feed, PoiFeed.nearby);
        expect(cubit.state.isLocating, isTrue);
        expect(cubit.state.status, PoiListStatus.loading);

        locationCompleter.completeError(
          const LocationPermissionFailure('Quyền vị trí bị từ chối.'),
        );
        await pendingNearby;

        expect(cubit.state.feed, PoiFeed.favorites);
        expect(cubit.state.isLocating, isFalse);
        expect(cubit.state.status, PoiListStatus.success);
        expect(cubit.state.locationMessage, 'Quyền vị trí bị từ chối.');

        await cubit.close();
      },
    );
  });

  group('"Không quan tâm" in Dành cho bạn', () {
    PoiListCubit build(
      _DismissDiscoveryRepository discovery, {
      bool withSender = true,
    }) => PoiListCubit(
      getPois: GetPoisUseCase(_PagingRepository()),
      discoverPois: DiscoverPoisUseCase(discovery),
      sendNotInterested: withSender
          ? SendPoiNotInterestedUseCase(discovery)
          : null,
    );

    List<int> ids(PoiListCubit cubit) =>
        cubit.state.items.map((item) => item.id).toList();

    test('hides the place at once and sends one dislike on confirm', () async {
      final discovery = _DismissDiscoveryRepository();
      final cubit = build(discovery);
      addTearDown(cubit.close);
      await cubit.loadInitial(isTraveler: true);
      expect(ids(cubit), [1, 2, 3]);

      expect(cubit.dismissNotInterested(2), isTrue);
      expect(ids(cubit), [1, 3]);
      expect(discovery.notInterested, isEmpty);

      await cubit.confirmNotInterested(2);
      await cubit.confirmNotInterested(2);
      expect(discovery.notInterested, [2]);
    });

    test('undo restores the place at its position and sends nothing', () async {
      final discovery = _DismissDiscoveryRepository();
      final cubit = build(discovery);
      await cubit.loadInitial(isTraveler: true);

      cubit.dismissNotInterested(2);
      cubit.undoNotInterested(2);
      expect(ids(cubit), [1, 2, 3]);

      await cubit.close();
      expect(discovery.notInterested, isEmpty);
    });

    test('a dismissed place stays hidden on refresh and later pages', () async {
      final discovery = _DismissDiscoveryRepository();
      final cubit = build(discovery);
      addTearDown(cubit.close);
      await cubit.loadInitial(isTraveler: true);

      cubit.dismissNotInterested(2);
      await cubit.confirmNotInterested(2);
      await cubit.refresh();
      expect(ids(cubit), [1, 3]);

      await cubit.loadNextPage();
      expect(ids(cubit), [1, 3, 4]);
    });

    test('a pending dismissal is sent when the cubit closes', () async {
      final discovery = _DismissDiscoveryRepository();
      final cubit = build(discovery);
      await cubit.loadInitial(isTraveler: true);

      cubit.dismissNotInterested(3);
      await cubit.close();
      await pumpEventQueue();

      expect(discovery.notInterested, [3]);
    });

    test('a failed request is ignored and the place stays hidden', () async {
      final discovery = _DismissDiscoveryRepository()..failSend = true;
      final cubit = build(discovery);
      addTearDown(cubit.close);
      await cubit.loadInitial(isTraveler: true);

      cubit.dismissNotInterested(1);
      await cubit.confirmNotInterested(1);

      expect(ids(cubit), [2, 3]);
      expect(cubit.state.failure, isNull);
    });

    test('does nothing outside Dành cho bạn or without the use case', () async {
      final discovery = _DismissDiscoveryRepository();
      final cubit = build(discovery);
      addTearDown(cubit.close);
      await cubit.loadInitial(isTraveler: true);
      await cubit.setFeed(PoiFeed.popular);
      expect(cubit.dismissNotInterested(1), isFalse);
      expect(ids(cubit), [1]);

      final withoutSender = build(discovery, withSender: false);
      addTearDown(withoutSender.close);
      await withoutSender.loadInitial(isTraveler: true);
      expect(withoutSender.dismissNotInterested(1), isFalse);
      expect(ids(withoutSender), [1, 2, 3]);
    });
  });
}

class _DismissDiscoveryRepository extends _StubDiscoveryRepository {
  final List<int> notInterested = [];
  bool failSend = false;

  @override
  Future<PagedPoiResult> discoverPois(
    PoiQuery query, {
    required PoiFeed feed,
  }) async => query.page == 1
      ? PagedPoiResult(
          page: 1,
          pageSize: 3,
          totalCount: 5,
          totalPages: 2,
          hasPreferences: true,
          personalizedCount: 3,
          items: [_poi(1, 'A'), _poi(2, 'B'), _poi(3, 'C')],
        )
      : PagedPoiResult(
          page: 2,
          pageSize: 3,
          totalCount: 5,
          totalPages: 2,
          hasPreferences: true,
          personalizedCount: 3,
          items: [_poi(2, 'B'), _poi(4, 'D')],
        );

  @override
  Future<void> sendNotInterested(int poiId) async {
    if (failSend) throw const ServerFailure('Không thể gửi phản hồi');
    notInterested.add(poiId);
  }
}

final class _PendingLocationService implements PoiLocationService {
  _PendingLocationService(this._completer);

  final Completer<PoiLocation> _completer;

  @override
  Future<PoiLocation> requestCurrentLocation() => _completer.future;
}

PagedPoiResult _resultFor(
  List<PoiSummary> items, {
  int page = 1,
  int totalPages = 1,
  int totalCount = 1,
}) {
  return PagedPoiResult(
    page: page,
    pageSize: 20,
    totalCount: totalCount,
    totalPages: totalPages,
    items: items,
  );
}

PoiSummary _poi(int id, String name, {int categoryId = 1}) {
  return PoiSummary(
    id: id,
    name: name,
    categoryId: categoryId,
    categoryName: 'Category $categoryId',
    latitude: 16.0 + id * 0.01,
    longitude: 108.0 + id * 0.01,
    indoorOutdoor: 'Outdoor',
    averageVisitDurationMinutes: 60,
    hasShelter: false,
    reviewCount: 0,
    isOpenNow: true,
  );
}

class _ControlledPoiRepository implements PoiRepository {
  final List<({PoiQuery query, Completer<PagedPoiResult> completer})> calls =
      [];

  @override
  Future<PagedPoiResult> getPois(PoiQuery query) {
    final completer = Completer<PagedPoiResult>();
    calls.add((query: query, completer: completer));
    return completer.future;
  }

  @override
  Future<PoiDetail> getPoiDetail(int id) => throw UnimplementedError();
}

class _ControlledLocationService implements PoiLocationService {
  final List<Completer<PoiLocation>> calls = [];

  @override
  Future<PoiLocation> requestCurrentLocation() {
    final completer = Completer<PoiLocation>();
    calls.add(completer);
    return completer.future;
  }
}

const _poi1 = PoiSummary(
  id: 1,
  name: 'A',
  categoryId: 1,
  categoryName: 'Beach',
  latitude: 16,
  longitude: 108,
  indoorOutdoor: 'Outdoor',
  averageVisitDurationMinutes: 60,
  hasShelter: false,
  reviewCount: 0,
  isOpenNow: true,
);

const _poi2 = PoiSummary(
  id: 2,
  name: 'B',
  categoryId: 1,
  categoryName: 'Beach',
  latitude: 16.1,
  longitude: 108.1,
  indoorOutdoor: 'Outdoor',
  averageVisitDurationMinutes: 60,
  hasShelter: false,
  reviewCount: 0,
  isOpenNow: false,
);

class _PagingRepository implements PoiRepository {
  @override
  Future<PagedPoiResult> getPois(PoiQuery query) async => query.page == 1
      ? const PagedPoiResult(
          page: 1,
          pageSize: 20,
          totalCount: 2,
          totalPages: 2,
          items: [_poi1],
        )
      : const PagedPoiResult(
          page: 2,
          pageSize: 20,
          totalCount: 2,
          totalPages: 2,
          items: [_poi1, _poi2],
        );

  @override
  Future<PoiDetail> getPoiDetail(int id) => throw UnimplementedError();
}

class _ValidationRepository implements PoiRepository {
  var calls = 0;

  @override
  Future<PagedPoiResult> getPois(PoiQuery query) async {
    if (calls++ == 0) {
      return const PagedPoiResult(
        page: 1,
        pageSize: 20,
        totalCount: 1,
        totalPages: 1,
        items: [_poi1],
      );
    }
    throw const ValidationFailure('Dữ liệu lọc không hợp lệ.');
  }

  @override
  Future<PoiDetail> getPoiDetail(int id) => throw UnimplementedError();
}

class _FixedLocationService implements PoiLocationService {
  const _FixedLocationService(this.location);
  final PoiLocation location;

  @override
  Future<PoiLocation> requestCurrentLocation() async => location;
}

class _StubDiscoveryRepository implements PoiDiscoveryRepository {
  final List<PoiFeed> calledFeeds = [];
  bool failNearbyCity = false;

  @override
  Future<PagedPoiResult> discoverPois(
    PoiQuery query, {
    required PoiFeed feed,
  }) async {
    calledFeeds.add(feed);
    return PagedPoiResult(
      page: query.page,
      pageSize: 20,
      totalCount: 1,
      totalPages: 1,
      hasPreferences: true,
      personalizedCount: 1,
      items: [_poi(1, 'Cầu Rồng')],
    );
  }

  @override
  Future<List<PoiCityOption>> getCities() async => const [
    PoiCityOption(
      city: 'Đà Nẵng',
      poiCount: 2454,
      centerLatitude: 16.0544,
      centerLongitude: 108.2022,
    ),
    PoiCityOption(
      city: 'Hội An',
      poiCount: 231,
      centerLatitude: 15.8801,
      centerLongitude: 108.338,
    ),
  ];

  @override
  Future<PoiCityOption?> getNearbyCity({
    required double latitude,
    required double longitude,
  }) async {
    if (failNearbyCity) {
      throw const ServerFailure('Không thể xác định thành phố');
    }
    return const PoiCityOption(
      city: 'Đà Nẵng',
      poiCount: 2454,
      centerLatitude: 16.0544,
      centerLongitude: 108.2022,
    );
  }

  @override
  Future<List<PoiCategoryOption>> getCategories() async => const [
    PoiCategoryOption(id: 1, name: 'Danh thắng', poiCount: 40),
  ];

  @override
  Future<Set<int>> getFavoriteStatuses(List<int> poiIds) async => {1};

  @override
  Future<void> sendNotInterested(int poiId) async {}
}

class _StubFavoriteRepository implements PoiFavoriteRepository {
  bool shouldFail = false;

  @override
  Future<bool> isFavorite(int poiId) async => false;

  @override
  Future<bool> setFavorite(int poiId, {required bool isFavorite}) async {
    if (shouldFail) {
      throw const ServerFailure('Không thể lưu yêu thích');
    }
    return isFavorite;
  }

  @override
  Future<PagedPoiResult> listFavorites({
    required int page,
    required int pageSize,
  }) => throw UnimplementedError();
}
