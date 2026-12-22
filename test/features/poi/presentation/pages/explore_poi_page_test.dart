import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:trip_mate_mobile/features/poi/presentation/pages/explore_poi_page.dart';

void main() {
  testWidgets('list and map remain usable at 320px with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cubit = PoiListCubit(getPois: GetPoisUseCase(_PageRepository()));
    addTearDown(cubit.close);
    await cubit.loadInitial();

    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            );
          },
          home: const ExplorePoiPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Khám phá miền Trung'), findsOneWidget);
    expect(find.byKey(const Key('poi-card-1')), findsOneWidget);
    final listException = tester.takeException();
    if (listException case final FlutterError error) {
      debugPrint(error.toStringDeep());
    }
    expect(listException, isNull);

    await tester.tap(find.widgetWithText(SegmentedButton<bool>, 'Bản đồ'));
    await tester.pumpAndSettle();

    expect(find.text('Bản đồ minh họa vị trí'), findsOneWidget);
    expect(find.text('Xem chi tiết'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'traveler uses city picker, unified filter sheet (including clearing radius), and quick favorite at 320px',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final discovery = _FakeDiscoveryRepository();
      final favorites = _FakeFavoriteRepository();
      final cubit = PoiListCubit(
        getPois: GetPoisUseCase(_PageRepository()),
        getLocation: GetPoiLocationUseCase(_FakeLocationService()),
        discoverPois: DiscoverPoisUseCase(discovery),
        getCities: GetPoiCitiesUseCase(discovery),
        getCategories: GetPoiCategoriesUseCase(discovery),
        getFavoriteStatuses: GetPoiFavoriteStatusesUseCase(discovery),
        setFavorite: SetPoiFavoriteUseCase(favorites),
      );
      addTearDown(cubit.close);
      await cubit.loadInitial(isTraveler: true);
      await cubit.requestLocation();

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return MediaQuery(
                data: media.copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              );
            },
            home: const ExplorePoiPage(isTraveler: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dành cho bạn'), findsOneWidget);
      expect(find.text('1 địa điểm phù hợp được xếp trước.'), findsOneWidget);
      expect(find.text('Phù hợp với sở thích thiên nhiên'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // GPS auto-detects Đà Nẵng from loaded cities; city picker bottom sheet
      // formats thousands and lets the user re-select Đà Nẵng.
      expect(cubit.state.query.city, 'Đà Nẵng');
      await tester.tap(find.byKey(const Key('poi-city-picker')));
      await tester.pumpAndSettle();
      expect(find.text('2.454 địa điểm'), findsOneWidget);
      final sheetCityOption = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Đà Nẵng'),
      );
      await tester.ensureVisible(sheetCityOption);
      await tester.tap(sheetCityOption);
      await tester.pumpAndSettle();
      expect(cubit.state.query.city, 'Đà Nẵng');

      // Search submit arrow dismisses keyboard focus
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Chợ Hàn');
      await tester.pump();
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.focusNode.hasFocus, isTrue);
      await tester.tap(find.byTooltip('Tìm kiếm'));
      await tester.pumpAndSettle();
      expect(editable.focusNode.hasFocus, isFalse);

      // Clear search, then Favorites tab does not show Xóa bộ lọc when no filters active
      await cubit.resetFilters();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Xóa bộ lọc'), findsNothing);
      await tester.tap(find.text('Dành cho bạn'));
      await tester.pumpAndSettle();

      // Unified Filter Bottom Sheet sets 5 km radius, then clears back to Mọi khoảng cách
      await tester.tap(find.byKey(const Key('poi-filter-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('5 km'));
      await tester.tap(find.text('5 km'));
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(cubit.state.query.maxDistanceKm, 5.0);

      await tester.tap(find.byKey(const Key('poi-filter-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mọi khoảng cách'));
      await tester.tap(find.text('Mọi khoảng cách'));
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(cubit.state.query.maxDistanceKm, isNull);

      // Quick favorite heart button toggles cleanly
      await tester.tap(find.byKey(const Key('poi-favorite-1')));
      await tester.pumpAndSettle();
      expect(favorites.saved[1], isTrue);
      expect(cubit.state.favoriteIds, contains(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('guest sees "Dành cho bạn" as an invitation to sign in', (
    tester,
  ) async {
    final cubit = PoiListCubit(getPois: GetPoisUseCase(_PageRepository()));
    addTearDown(cubit.close);
    await cubit.loadInitial();
    await _pumpExplore(tester, cubit, isTraveler: false);

    await tester.tap(find.text('Dành cho bạn'));
    await tester.pump();

    expect(find.text('Đăng nhập để nhận gợi ý theo sở thích.'), findsOneWidget);
    expect(find.widgetWithText(SnackBarAction, 'Đăng nhập'), findsOneWidget);
    expect(cubit.state.feed, PoiFeed.popular);
  });

  testWidgets('traveler without interests is invited to choose them', (
    tester,
  ) async {
    final discovery = _FakeDiscoveryRepository(hasPreferences: false);
    final cubit = _travelerCubit(discovery);
    addTearDown(cubit.close);
    await cubit.loadInitial(isTraveler: true);
    var opened = 0;
    await _pumpExplore(tester, cubit, onOpenPreferences: () async => opened++);

    expect(
      find.text('Chọn sở thích để nhận gợi ý phù hợp hơn.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Chọn sở thích'));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('travelers with interests do not see the preferences hint', (
    tester,
  ) async {
    final cubit = _travelerCubit(_FakeDiscoveryRepository());
    addTearDown(cubit.close);
    await cubit.loadInitial(isTraveler: true);
    await _pumpExplore(tester, cubit);

    expect(find.text('Chọn sở thích để nhận gợi ý phù hợp hơn.'), findsNothing);
  });

  testWidgets(
    '"Không quan tâm" hides the card, offers undo, then sends the dislike',
    (tester) async {
      final discovery = _FakeDiscoveryRepository();
      final cubit = _travelerCubit(discovery);
      addTearDown(cubit.close);
      await cubit.loadInitial(isTraveler: true);
      await _pumpExplore(tester, cubit);

      await tester.tap(find.byKey(const Key('poi-not-interested-1')));
      await tester.pump();
      expect(find.byKey(const Key('poi-card-1')), findsNothing);
      expect(find.text('Đã ẩn khỏi gợi ý.'), findsOneWidget);
      // Let the SnackBar finish sliding in before tapping its action.
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.widgetWithText(SnackBarAction, 'Hoàn tác'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('poi-card-1')), findsOneWidget);
      expect(discovery.notInterested, isEmpty);

      await tester.tap(find.byKey(const Key('poi-not-interested-1')));
      await tester.pump();
      // The five seconds start once the SnackBar has finished sliding in.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Đã ẩn khỏi gợi ý.'), findsNothing);
      expect(find.byKey(const Key('poi-card-1')), findsNothing);
      expect(discovery.notInterested, [1]);
    },
  );
}

PoiListCubit _travelerCubit(_FakeDiscoveryRepository discovery) => PoiListCubit(
  getPois: GetPoisUseCase(_PageRepository()),
  discoverPois: DiscoverPoisUseCase(discovery),
  getFavoriteStatuses: GetPoiFavoriteStatusesUseCase(discovery),
  sendNotInterested: SendPoiNotInterestedUseCase(discovery),
);

Future<void> _pumpExplore(
  WidgetTester tester,
  PoiListCubit cubit, {
  bool isTraveler = true,
  Future<void> Function()? onOpenPreferences,
}) async {
  await tester.pumpWidget(
    BlocProvider.value(
      value: cubit,
      child: MaterialApp(
        home: ExplorePoiPage(
          isTraveler: isTraveler,
          onOpenPreferences: onOpenPreferences,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeLocationService implements PoiLocationService {
  @override
  Future<PoiLocation> requestCurrentLocation() async =>
      const PoiLocation(latitude: 16.0544, longitude: 108.2022);
}

class _PageRepository implements PoiRepository {
  @override
  Future<PagedPoiResult> getPois(PoiQuery query) async {
    return const PagedPoiResult(
      page: 1,
      pageSize: 20,
      totalCount: 1,
      totalPages: 1,
      items: [
        PoiSummary(
          id: 1,
          name: 'Ngũ Hành Sơn (Marble Mountains)',
          categoryId: 3,
          categoryName: 'Di sản & Danh thắng',
          latitude: 16.0036,
          longitude: 108.263,
          indoorOutdoor: 'Mixed',
          averageVisitDurationMinutes: 90,
          hasShelter: true,
          averageRating: 4.8,
          reviewCount: 1284,
          distanceKm: 2.4,
          isOpenNow: true,
        ),
      ],
    );
  }

  @override
  Future<PoiDetail> getPoiDetail(int id) => throw UnimplementedError();
}

class _FakeDiscoveryRepository implements PoiDiscoveryRepository {
  _FakeDiscoveryRepository({this.hasPreferences = true});

  final bool hasPreferences;
  final List<int> notInterested = [];

  @override
  Future<void> sendNotInterested(int poiId) async => notInterested.add(poiId);

  @override
  Future<PagedPoiResult> discoverPois(
    PoiQuery query, {
    required PoiFeed feed,
  }) async {
    return PagedPoiResult(
      page: 1,
      pageSize: 20,
      totalCount: 1,
      totalPages: 1,
      hasPreferences: hasPreferences,
      personalizedCount: hasPreferences ? 1 : 0,
      items: const [
        PoiSummary(
          id: 1,
          name: 'Ngũ Hành Sơn (Marble Mountains)',
          categoryId: 3,
          categoryName: 'Di sản & Danh thắng',
          latitude: 16.0036,
          longitude: 108.263,
          indoorOutdoor: 'Mixed',
          averageVisitDurationMinutes: 90,
          hasShelter: true,
          averageRating: 4.8,
          reviewCount: 1284,
          distanceKm: 2.4,
          isOpenNow: true,
          city: 'Đà Nẵng',
          recommendationReason: 'Phù hợp với sở thích thiên nhiên',
        ),
      ],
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
  ];

  @override
  Future<PoiCityOption?> getNearbyCity({
    required double latitude,
    required double longitude,
  }) async => null;

  @override
  Future<List<PoiCategoryOption>> getCategories() async => const [
    PoiCategoryOption(id: 3, name: 'Di sản & Danh thắng', poiCount: 45),
  ];

  @override
  Future<Set<int>> getFavoriteStatuses(List<int> poiIds) async => const {};
}

class _FakeFavoriteRepository implements PoiFavoriteRepository {
  final Map<int, bool> saved = {};

  @override
  Future<bool> isFavorite(int poiId) async => saved[poiId] ?? false;

  @override
  Future<bool> setFavorite(int poiId, {required bool isFavorite}) async {
    saved[poiId] = isFavorite;
    return isFavorite;
  }

  @override
  Future<PagedPoiResult> listFavorites({
    required int page,
    required int pageSize,
  }) => throw UnimplementedError();
}
