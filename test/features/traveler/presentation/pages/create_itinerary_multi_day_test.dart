import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/address_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/address_search_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/address_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_detail_route_extra.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/create_itinerary_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/infeasible_schedule_dialog.dart';

SelectablePoi _poi(int id, String name) => SelectablePoi(
  id: id,
  name: name,
  latitude: 16.04 + id * 0.005,
  longitude: 108.2 + id * 0.005,
  averageVisitDurationMinutes: 60,
  openingHoursKnown: true,
  hasShelter: false,
);

void main() {
  late CreateItineraryDraftStore draftStore;

  setUp(() async {
    await serviceLocator.reset();
    draftStore = CreateItineraryDraftStore();
    serviceLocator.registerSingleton<CreateItineraryDraftStore>(draftStore);
  });

  tearDown(() async {
    await serviceLocator.reset();
  });

  Future<void> pumpForm(
    WidgetTester tester, {
    required bool multiDayTripsEnabled,
    _FakeTripRepo? tripRepo,
    _FakeStayRepo? stayRepo,
    void Function(String path, Object? extra)? onPushedDetail,
  }) async {
    final tripRepository = tripRepo ?? _FakeTripRepo();
    final stayRepository = stayRepo ?? _FakeStayRepo();
    final router = GoRouter(
      initialLocation: AppRoutes.createItinerary,
      routes: [
        GoRoute(
          path: AppRoutes.createItinerary,
          builder: (_, _) => MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) => CreateItineraryCubit(
                  repository: _StubItineraryRepo(),
                  tripRepository: tripRepository,
                  operationKeyFactory: () => 'key-1',
                ),
              ),
              BlocProvider(
                create: (_) => PoiSearchCubit(
                  locationService: _StubLocationService(),
                  repository: _StubPoiRepo(),
                ),
              ),
              BlocProvider(
                create: (_) =>
                    AddressSearchCubit(repository: _StubAddressRepo()),
              ),
            ],
            child: CreateItineraryPage(
              useMapbox: false,
              multiDayTripsEnabled: multiDayTripsEnabled,
              stayRepository: stayRepository,
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.itineraryDetail,
          name: AppRouteNames.itineraryDetail,
          builder: (_, state) {
            onPushedDetail?.call(state.uri.toString(), state.extra);
            return Scaffold(
              body: Text('DETAIL:${state.pathParameters['itineraryId']}'),
            );
          },
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  testWidgets('hides multi-day selector when flag is off', (tester) async {
    await pumpForm(tester, multiDayTripsEnabled: false);

    expect(find.byKey(const Key('trip_day_count_2')), findsNothing);
    expect(find.text('Tạo lịch trình tối ưu'), findsOneWidget);
  });

  testWidgets(
    'restores a multi-day draft back to 1 day and trims >6 POIs when flag is off',
    (tester) async {
      final pois = [for (var i = 1; i <= 8; i++) _poi(i, 'Điểm $i')];
      draftStore.draft = (
        startLocation: const DeviceLocation(latitude: 16.05, longitude: 108.2),
        startLabel: 'Sân bay Đà Nẵng',
        explorationPoi: pois[7],
        endPoi: null,
        mandatoryPois: pois,
        startAt: DateTime.now().add(const Duration(days: 2)),
        endTime: const TimeOfDay(hour: 18, minute: 0),
        availableMinutes: 480,
        durationError: null,
        transportMode: TransportMode.motorbike,
        restPreference: RestPreference.auto,
        returnToStart: true,
        searchRadiusKm: 10,
        lunchBreak: false,
        budgetText: '',
        budgetVnd: null,
        budgetError: null,
        dayCount: 3,
        tripTitle: 'Chuyến 3 ngày cũ',
        dayHours: const [
          TripDayHours.standard,
          TripDayHours.standard,
          TripDayHours.standard,
        ],
        lodgingPoi: const TripPlace(poiId: 3801, name: 'Khách sạn Biển'),
      );

      await pumpForm(tester, multiDayTripsEnabled: false);

      expect(find.byKey(const Key('trip_day_count_2')), findsNothing);
      expect(find.byKey(const Key('trip_title_field')), findsNothing);
      expect(draftStore.draft?.dayCount, 1);
      expect(draftStore.draft?.mandatoryPois, hasLength(6));
      expect(draftStore.draft?.explorationPoi?.id, 8);
    },
  );

  testWidgets(
    'persists and restores multi-day draft (dayCount, title, dayHours, lodging) when flag is on',
    (tester) async {
      final tomorrow = DateTime.now().add(const Duration(days: 2));
      draftStore.draft = (
        startLocation: const DeviceLocation(latitude: 16.05, longitude: 108.2),
        startLabel: 'Sân bay Đà Nẵng',
        explorationPoi: _poi(1, 'Cầu Rồng'),
        endPoi: null,
        mandatoryPois: [_poi(1, 'Cầu Rồng')],
        startAt: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 8, 0),
        endTime: const TimeOfDay(hour: 20, minute: 0),
        availableMinutes: 720,
        durationError: null,
        transportMode: TransportMode.motorbike,
        restPreference: RestPreference.auto,
        returnToStart: true,
        searchRadiusKm: 10,
        lunchBreak: false,
        budgetText: '2000000',
        budgetVnd: 2000000,
        budgetError: null,
        dayCount: 3,
        tripTitle: 'Đà Nẵng 3 ngày',
        dayHours: const [
          TripDayHours(startMinutes: 480, endMinutes: 1200),
          TripDayHours(startMinutes: 540, endMinutes: 1080),
          TripDayHours(startMinutes: 510, endMinutes: 1140),
        ],
        lodgingPoi: const TripPlace(poiId: 3801, name: 'Khách sạn Mỹ Khê'),
      );

      await pumpForm(tester, multiDayTripsEnabled: true);
      await tester.scrollUntilVisible(
        find.byKey(const Key('trip_title_field')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Đà Nẵng 3 ngày'), findsOneWidget);
      expect(find.text('Khách sạn Mỹ Khê'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('day_1_start_time')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('18:00'), findsOneWidget);
      expect(find.text('Tạo chuyến 3 ngày'), findsOneWidget);
    },
  );

  testWidgets(
    'reducing day count trims mandatory POIs keeping primary and notifies traveler',
    (tester) async {
      final pois = [for (var i = 1; i <= 8; i++) _poi(i, 'Điểm $i')];
      final tomorrow = DateTime.now().add(const Duration(days: 2));
      draftStore.draft = (
        startLocation: const DeviceLocation(latitude: 16.05, longitude: 108.2),
        startLabel: 'Sân bay',
        explorationPoi: pois[7],
        endPoi: null,
        mandatoryPois: pois,
        startAt: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 8, 0),
        endTime: const TimeOfDay(hour: 20, minute: 0),
        availableMinutes: 720,
        durationError: null,
        transportMode: TransportMode.motorbike,
        restPreference: RestPreference.auto,
        returnToStart: true,
        searchRadiusKm: 10,
        lunchBreak: false,
        budgetText: '',
        budgetVnd: null,
        budgetError: null,
        dayCount: 2,
        tripTitle: '',
        dayHours: const [TripDayHours.standard, TripDayHours.standard],
        lodgingPoi: null,
      );

      await pumpForm(tester, multiDayTripsEnabled: true);
      await tester.scrollUntilVisible(
        find.byKey(const Key('trip_day_count_1')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('trip_day_count_1')));
      await tester.pumpAndSettle();

      expect(draftStore.draft?.dayCount, 1);
      expect(draftStore.draft?.mandatoryPois, hasLength(6));
      expect(draftStore.draft?.explorationPoi?.id, 8);
      expect(find.textContaining('6 điểm'), findsWidgets);
    },
  );

  testWidgets(
    'submits multi-day trip with lodging and navigates with ItineraryDetailRouteExtra',
    (tester) async {
      final tripRepo = _FakeTripRepo();
      String? pushedPath;
      Object? pushedExtra;
      final tomorrow = DateTime.now().add(const Duration(days: 2));
      draftStore.draft = (
        startLocation: const DeviceLocation(latitude: 16.05, longitude: 108.2),
        startLabel: 'Sân bay Đà Nẵng',
        explorationPoi: _poi(12, 'Cầu Rồng'),
        endPoi: null,
        mandatoryPois: [_poi(12, 'Cầu Rồng')],
        startAt: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 8, 0),
        endTime: const TimeOfDay(hour: 20, minute: 0),
        availableMinutes: 720,
        durationError: null,
        transportMode: TransportMode.motorbike,
        restPreference: RestPreference.auto,
        returnToStart: true,
        searchRadiusKm: 10,
        lunchBreak: true,
        budgetText: '2000000',
        budgetVnd: 2000000,
        budgetError: null,
        dayCount: 2,
        tripTitle: 'Đà Nẵng 2 ngày',
        dayHours: const [TripDayHours.standard, TripDayHours.standard],
        lodgingPoi: const TripPlace(poiId: 3801, name: 'Khách sạn Mỹ Khê'),
      );

      await pumpForm(
        tester,
        multiDayTripsEnabled: true,
        tripRepo: tripRepo,
        onPushedDetail: (path, extra) {
          pushedPath = path;
          pushedExtra = extra;
        },
      );

      await tester.tap(find.text('Tạo chuyến 2 ngày'));
      await tester.pumpAndSettle();

      expect(tripRepo.lastRequest?.days, hasLength(2));
      expect(tripRepo.lastRequest?.lodgingPoiId, 3801);
      expect(tripRepo.lastRequest?.title, 'Đà Nẵng 2 ngày');
      expect(tripRepo.lastRequest?.lunchBreak, isTrue);
      expect(pushedPath, '/traveler/itineraries/101');
      expect(pushedExtra, isA<ItineraryDetailRouteExtra>());
      expect((pushedExtra as ItineraryDetailRouteExtra).initialTrip?.tripId, 7);
    },
  );

  testWidgets(
    '422 on multi-day shows inline error and never opens InfeasibleScheduleDialog',
    (tester) async {
      final tripRepo = _FakeTripRepo(
        error: const ConstraintFailure('Ngày 2 không xếp được lịch trình.', 2),
      );
      final tomorrow = DateTime.now().add(const Duration(days: 2));
      draftStore.draft = (
        startLocation: const DeviceLocation(latitude: 16.05, longitude: 108.2),
        startLabel: 'Sân bay',
        explorationPoi: _poi(12, 'Cầu Rồng'),
        endPoi: null,
        mandatoryPois: [_poi(12, 'Cầu Rồng')],
        startAt: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 8, 0),
        endTime: const TimeOfDay(hour: 20, minute: 0),
        availableMinutes: 720,
        durationError: null,
        transportMode: TransportMode.motorbike,
        restPreference: RestPreference.auto,
        returnToStart: true,
        searchRadiusKm: 10,
        lunchBreak: false,
        budgetText: '',
        budgetVnd: null,
        budgetError: null,
        dayCount: 2,
        tripTitle: '',
        dayHours: const [TripDayHours.standard, TripDayHours.standard],
        lodgingPoi: null,
      );

      await pumpForm(tester, multiDayTripsEnabled: true, tripRepo: tripRepo);
      await tester.tap(find.text('Tạo chuyến 2 ngày'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Ngày 2'), findsOneWidget);
      expect(find.byType(InfeasibleScheduleDialog), findsNothing);
    },
  );

  testWidgets(
    'moves a restored multi-day draft forward when day 1 has already begun',
    (tester) async {
      final now = planningWallClockNow();
      // Later today, but day 1 starts at 00:00, which is already over.
      final drafted = now.add(const Duration(minutes: 1));
      draftStore.draft = (
        startLocation: const DeviceLocation(latitude: 16.05, longitude: 108.2),
        startLabel: 'Sân bay Đà Nẵng',
        explorationPoi: _poi(1, 'Cầu Rồng'),
        endPoi: null,
        mandatoryPois: [_poi(1, 'Cầu Rồng')],
        startAt: drafted,
        endTime: const TimeOfDay(hour: 20, minute: 0),
        availableMinutes: 720,
        durationError: null,
        transportMode: TransportMode.motorbike,
        restPreference: RestPreference.auto,
        returnToStart: true,
        searchRadiusKm: 10,
        lunchBreak: false,
        budgetText: '',
        budgetVnd: null,
        budgetError: null,
        dayCount: 2,
        tripTitle: '',
        dayHours: const [
          TripDayHours(startMinutes: 0, endMinutes: 600),
          TripDayHours.standard,
        ],
        lodgingPoi: null,
      );

      await pumpForm(tester, multiDayTripsEnabled: true);

      final expected = DateTime.utc(now.year, now.month, now.day + 1);
      final actual = draftStore.draft!.startAt;
      expect(DateTime.utc(actual.year, actual.month, actual.day), expected);
      expect(find.textContaining('đã chuyển ngày đi sang'), findsOneWidget);
    },
  );

  testWidgets('429 locks submit button with countdown label', (tester) async {
    final tripRepo = _FakeTripRepo(
      error: const RateLimitFailure(
        'Bạn thao tác quá nhanh. Vui lòng đợi 15 giây rồi thử lại.',
        15,
      ),
    );
    final tomorrow = DateTime.now().add(const Duration(days: 2));
    draftStore.draft = (
      startLocation: const DeviceLocation(latitude: 16.05, longitude: 108.2),
      startLabel: 'Sân bay',
      explorationPoi: _poi(12, 'Cầu Rồng'),
      endPoi: null,
      mandatoryPois: [_poi(12, 'Cầu Rồng')],
      startAt: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 8, 0),
      endTime: const TimeOfDay(hour: 20, minute: 0),
      availableMinutes: 720,
      durationError: null,
      transportMode: TransportMode.motorbike,
      restPreference: RestPreference.auto,
      returnToStart: true,
      searchRadiusKm: 10,
      lunchBreak: false,
      budgetText: '',
      budgetVnd: null,
      budgetError: null,
      dayCount: 2,
      tripTitle: '',
      dayHours: const [TripDayHours.standard, TripDayHours.standard],
      lodgingPoi: null,
    );

    await pumpForm(tester, multiDayTripsEnabled: true, tripRepo: tripRepo);
    await tester.tap(find.text('Tạo chuyến 2 ngày'));
    await tester.pump();

    expect(find.text('Thử lại sau 15 giây'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton).last);
    expect(button.onPressed, isNull);
  });
}

final class _FakeTripRepo implements TripRepository {
  _FakeTripRepo({this.error});

  final Object? error;
  CreateTripRequest? lastRequest;

  @override
  Future<MultiDayTrip> createTrip({
    required CreateTripRequest request,
    required String idempotencyKey,
  }) async {
    lastRequest = request;
    if (error != null) throw error!;
    return MultiDayTrip(
      tripId: 7,
      title: request.normalizedTitle,
      startDate: DateTime.utc(2026, 12, 21),
      dayCount: request.days.length,
      timeZoneId: 'Asia/Ho_Chi_Minh',
      days: [
        TripDaySummary(
          dayNo: 1,
          date: DateTime.utc(2026, 12, 21),
          itineraryId: 101,
          schedulingRequestId: 201,
          status: 'Draft',
          lateMinutes: 0,
          totalEstimatedCost: 0,
          stopCount: 3,
        ),
      ],
    );
  }

  @override
  Future<MultiDayTrip> getTrip(int tripId) => throw UnimplementedError();
}

final class _FakeStayRepo implements StayRepository {
  @override
  Future<List<StayFacility>> catalog({String? query, int? beforeId}) async =>
      const [
        StayFacility(
          poiId: 3801,
          name: 'Khách sạn Mỹ Khê',
          address: 'Võ Nguyên Giáp, Đà Nẵng',
          latitude: 16.06,
          longitude: 108.24,
          acceptingRequests: true,
        ),
      ];

  @override
  Future<void> acceptOffer(int offerId, {String? terms}) =>
      throw UnimplementedError();

  @override
  Future<StayFacility> facility(int poiId) => throw UnimplementedError();

  @override
  Future<List<StayInquiry>> inquiries({int? itineraryId, int? beforeId}) =>
      throw UnimplementedError();

  @override
  Future<StayInquiry> inquiry(int id) => throw UnimplementedError();

  @override
  Future<StayInquiry> submit(StayInquiryDraft draft, String key) =>
      throw UnimplementedError();

  @override
  Future<List<StayFacility>> suggestions(int itineraryId) =>
      throw UnimplementedError();
}

final class _StubItineraryRepo implements ItineraryRepository {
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

final class _StubLocationService implements DeviceLocationService {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<DeviceLocation> getCurrentLocation() => throw UnimplementedError();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<bool> openAppSettings() async => false;

  @override
  Future<bool> openLocationSettings() async => false;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
}

final class _StubPoiRepo implements PointOfInterestRepository {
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

final class _StubAddressRepo implements AddressSearchRepository {
  @override
  bool get isAvailable => false;

  @override
  Future<List<AddressCandidate>> suggest(
    String query, {
    DeviceLocation? near,
  }) async => const [];

  @override
  Future<AddressSuggestion> resolve(AddressCandidate candidate) =>
      throw UnimplementedError();
}
