import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/plan_feasibility_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/create_itinerary_page.dart';

SelectablePoi _poi(
  int id,
  String name, {
  double latitude = 16.06,
  double longitude = 108.22,
  double? cost,
}) => SelectablePoi(
  id: id,
  name: name,
  latitude: latitude,
  longitude: longitude,
  averageVisitDurationMinutes: 60,
  openingHoursKnown: true,
  hasShelter: false,
  estimatedVisitCost: cost,
  todayOpenTime: '07:00:00',
  todayCloseTime: '17:00:00',
);

final _dragon = _poi(1, 'Cầu Rồng', cost: 0);
final _museum = _poi(2, 'Bảo tàng Chăm', cost: 60000);
final _market = _poi(3, 'Chợ Hàn');
final _baNa = _poi(4, 'Bà Nà', latitude: 15.9977, longitude: 107.9881);

/// QA 2026-12-18: the planning form.
void main() {
  late CreateItineraryDraftStore store;

  setUp(() {
    store = CreateItineraryDraftStore();
    serviceLocator.registerSingleton(store);
  });
  tearDown(serviceLocator.unregister<CreateItineraryDraftStore>);

  Future<_Repository> pump(
    WidgetTester tester, {
    List<SelectablePoi> places = const [],
    bool hasStart = true,
    SelectablePoi? endPoi,
    bool returnToStart = true,
    TransportMode transportMode = TransportMode.motorbike,
    TimeOfDay endTime = const TimeOfDay(hour: 17, minute: 0),
    int availableMinutes = 540,
    int dayCount = 1,
    List<TripDayHours> dayHours = const [],
    PlanFeasibility? preview,
    Failure? failure,
  }) async {
    tester.view.physicalSize = const Size(480, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = planningWallClockNow();
    store.draft = (
      startLocation: hasStart
          ? const DeviceLocation(latitude: 16.0544, longitude: 108.2022)
          : null,
      startLabel: hasStart ? 'Nhà tôi' : null,
      explorationPoi: places.firstOrNull,
      endPoi: endPoi,
      mandatoryPois: places,
      startAt: DateTime.utc(now.year, now.month, now.day + 1, 8),
      endTime: endTime,
      availableMinutes: availableMinutes,
      durationError: null,
      transportMode: transportMode,
      restPreference: RestPreference.auto,
      returnToStart: returnToStart,
      searchRadiusKm: 10,
      lunchBreak: false,
      budgetText: '',
      budgetVnd: null,
      budgetError: null,
      dayCount: dayCount,
      tripTitle: '',
      dayHours: dayHours,
      lodgingPoi: null,
    );
    final repository = _Repository(preview: preview, failure: failure);
    final router = GoRouter(
      initialLocation: AppRoutes.createItinerary,
      routes: [
        GoRoute(
          path: AppRoutes.createItinerary,
          builder: (_, _) => MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) => CreateItineraryCubit(repository: repository),
              ),
              BlocProvider(
                create: (_) => PoiSearchCubit(
                  locationService: _LocationService(),
                  repository: _PoiRepository(),
                ),
              ),
            ],
            child: const CreateItineraryPage(
              useMapbox: false,
              multiDayTripsEnabled: true,
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.itineraryDetail,
          name: AppRouteNames.itineraryDetail,
          builder: (_, _) => const Text('DETAIL'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return repository;
  }

  Finder field(String key, String text) =>
      find.descendant(of: find.byKey(Key(key)), matching: find.text(text));

  Color borderOf(WidgetTester tester, String key) {
    final material = tester.widget<Material>(
      find
          .descendant(of: find.byKey(Key(key)), matching: find.byType(Material))
          .first,
    );
    return (material.shape! as RoundedRectangleBorder).side.color;
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.text('Tạo lịch trình tối ưu'));
    await tester.pumpAndSettle();
  }

  testWidgets('BUG-04: the warning looks at the farthest chosen place', (
    tester,
  ) async {
    await pump(
      tester,
      places: [_dragon, _baNa],
      endTime: const TimeOfDay(hour: 10, minute: 0),
      availableMinutes: 120,
    );

    expect(
      find.textContaining('chiếm hơn một nửa chuyến đi. Bạn nên tăng'),
      findsOneWidget,
    );
  });

  testWidgets(
    'BUG-05: "Đổi" replaces the main place, the list keeps its size',
    (tester) async {
      final repository = await pump(tester, places: [_dragon, _market]);

      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bảo tàng Chăm'));
      await tester.pumpAndSettle();

      expect(field('explore_around_field', 'Bảo tàng Chăm'), findsOneWidget);
      await submit(tester);
      expect(repository.requests.single.mandatoryPoiIds, [2, 3]);
    },
  );

  testWidgets('BUG-19: results show the price and what is already chosen', (
    tester,
  ) async {
    await pump(tester, places: [_dragon, _market]);

    await tester.tap(find.byKey(const Key('explore_around_field')));
    await tester.pumpAndSettle();
    expect(find.text('60.000 VNĐ'), findsOneWidget);
    expect(find.text('Miễn phí'), findsOneWidget);
    expect(find.text('Chưa có giá'), findsWidgets);
    expect(find.text('★ Điểm chính'), findsOneWidget);
    expect(find.text('Đã chọn'), findsOneWidget);
    // A chosen place can become the main one.
    await tester.tap(find.textContaining('Chợ Hàn').last);
    await tester.pumpAndSettle();
    expect(field('explore_around_field', 'Chợ Hàn'), findsOneWidget);
  });

  testWidgets('BUG-09: a trip of several days uses the hours of its days', (
    tester,
  ) async {
    await pump(
      tester,
      places: [_dragon],
      dayCount: 2,
      dayHours: const [
        TripDayHours(startMinutes: 9 * 60, endMinutes: 18 * 60),
        TripDayHours(startMinutes: 9 * 60, endMinutes: 18 * 60),
      ],
    );

    await tester.tap(find.byKey(const Key('explore_around_field')));
    await tester.pumpAndSettle();

    expect(find.textContaining('09:00–18:00'), findsOneWidget);
    expect(find.textContaining('08:00–17:00'), findsNothing);
  });

  testWidgets('BUG-17: a missing place turns red after submitting', (
    tester,
  ) async {
    final repository = await pump(tester, hasStart: false);
    final normal = borderOf(tester, 'choose_start_place_field');

    await submit(tester);

    expect(repository.requests, isEmpty);
    expect(
      find.text('Vui lòng chọn điểm xuất phát và khu vực khám phá.'),
      findsOneWidget,
    );
    expect(borderOf(tester, 'choose_start_place_field'), isNot(normal));
    expect(borderOf(tester, 'explore_around_field'), isNot(normal));
  });

  testWidgets('BUG-18: × empties the start and the main place', (tester) async {
    await pump(tester, places: [_dragon, _market]);

    await tester.tap(find.byTooltip('Bỏ khu vực khám phá'));
    await tester.pumpAndSettle();
    expect(field('explore_around_field', 'Chợ Hàn'), findsOneWidget);
    await tester.tap(find.byTooltip('Bỏ khu vực khám phá'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bỏ khu vực khám phá'), findsNothing);

    await tester.tap(find.byTooltip('Bỏ điểm xuất phát'));
    await tester.pumpAndSettle();
    expect(
      field('choose_start_place_field', 'Chưa chọn điểm xuất phát'),
      findsOneWidget,
    );
  });

  testWidgets('BUG-18: an end at the start offers to return there instead', (
    tester,
  ) async {
    await pump(
      tester,
      places: [_dragon],
      endPoi: _poi(9, 'Đầu ngõ', latitude: 16.0545, longitude: 108.2023),
      returnToStart: false,
    );
    expect(find.byKey(const Key('same_end_notice')), findsOneWidget);

    await tester.tap(find.text('Bật "Quay về điểm xuất phát"'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('same_end_notice')), findsNothing);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
  });

  testWidgets('BUG-14: the footer says when a trip ends the next day', (
    tester,
  ) async {
    await pump(
      tester,
      endTime: const TimeOfDay(hour: 0, minute: 0),
      availableMinutes: 960,
    );

    expect(find.textContaining('08:00–00:00 (+1 ngày)'), findsOneWidget);
  });

  testWidgets('BUG-06: creating again too soon counts down on the button', (
    tester,
  ) async {
    await pump(
      tester,
      places: [_dragon],
      failure: const RateLimitFailure('Vui lòng đợi 2 giây rồi thử lại.', 2),
    );

    await tester.tap(find.text('Tạo lịch trình tối ưu'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Thử lại sau 2 giây'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Thử lại sau 1 giây'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tạo lịch trình tối ưu'), findsOneWidget);
  });

  testWidgets('BUG-06: the reason comes into view once, not on every tick', (
    tester,
  ) async {
    await pump(
      tester,
      places: [_dragon],
      failure: const RateLimitFailure('Vui lòng đợi 3 giây rồi thử lại.', 3),
    );
    tester.view.physicalSize = const Size(480, 800);
    await tester.pump();
    final form = tester.widget<ListView>(find.byType(ListView).first);
    final scroll = form.controller!..jumpTo(600);
    await tester.pump();

    await tester.tap(find.text('Tạo lịch trình tối ưu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(scroll.offset, 0);

    scroll.jumpTo(600);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(scroll.offset, 600);
    await tester.pump(const Duration(seconds: 3));
  });

  group('BUG-01: a plan that would be back hours late', () {
    final late = PlanFeasibility(
      feasible: false,
      requiredMinutes: 400,
      blockedPlaces: const [
        BlockedPlace(poiId: 4, poiName: 'Bà Nà', reason: 'ExceedsEndTime'),
      ],
      options: [
        PlanOption(
          kind: PlanOptionKind.dropPlaces,
          startAtUtc: DateTime.utc(2026, 12, 20, 1),
          availableMinutes: 240,
          mandatoryPoiIds: const [1],
          allowShorterVisits: false,
          endAtUtc: DateTime.utc(2026, 12, 20, 5),
          droppedPoiIds: const [4],
        ),
      ],
    );

    Future<_Repository> askAbout(WidgetTester tester) async {
      final repository = await pump(
        tester,
        places: [_dragon, _baNa],
        transportMode: TransportMode.walking,
        endTime: const TimeOfDay(hour: 12, minute: 0),
        availableMinutes: 240,
        preview: late,
      );
      await submit(tester);
      expect(
        find.text('Lịch này sẽ về trễ khoảng 2 giờ 40 phút'),
        findsOneWidget,
      );
      expect(repository.requests, isEmpty);
      return repository;
    }

    testWidgets('is created when the traveler still wants it', (tester) async {
      final repository = await askAbout(tester);
      await tester.tap(find.text('Vẫn tạo lịch'));
      await tester.pumpAndSettle();

      expect(repository.requests.single.mandatoryPoiIds, [1, 4]);
      expect(find.text('DETAIL'), findsOneWidget);
    });

    testWidgets('can leave out the place that is too far', (tester) async {
      final repository = await askAbout(tester);
      await tester.tap(find.text('Bỏ bớt Bà Nà & tạo lịch'));
      await tester.pumpAndSettle();

      expect(repository.requests.single.mandatoryPoiIds, [1]);
    });

    testWidgets('can go by motorbike instead of walking', (tester) async {
      final repository = await askAbout(tester);
      repository.preview = null;
      await tester.tap(find.text('Đổi sang xe máy & tạo lịch'));
      await tester.pumpAndSettle();

      expect(repository.requests.single.transportMode, TransportMode.motorbike);
    });

    testWidgets('is not created when the traveler goes back', (tester) async {
      final repository = await askAbout(tester);
      await tester.tap(find.text('Tự chỉnh sửa trên form'));
      await tester.pumpAndSettle();

      expect(repository.requests, isEmpty);
      expect(find.byKey(const Key('late_plan_dialog')), findsNothing);
    });
  });

  testWidgets('BUG-07: dropping the only place asks for another area', (
    tester,
  ) async {
    final repository = await pump(
      tester,
      places: [_dragon],
      failure: const ConstraintFailure('Điểm này đóng cửa.'),
    );

    await submit(tester);
    await tester.tap(find.text('Bỏ điểm này'));
    await tester.pumpAndSettle();

    expect(repository.requests, hasLength(1));
    expect(
      find.text('Đã bỏ điểm này. Hãy chọn khu vực khám phá khác.'),
      findsOneWidget,
    );
    expect(find.byTooltip('Bỏ khu vực khám phá'), findsNothing);
  });
}

final class _Repository
    implements ItineraryRepository, PlanFeasibilityRepository {
  _Repository({this.preview, this.failure});

  PlanFeasibility? preview;
  final Failure? failure;
  final requests = <ItineraryGenerationRequest>[];

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) async {
    requests.add(request);
    if (failure case final failure?) throw failure;
    return const GeneratedItinerary(
      schedulingRequestId: 10,
      itineraryId: 99,
      title: 'Hành trình',
      status: 'Draft',
      totalEstimatedCost: 0,
      totalDurationMinutes: 240,
      items: [],
    );
  }

  @override
  Future<PlanFeasibility> previewPlan({
    required ItineraryGenerationRequest request,
  }) async {
    final preview = this.preview;
    // The far place is the only one in the way.
    if (preview == null || !request.mandatoryPoiIds.contains(4)) {
      throw const NetworkFailure();
    }
    return preview;
  }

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

final class _PoiRepository implements PointOfInterestRepository {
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
  }) async => SelectablePoiSearchResult(
    items: [_dragon, _museum, _market],
    totalCount: 3,
  );
}
