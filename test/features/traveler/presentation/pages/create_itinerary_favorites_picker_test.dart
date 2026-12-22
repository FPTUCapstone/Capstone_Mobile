import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/create_itinerary_page.dart';

void main() {
  const baNa = SelectablePoi(
    id: 101,
    name: 'Bà Nà',
    categoryName: 'Theme park',
    latitude: 15.9977,
    longitude: 107.9881,
    averageVisitDurationMinutes: 180,
    openingHoursKnown: true,
    hasShelter: false,
  );
  const cauRong = SelectablePoi(
    id: 102,
    name: 'Cầu Rồng',
    categoryName: 'Culture',
    latitude: 16.0611,
    longitude: 108.2300,
    averageVisitDurationMinutes: 30,
    openingHoursKnown: true,
    hasShelter: false,
  );
  const hoiAn = SelectablePoi(
    id: 103,
    name: 'Hội An',
    categoryName: 'Heritage',
    latitude: 15.8770,
    longitude: 108.3261,
    averageVisitDurationMinutes: 120,
    openingHoursKnown: true,
    hasShelter: false,
  );
  const choHan = SelectablePoi(
    id: 104,
    name: 'Chợ Hàn',
    categoryName: 'Market',
    latitude: 16.0686,
    longitude: 108.2248,
    averageVisitDurationMinutes: 45,
    openingHoursKnown: true,
    hasShelter: true,
  );
  const myKhe = SelectablePoi(
    id: 105,
    name: 'Mỹ Khê',
    categoryName: 'Beach',
    latitude: 16.0699,
    longitude: 108.2460,
    averageVisitDurationMinutes: 60,
    openingHoursKnown: true,
    hasShelter: false,
  );
  const linhUng = SelectablePoi(
    id: 106,
    name: 'Chùa Linh Ứng',
    categoryName: 'Temple',
    latitude: 16.0996,
    longitude: 108.2770,
    averageVisitDurationMinutes: 60,
    openingHoursKnown: true,
    hasShelter: false,
  );
  const apec = SelectablePoi(
    id: 201,
    name: 'Công viên APEC',
    categoryName: 'Park',
    latitude: 16.0581,
    longitude: 108.2233,
    averageVisitDurationMinutes: 45,
    openingHoursKnown: true,
    hasShelter: false,
  );

  Future<void> scrollToFavorite(WidgetTester tester, int poiId) async {
    final finder = find.byKey(Key('fav-item-$poiId'));
    final listScrollable = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Scrollable),
    );
    if (finder.evaluate().isEmpty) {
      await tester.drag(listScrollable, const Offset(0, 1000));
      await tester.pumpAndSettle();
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          finder,
          120,
          scrollable: listScrollable,
        );
      }
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapFavoriteItem(WidgetTester tester, int poiId) async {
    await scrollToFavorite(tester, poiId);
    await tester.tap(find.byKey(Key('fav-item-$poiId')));
    await tester.pumpAndSettle();
  }

  Widget buildPage({
    required PointOfInterestRepository poiRepository,
    double textScale = 1.0,
  }) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) =>
            CreateItineraryCubit(repository: _NoopItineraryRepository()),
      ),
      BlocProvider(
        create: (_) => PoiSearchCubit(
          locationService: _LocationService(),
          repository: poiRepository,
        ),
      ),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const CreateItineraryPage(useMapbox: false),
    ),
  );

  testWidgets(
    'favorites tab picks multiple POIs, promotes primary on uncheck, supports ☆ and keeps distant POIs on radius change',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FavoritePickerPoiRepository(
        favorites: const [cauRong, choHan, baNa, hoiAn],
        searchResults: const [apec],
        hiddenFavoriteCount: 1,
      );
      await tester.pumpWidget(buildPage(poiRepository: repo, textScale: 1.3));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('explore_around_field')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();

      // Switch to Favorites tab inside picker sheet.
      await tester.tap(find.byKey(const Key('picker-tab-favorites')));
      await tester.pumpAndSettle();

      expect(find.textContaining('1 điểm yêu thích bị ẩn'), findsOneWidget);
      expect(find.textContaining('km'), findsWidgets);

      // Tick Bà Nà -> Cầu Rồng -> Hội An.
      await tapFavoriteItem(tester, 101);
      expect(
        find.descendant(
          of: find.byKey(const Key('fav-item-101')),
          matching: find.text('★ Điểm chính'),
        ),
        findsOneWidget,
      );

      await tapFavoriteItem(tester, 102);
      await tapFavoriteItem(tester, 103);

      // Uncheck Bà Nà -> Cầu Rồng becomes ★ Điểm chính, then re-tick Bà Nà.
      await tapFavoriteItem(tester, 101);
      await scrollToFavorite(tester, 102);
      expect(
        find.descendant(
          of: find.byKey(const Key('fav-item-102')),
          matching: find.text('★ Điểm chính'),
        ),
        findsOneWidget,
      );

      await tapFavoriteItem(tester, 101);

      // Confirm 3 items (Cầu Rồng ★, Hội An, Bà Nà).
      await tester.tap(find.byKey(const Key('picker-favorites-confirm')));
      await tester.pumpAndSettle();

      // Verify chips and promote Bà Nà via ☆ button.
      await tester.scrollUntilVisible(
        find.text('3. Điểm nhất định ghé (tùy chọn)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Cầu Rồng (Điểm chính)'), findsOneWidget);
      expect(find.text('Hội An'), findsOneWidget);
      expect(find.text('Bà Nà'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('make-primary-101')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('make-primary-101')));
      await tester.pumpAndSettle();

      expect(find.text('Bà Nà (Điểm chính)'), findsOneWidget);
      expect(find.text('Cầu Rồng'), findsOneWidget);

      // Drag radius slider down -> Hội An (~28 km) stays in mandatory list.
      await tester.scrollUntilVisible(
        find.byKey(const Key('search_radius_map_card')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(find.byType(Slider));
      slider.onChanged!(5.0);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Hội An'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Hội An'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mandatory sheet shows Đã chọn, preserves search item and enforces max 6',
    (tester) async {
      final repo = _FavoritePickerPoiRepository(
        favorites: const [baNa, cauRong, hoiAn, choHan, myKhe, linhUng],
        searchResults: const [apec],
      );
      await tester.pumpWidget(buildPage(poiRepository: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      // First pick 1 item via Search tab in Khu vực khám phá -> APEC becomes ★.
      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
        'APEC',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Công viên APEC'));
      await tester.pumpAndSettle();

      // Open mandatory sheet -> Favorites tab: APEC (if in favs) disabled,
      // and max pickable is 5.
      await tester.scrollUntilVisible(
        find.text('Thêm điểm nhất định ghé'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm điểm nhất định ghé'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-tab-favorites')));
      await tester.pumpAndSettle();

      // Check 5 items to reach 6 total -> 6th favorite is dimmed/disabled.
      for (final id in [101, 102, 103, 104, 105]) {
        await tapFavoriteItem(tester, id);
      }
      expect(find.textContaining('Tối đa 6 điểm'), findsOneWidget);

      await tester.tap(find.byKey(const Key('picker-favorites-confirm')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('3. Điểm nhất định ghé (tùy chọn)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Công viên APEC (Điểm chính)'), findsOneWidget);
      expect(find.text('Bà Nà'), findsOneWidget);

      // Reopen mandatory sheet -> Bà Nà shows Đã chọn.
      await tester.scrollUntilVisible(
        find.byKey(const Key('explore_around_field')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-tab-favorites')));
      await tester.pumpAndSettle();

      // Uncheck Bà Nà and confirm -> keeps Công viên APEC, removes Bà Nà.
      await tapFavoriteItem(tester, 101);
      await tester.tap(find.byKey(const Key('picker-favorites-confirm')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('3. Điểm nhất định ghé (tùy chọn)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Công viên APEC (Điểm chính)'), findsOneWidget);
      expect(find.text('Bà Nà'), findsNothing);
    },
  );

  testWidgets('favorites tab shows empty and network error with retry', (
    tester,
  ) async {
    final repo = _FavoritePickerPoiRepository(
      favorites: const [],
      failFavorites: true,
    );
    await tester.pumpWidget(buildPage(poiRepository: repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('explore_around_field')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('picker-tab-favorites')));
    await tester.pumpAndSettle();

    expect(find.text('Thử lại'), findsOneWidget);

    repo.failFavorites = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Chưa có địa điểm yêu thích. Bấm ♥ ở trang địa điểm để lưu lại đây.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'BUG-05: at 6 places a search pick takes the seat of the main place',
    (tester) async {
      const sonTra = SelectablePoi(
        id: 202,
        name: 'Bán đảo Sơn Trà',
        categoryName: 'Nature',
        latitude: 16.1200,
        longitude: 108.2800,
        averageVisitDurationMinutes: 90,
        openingHoursKnown: true,
        hasShelter: false,
      );
      final repo = _FavoritePickerPoiRepository(
        favorites: const [baNa, cauRong, hoiAn, choHan, myKhe, linhUng],
        searchResults: const [sonTra],
      );
      await tester.pumpWidget(buildPage(poiRepository: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-tab-favorites')));
      await tester.pumpAndSettle();

      for (final id in [101, 102, 103, 104, 105, 106]) {
        await tapFavoriteItem(tester, id);
      }
      await tester.tap(find.byKey(const Key('picker-favorites-confirm')));
      await tester.pumpAndSettle();

      // Open Khu vực khám phá again and pick a 7th POI via Search tab.
      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
        'Sơn Trà',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bán đảo Sơn Trà'));
      await tester.pumpAndSettle();

      expect(find.text('Tối đa 6 điểm'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('3. Điểm nhất định ghé (tùy chọn)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Bán đảo Sơn Trà (Điểm chính)'), findsOneWidget);
      expect(find.text('Bà Nà'), findsNothing);
      expect(find.text('Chùa Linh Ứng'), findsOneWidget);
    },
  );

  testWidgets(
    'favorites tab shows selected count strip and clears selections on Bỏ chọn hết',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FavoritePickerPoiRepository(
        favorites: const [baNa, cauRong, hoiAn],
      );
      await tester.pumpWidget(buildPage(poiRepository: repo, textScale: 1.3));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('explore_around_field')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-tab-favorites')));
      await tester.pumpAndSettle();

      expect(find.text('Bỏ chọn hết'), findsNothing);

      await tapFavoriteItem(tester, 101);
      await tapFavoriteItem(tester, 102);

      expect(find.textContaining('Đã tích 2/6 điểm'), findsOneWidget);
      expect(find.text('Bỏ chọn hết'), findsOneWidget);

      await tester.tap(find.byKey(const Key('picker-favorites-clear')));
      await tester.pumpAndSettle();

      expect(find.text('Bỏ chọn hết'), findsNothing);
      expect(find.text('★ Điểm chính'), findsNothing);
      expect(find.text('Chọn (0)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

final class _FavoritePickerPoiRepository implements PointOfInterestRepository {
  _FavoritePickerPoiRepository({
    required this.favorites,
    this.searchResults = const [],
    this.hiddenFavoriteCount = 0,
    this.failFavorites = false,
  });

  final List<SelectablePoi> favorites;
  final List<SelectablePoi> searchResults;
  final int hiddenFavoriteCount;
  bool failFavorites;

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
    if (favoritesOnly) {
      if (failFavorites) throw Exception('network error');
      return SelectablePoiSearchResult(
        items: favorites,
        totalCount: favorites.length,
        hiddenFavoriteCount: hiddenFavoriteCount,
      );
    }
    return SelectablePoiSearchResult(
      items: searchResults,
      totalCount: searchResults.length,
    );
  }
}

final class _LocationService implements DeviceLocationService {
  @override
  Future<DeviceLocation> getCurrentLocation() async =>
      const DeviceLocation(latitude: 16.06, longitude: 108.22);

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

final class _NoopItineraryRepository implements ItineraryRepository {
  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> getById(int itineraryId) =>
      throw UnimplementedError();

  @override
  Future<ItineraryDetail> accept(int itineraryId) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> updateStops({
    required int itineraryId,
    required List<ItineraryStop> stops,
    required String idempotencyKey,
    Map<int, StopRemovalReason> removalReasons = const {},
    bool requireCurrentVersion = false,
  }) => throw UnimplementedError();
}
