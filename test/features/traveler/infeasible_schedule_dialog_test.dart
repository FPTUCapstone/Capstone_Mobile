import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/plan_feasibility_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/plan_feasibility_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/planning_poi_selection.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/create_itinerary_page.dart';

final class _FakeFeasibleItineraryRepository
    implements ItineraryRepository, PlanFeasibilityRepository {
  _FakeFeasibleItineraryRepository({
    required this.failUntil,
    required this.feasibility,
  });

  final bool Function(ItineraryGenerationRequest) failUntil;
  final PlanFeasibility feasibility;
  final submittedRequests = <ItineraryGenerationRequest>[];
  var previewCalls = 0;

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) async {
    submittedRequests.add(request);
    if (failUntil(request)) {
      throw const ConstraintFailure(
        'Một số địa điểm đã đóng cửa hoặc không kịp khung giờ.',
      );
    }
    return const GeneratedItinerary(
      schedulingRequestId: 10,
      itineraryId: 99,
      title: 'Hành trình Đà Nẵng',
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
    previewCalls++;
    return feasibility;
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

final class _FakePreviewThrowsRepository
    implements ItineraryRepository, PlanFeasibilityRepository {
  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) async => throw const ConstraintFailure('Lịch trình quá giờ.');

  @override
  Future<PlanFeasibility> previewPlan({
    required ItineraryGenerationRequest request,
  }) async => throw const NetworkFailure();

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

final class _FakeLocationService implements DeviceLocationService {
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

final class _FakePoiRepository implements PointOfInterestRepository {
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
  }) async => const SelectablePoiSearchResult(items: [], totalCount: 0);
}

void main() {
  const blockedPoi = SelectablePoi(
    id: 10,
    name: 'Bảo tàng Điêu khắc Chăm',
    latitude: 16.0606,
    longitude: 108.2234,
    averageVisitDurationMinutes: 60,
    openingHoursKnown: true,
    hasShelter: true,
  );
  const openPoi = SelectablePoi(
    id: 20,
    name: 'Cầu Rồng',
    latitude: 16.0611,
    longitude: 108.2275,
    averageVisitDurationMinutes: 45,
    openingHoursKnown: true,
    hasShelter: false,
  );

  test('PlanFeasibilityModel parses blockedPlaces and options', () {
    final entity = PlanFeasibilityModel.fromJson({
      'feasible': false,
      'requiredMinutes': 360,
      'blockedPlaces': [
        {
          'poiId': 10,
          'poiName': 'Bảo tàng Điêu khắc Chăm',
          'reason': 'ClosedAtArrival',
          'closesAt': '17:00',
        },
      ],
      'options': [
        {
          'kind': 'DropPlaces',
          'startAtUtc': '2026-12-14T09:00:00Z',
          'availableMinutes': 240,
          'mandatoryPoiIds': [20],
          'allowShorterVisits': false,
          'endAtUtc': '2026-12-14T13:00:00Z',
          'droppedPoiIds': [10],
        },
      ],
    });

    expect(entity.feasible, isFalse);
    expect(entity.requiredMinutes, 360);
    expect(entity.blockedPlaces, hasLength(1));
    expect(entity.blockedPlaces.single.poiId, 10);
    expect(entity.blockedPlaces.single.closesAt, '17:00');
    expect(entity.options, hasLength(1));
    expect(entity.options.single.kind, PlanOptionKind.dropPlaces);
    expect(entity.options.single.droppedPoiIds, [10]);
  });

  test(
    'PlanningPoiSelection.dropMandatoryIds promotes next POI and clears the area with the last one',
    () {
      const twoStops = PlanningPoiSelection(
        explorationPoi: blockedPoi,
        mandatoryPois: [blockedPoi, openPoi],
        searchOriginIds: {10},
      );
      final droppedOne = twoStops.dropMandatoryIds({10});
      expect(droppedOne.mandatoryPois.map((p) => p.id), [20]);
      expect(droppedOne.explorationPoi?.id, 20);

      final droppedAll = droppedOne.dropMandatoryIds({20});
      expect(droppedAll.mandatoryPois, isEmpty);
      expect(droppedAll.explorationPoi, isNull);
    },
  );

  test(
    'CreateItineraryCubit loads feasibility preview on ConstraintFailure and gracefully ignores preview failures',
    () async {
      final cubit = CreateItineraryCubit(
        repository: _FakeFeasibleItineraryRepository(
          failUntil: (_) => true,
          feasibility: PlanFeasibility(
            feasible: false,
            blockedPlaces: const [
              BlockedPlace(
                poiId: 10,
                poiName: 'Bảo tàng Điêu khắc Chăm',
                reason: 'ClosedAtArrival',
                closesAt: '17:00',
              ),
            ],
            options: [
              PlanOption(
                kind: PlanOptionKind.dropPlaces,
                startAtUtc: DateTime.utc(2026, 12, 14, 9),
                availableMinutes: 240,
                mandatoryPoiIds: const [20],
                allowShorterVisits: false,
                endAtUtc: DateTime.utc(2026, 12, 14, 13),
                droppedPoiIds: const [10],
              ),
            ],
          ),
        ),
      );
      addTearDown(cubit.close);

      const req = ItineraryGenerationRequest(
        startAt: '2026-12-14T16:45:00+07:00',
        timeZoneId: 'Asia/Ho_Chi_Minh',
        startLatitude: 16.0544,
        startLongitude: 108.2022,
        explorationLatitude: 16.0606,
        explorationLongitude: 108.2234,
        returnToStart: true,
        availableMinutes: 240,
        transportMode: TransportMode.motorbike,
        searchRadiusKm: 10,
        mandatoryPoiIds: [10, 20],
        restPreference: RestPreference.auto,
      );

      await cubit.generate(req);
      expect(cubit.state.isConstraintFailure, isTrue);
      expect(cubit.state.feasibility?.blockedPlaces.single.poiId, 10);

      final fallbackCubit = CreateItineraryCubit(
        repository: _FakePreviewThrowsRepository(),
      );
      addTearDown(fallbackCubit.close);
      await fallbackCubit.generate(req);
      expect(fallbackCubit.state.isConstraintFailure, isTrue);
      expect(fallbackCubit.state.feasibility, isNull);
      expect(fallbackCubit.state.message, 'Lịch trình quá giờ.');
    },
  );

  Widget buildRouterPage(
    _FakeFeasibleItineraryRepository repo,
    CreateItineraryDraftStore store,
  ) {
    final now = planningWallClockNow();
    final todayNoon = DateTime.utc(now.year, now.month, now.day + 1, 16, 45);
    store.draft = (
      startLocation: const DeviceLocation(
        latitude: 16.0544,
        longitude: 108.2022,
      ),
      startLabel: 'Vị trí hiện tại',
      explorationPoi: blockedPoi,
      endPoi: null,
      mandatoryPois: const [blockedPoi, openPoi],
      startAt: todayNoon,
      endTime: const TimeOfDay(hour: 20, minute: 45),
      availableMinutes: 240,
      durationError: null,
      transportMode: TransportMode.motorbike,
      restPreference: RestPreference.auto,
      returnToStart: true,
      searchRadiusKm: 10,
      lunchBreak: false,
      budgetText: '',
      budgetVnd: null,
      budgetError: null,
      dayCount: 1,
      tripTitle: '',
      dayHours: const [],
      lodgingPoi: null,
    );

    final router = GoRouter(
      initialLocation: AppRoutes.createItinerary,
      routes: [
        GoRoute(
          path: AppRoutes.createItinerary,
          name: AppRouteNames.createItinerary,
          builder: (_, _) => MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) => CreateItineraryCubit(repository: repo),
              ),
              BlocProvider(
                create: (_) => PoiSearchCubit(
                  locationService: _FakeLocationService(),
                  repository: _FakePoiRepository(),
                ),
              ),
            ],
            child: const CreateItineraryPage(useMapbox: false),
          ),
        ),
        GoRoute(
          path: AppRoutes.itineraryDetail,
          name: AppRouteNames.itineraryDetail,
          builder: (_, state) =>
              Text('DETAIL:${state.pathParameters['itineraryId']}'),
        ),
      ],
    );
    return MaterialApp.router(routerConfig: router);
  }

  testWidgets(
    'ConstraintFailure opens infeasible modal dialog and Drop POI resubmits without blocked stop',
    (tester) async {
      final store = CreateItineraryDraftStore();
      serviceLocator.registerSingleton(store);
      addTearDown(serviceLocator.unregister<CreateItineraryDraftStore>);

      final repo = _FakeFeasibleItineraryRepository(
        failUntil: (req) => req.mandatoryPoiIds.contains(10),
        feasibility: PlanFeasibility(
          feasible: false,
          blockedPlaces: const [
            BlockedPlace(
              poiId: 10,
              poiName: 'Bảo tàng Điêu khắc Chăm',
              reason: 'ClosedAtArrival',
              closesAt: '17:00',
            ),
          ],
          options: [
            PlanOption(
              kind: PlanOptionKind.dropPlaces,
              startAtUtc: DateTime.utc(2026, 12, 14, 9),
              availableMinutes: 240,
              mandatoryPoiIds: const [20],
              allowShorterVisits: false,
              endAtUtc: DateTime.utc(2026, 12, 14, 13),
              droppedPoiIds: const [10],
            ),
          ],
        ),
      );

      tester.view.physicalSize = const Size(480, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(buildRouterPage(repo, store));
      await tester.pumpAndSettle();

      final submitBtn = find.widgetWithText(
        FilledButton,
        'Tạo lịch trình tối ưu',
      );
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('infeasible_schedule_dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('Đóng cửa lúc 17:00'), findsOneWidget);
      expect(
        find.byKey(const Key('infeasible_drop_pois_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('infeasible_tomorrow_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('infeasible_drop_pois_button')));
      await tester.pumpAndSettle();

      expect(repo.submittedRequests, hasLength(2));
      expect(repo.submittedRequests.last.mandatoryPoiIds, [20]);
      expect(find.text('DETAIL:99'), findsOneWidget);
    },
  );

  testWidgets(
    'ConstraintFailure dialog tomorrow button shifts start to 08:00 next day and resubmits',
    (tester) async {
      final store = CreateItineraryDraftStore();
      serviceLocator.registerSingleton(store);
      addTearDown(serviceLocator.unregister<CreateItineraryDraftStore>);

      final repo = _FakeFeasibleItineraryRepository(
        failUntil: (req) => !req.startAt.contains('T08:00:00'),
        feasibility: const PlanFeasibility(
          feasible: false,
          blockedPlaces: [
            BlockedPlace(
              poiId: 10,
              poiName: 'Bảo tàng Điêu khắc Chăm',
              reason: 'ClosedThatDay',
            ),
          ],
          options: [],
        ),
      );

      tester.view.physicalSize = const Size(480, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(buildRouterPage(repo, store));
      await tester.pumpAndSettle();

      final submitBtn = find.widgetWithText(
        FilledButton,
        'Tạo lịch trình tối ưu',
      );
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('infeasible_schedule_dialog')),
        findsOneWidget,
      );
      expect(find.text('Đóng cửa cả ngày bạn đã chọn'), findsOneWidget);

      await tester.tap(find.byKey(const Key('infeasible_tomorrow_button')));
      await tester.pumpAndSettle();

      expect(repo.submittedRequests, hasLength(2));
      expect(
        repo.submittedRequests.last.startAt,
        endsWith('T08:00:00.000+07:00'),
      );
      expect(repo.submittedRequests.last.mandatoryPoiIds, [10, 20]);
      expect(find.text('DETAIL:99'), findsOneWidget);
    },
  );
}
