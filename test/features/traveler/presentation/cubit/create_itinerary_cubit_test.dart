import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/plan_feasibility_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_state.dart';

void main() {
  late ItineraryRepository repository;
  const request = ItineraryGenerationRequest(
    startAt: '2026-10-20T08:00:00+07:00',
    timeZoneId: 'Asia/Ho_Chi_Minh',
    startLatitude: 16.0544,
    startLongitude: 108.2022,
    explorationLatitude: 16.0471,
    explorationLongitude: 108.2068,
    returnToStart: true,
    availableMinutes: 480,
    transportMode: TransportMode.motorbike,
    searchRadiusKm: 10,
    mandatoryPoiIds: [],
    restPreference: RestPreference.auto,
  );

  blocTest<CreateItineraryCubit, CreateItineraryState>(
    'reuses the same idempotency key when retrying after a failure',
    build: () {
      repository = _FailingRepository();
      return CreateItineraryCubit(
        repository: repository,
        operationKeyFactory: () => '0b2d6b0e-3e45-4b9f-bbf4-b8ab6c9fd327',
      );
    },
    act: (cubit) async {
      await cubit.generate(request);
      await cubit.generate(request);
    },
    expect: () => [
      const CreateItineraryState.generating(),
      isA<CreateItineraryState>().having(
        (state) => state.status,
        'status',
        CreateItineraryStatus.failure,
      ),
      const CreateItineraryState.generating(),
      isA<CreateItineraryState>().having(
        (state) => state.status,
        'status',
        CreateItineraryStatus.failure,
      ),
    ],
    verify: (cubit) {
      final failing = repository as _FailingRepository;
      expect(failing.keys, hasLength(2));
      expect(failing.keys.toSet(), hasLength(1));
    },
  );

  blocTest<CreateItineraryCubit, CreateItineraryState>(
    'rotates the key after a conflict before retrying the same form',
    build: () {
      repository = _ConflictRepository();
      var keyNumber = 0;
      return CreateItineraryCubit(
        repository: repository,
        operationKeyFactory: () => 'operation-${++keyNumber}',
      );
    },
    act: (cubit) async {
      await cubit.generate(request);
      await cubit.generate(request);
    },
    expect: () => [
      const CreateItineraryState.generating(),
      isA<CreateItineraryState>().having(
        (state) => state.status,
        'status',
        CreateItineraryStatus.failure,
      ),
      const CreateItineraryState.generating(),
      isA<CreateItineraryState>().having(
        (state) => state.status,
        'status',
        CreateItineraryStatus.failure,
      ),
    ],
    verify: (_) {
      final conflict = repository as _ConflictRepository;
      expect(conflict.keys, hasLength(2));
      expect(conflict.keys.toSet(), hasLength(2));
    },
  );

  blocTest<CreateItineraryCubit, CreateItineraryState>(
    'creates a new idempotency key when the request changes after a failure',
    build: () {
      repository = _FailingRepository();
      var keyNumber = 0;
      return CreateItineraryCubit(
        repository: repository,
        operationKeyFactory: () => 'operation-${++keyNumber}',
      );
    },
    act: (cubit) async {
      await cubit.generate(request);
      await cubit.generate(
        const ItineraryGenerationRequest(
          startAt: '2026-10-20T08:00:00+07:00',
          timeZoneId: 'Asia/Ho_Chi_Minh',
          startLatitude: 16.0544,
          startLongitude: 108.2022,
          explorationLatitude: 16.0471,
          explorationLongitude: 108.2068,
          returnToStart: true,
          availableMinutes: 360,
          transportMode: TransportMode.motorbike,
          searchRadiusKm: 10,
          mandatoryPoiIds: [],
          restPreference: RestPreference.auto,
        ),
      );
    },
    expect: () => [
      const CreateItineraryState.generating(),
      isA<CreateItineraryState>().having(
        (state) => state.status,
        'status',
        CreateItineraryStatus.failure,
      ),
      const CreateItineraryState.generating(),
      isA<CreateItineraryState>().having(
        (state) => state.status,
        'status',
        CreateItineraryStatus.failure,
      ),
    ],
    verify: (cubit) {
      final failing = repository as _FailingRepository;
      expect(failing.keys, hasLength(2));
      expect(failing.keys.toSet(), hasLength(2));
    },
  );

  blocTest<CreateItineraryCubit, CreateItineraryState>(
    'a busy backend keeps the key so the retry cannot create a second draft',
    build: () {
      repository = _FailingRepository(
        const RateLimitFailure(
          'Hệ thống đang bận, vui lòng thử lại sau giây lát.',
        ),
      );
      var next = 0;
      return CreateItineraryCubit(
        repository: repository,
        operationKeyFactory: () => 'key-${++next}',
      );
    },
    act: (cubit) async {
      await cubit.generate(request);
      await cubit.generate(request);
    },
    expect: () => [
      const CreateItineraryState.generating(),
      const CreateItineraryState.failure(
        'Hệ thống đang bận, vui lòng thử lại sau giây lát.',
      ),
      const CreateItineraryState.generating(),
      const CreateItineraryState.failure(
        'Hệ thống đang bận, vui lòng thử lại sau giây lát.',
      ),
    ],
    verify: (cubit) {
      expect((repository as _FailingRepository).keys, ['key-1', 'key-1']);
    },
  );

  test('BUG-06: a one-day request counts the wait down too', () {
    fakeAsync((async) {
      final cubit = CreateItineraryCubit(
        repository: _FailingRepository(
          const RateLimitFailure('Vui lòng đợi 2 giây rồi thử lại.', 2),
        ),
      );

      unawaited(cubit.generate(request));
      async.flushMicrotasks();
      expect(cubit.state.retryAfterSeconds, 2);
      expect(cubit.state.isMultiDayFailure, isFalse);

      async.elapse(const Duration(seconds: 1));
      expect(cubit.state.retryAfterSeconds, 1);
      async.elapse(const Duration(seconds: 1));
      expect(cubit.state.retryAfterSeconds, 0);
      expect(
        cubit.state.message,
        'Bạn có thể thử tạo lại lịch trình ngay bây giờ.',
      );
      unawaited(cubit.close());
      async.flushMicrotasks();
    });
  });

  group('BUG-01: a plan that would be very late', () {
    PlanFeasibility answer(int requiredMinutes) => PlanFeasibility(
      feasible: false,
      requiredMinutes: requiredMinutes,
      options: const [],
      blockedPlaces: const [],
    );

    test('is asked about before anything is created', () async {
      final repository = _FailingRepository();
      final cubit = CreateItineraryCubit(
        repository: repository,
        feasibilityRepository: _AnsweringPreviewRepository(answer(600)),
      );

      await cubit.generate(request, checkLate: true);

      expect(cubit.state.status, CreateItineraryStatus.veryLate);
      expect(cubit.state.latePlan?.lateMinutes, 120);
      expect(repository.keys, isEmpty);

      await cubit.generate(request);
      expect(repository.keys, hasLength(1));
      await cubit.close();
    });

    test('is created at once when it is only a little late', () async {
      final repository = _FailingRepository();
      final cubit = CreateItineraryCubit(
        repository: repository,
        feasibilityRepository: _AnsweringPreviewRepository(answer(500)),
      );

      await cubit.generate(request, checkLate: true);

      expect(repository.keys, hasLength(1));
      await cubit.close();
    });

    test('is created when the check itself fails', () async {
      final repository = _FailingRepository();
      final cubit = CreateItineraryCubit(
        repository: repository,
        feasibilityRepository: _CountingPreviewRepository(),
      );

      await cubit.generate(request, checkLate: true);

      expect(repository.keys, hasLength(1));
      await cubit.close();
    });
  });

  test(
    'does not emit a late generation result after the cubit is closed',
    () async {
      final repository = _DelayedRepository();
      final cubit = CreateItineraryCubit(
        repository: repository,
        operationKeyFactory: () => 'operation',
      );

      final generation = cubit.generate(request);
      await cubit.close();
      repository.complete(request, _generatedItinerary);
      await generation;

      expect(cubit.state.status, CreateItineraryStatus.generating);
    },
  );

  test(
    'ignores a stale generation result after a newer request starts',
    () async {
      final repository = _DelayedRepository();
      final cubit = CreateItineraryCubit(
        repository: repository,
        operationKeyFactory: () => 'operation-${repository.calls + 1}',
      );
      const newerRequest = ItineraryGenerationRequest(
        startAt: '2026-10-20T08:00:00+07:00',
        timeZoneId: 'Asia/Ho_Chi_Minh',
        startLatitude: 16.0544,
        startLongitude: 108.2022,
        explorationLatitude: 16.0471,
        explorationLongitude: 108.2068,
        returnToStart: true,
        availableMinutes: 360,
        transportMode: TransportMode.motorbike,
        searchRadiusKm: 10,
        mandatoryPoiIds: [],
        restPreference: RestPreference.auto,
      );

      final first = cubit.generate(request);
      final second = cubit.generate(newerRequest);
      repository.complete(newerRequest, _generatedItinerary);
      await second;
      repository.complete(request, _generatedItinerary);
      await first;

      expect(cubit.state.status, CreateItineraryStatus.success);
      await cubit.close();
    },
  );

  group('UC-10 multi-day generateTrip', () {
    CreateTripRequest tripRequest({String? title = 'Đà Nẵng 2 ngày'}) =>
        CreateTripRequest(
          title: title,
          startDate: DateTime(2026, 12, 21),
          days: const [TripDayHours.standard, TripDayHours.standard],
          timeZoneId: 'Asia/Ho_Chi_Minh',
          startLatitude: 16.0544,
          startLongitude: 108.2022,
          explorationLatitude: 16.0471,
          explorationLongitude: 108.2068,
          searchRadiusKm: 10,
          transportMode: TransportMode.motorbike,
          restPreference: RestPreference.auto,
          mandatoryPoiIds: const [12],
        );

    final sampleTrip = MultiDayTrip(
      tripId: 7,
      title: 'Đà Nẵng 2 ngày',
      startDate: DateTime.utc(2026, 12, 21),
      dayCount: 2,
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

    test(
      'reuses Idempotency-Key on 503 retry and rotates on payload change',
      () async {
        final tripRepo = _FakeTripRepository(
          outcomes: [
            const ServerFailure('Dịch vụ tạm gián đoạn. Vui lòng thử lại.'),
            sampleTrip,
          ],
        );
        var keyNo = 0;
        final cubit = CreateItineraryCubit(
          repository: _FailingRepository(),
          tripRepository: tripRepo,
          operationKeyFactory: () => 'trip-key-${++keyNo}',
        );

        await cubit.generateTrip(tripRequest());
        expect(cubit.state.status, CreateItineraryStatus.failure);
        await cubit.generateTrip(tripRequest());
        expect(cubit.state.status, CreateItineraryStatus.success);
        expect(cubit.state.tripResult, sampleTrip);
        expect(tripRepo.keys, ['trip-key-1', 'trip-key-1']);

        // Changed payload after another failure gets a fresh key.
        tripRepo.outcomes.addAll([
          const ServerFailure('Lỗi tạm thời'),
          const ServerFailure('Lỗi tạm thời'),
        ]);
        await cubit.generateTrip(tripRequest(title: 'A'));
        await cubit.generateTrip(tripRequest(title: 'B'));
        expect(tripRepo.keys.sublist(2), ['trip-key-2', 'trip-key-3']);
        await cubit.close();
      },
    );

    test('rotates key on 409 payload mismatch', () async {
      final tripRepo = _FakeTripRepository(
        outcomes: [const ConflictFailure('Xung đột', null, true), sampleTrip],
      );
      var keyNo = 0;
      final cubit = CreateItineraryCubit(
        repository: _FailingRepository(),
        tripRepository: tripRepo,
        operationKeyFactory: () => 'trip-key-${++keyNo}',
      );

      await cubit.generateTrip(tripRequest());
      await cubit.generateTrip(tripRequest());
      expect(tripRepo.keys, ['trip-key-1', 'trip-key-2']);
      await cubit.close();
    });

    test(
      '422 does not call previewPlan and does not flag InfeasibleScheduleDialog',
      () async {
        final previewRepo = _CountingPreviewRepository();
        final tripRepo = _FakeTripRepository(
          outcomes: [
            const ConstraintFailure('Ngày 2 không xếp được lịch trình.', 2),
          ],
        );
        final cubit = CreateItineraryCubit(
          repository: _FailingRepository(),
          feasibilityRepository: previewRepo,
          tripRepository: tripRepo,
          operationKeyFactory: () => 'trip-key-1',
        );

        await cubit.generateTrip(tripRequest());

        expect(previewRepo.calls, 0);
        expect(cubit.state.status, CreateItineraryStatus.failure);
        expect(cubit.state.isConstraintFailure, isFalse);
        expect(cubit.state.isMultiDayFailure, isTrue);
        expect(cubit.state.message, contains('Ngày 2'));
        await cubit.close();
      },
    );

    test('429 starts a 1-second countdown and cancels cleanly on close', () {
      fakeAsync((async) {
        final tripRepo = _FakeTripRepository(
          outcomes: [
            const RateLimitFailure(
              'Bạn thao tác quá nhanh. Vui lòng đợi 3 giây rồi thử lại.',
              3,
            ),
          ],
        );
        final cubit = CreateItineraryCubit(
          repository: _FailingRepository(),
          tripRepository: tripRepo,
          operationKeyFactory: () => 'trip-key-1',
        );
        final countdowns = <int?>[];
        final sub = cubit.stream.listen(
          (s) => countdowns.add(s.retryAfterSeconds),
        );

        unawaited(cubit.generateTrip(tripRequest()));
        async.flushMicrotasks();
        expect(cubit.state.retryAfterSeconds, 3);

        async.elapse(const Duration(seconds: 1));
        expect(cubit.state.retryAfterSeconds, 2);
        expect(
          cubit.state.message,
          'Bạn thao tác quá nhanh. Vui lòng đợi 2 giây rồi thử lại.',
        );

        async.elapse(const Duration(seconds: 2));
        expect(cubit.state.retryAfterSeconds, 0);
        expect(
          cubit.state.message,
          'Bạn có thể thử tạo lại chuyến đi ngay bây giờ.',
        );
        expect(cubit.state.message, isNot(contains('Vui lòng đợi')));
        expect(cubit.state.message, isNot(contains('3 giây')));

        unawaited(sub.cancel());
        unawaited(cubit.close());
        async.flushMicrotasks();
        expect(countdowns, [null, 3, 2, 1, 0]);
      });
    });

    test('404 surfaces feature-disabled Vietnamese message', () async {
      final tripRepo = _FakeTripRepository(
        outcomes: [
          const NotFoundFailure(
            'Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống.',
          ),
        ],
      );
      final cubit = CreateItineraryCubit(
        repository: _FailingRepository(),
        tripRepository: tripRepo,
      );

      await cubit.generateTrip(tripRequest());

      expect(
        cubit.state.message,
        'Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống.',
      );
      await cubit.close();
    });
  });
}

final class _FakeTripRepository implements TripRepository {
  _FakeTripRepository({required List<Object> outcomes})
    : outcomes = List<Object>.from(outcomes);

  final List<Object> outcomes;
  final keys = <String>[];

  @override
  Future<MultiDayTrip> createTrip({
    required CreateTripRequest request,
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    final next = outcomes.removeAt(0);
    if (next is MultiDayTrip) return next;
    throw next;
  }

  @override
  Future<MultiDayTrip> getTrip(int tripId) => throw UnimplementedError();
}

final class _AnsweringPreviewRepository implements PlanFeasibilityRepository {
  const _AnsweringPreviewRepository(this.answer);

  final PlanFeasibility answer;

  @override
  Future<PlanFeasibility> previewPlan({
    required ItineraryGenerationRequest request,
  }) async => answer;
}

final class _CountingPreviewRepository implements PlanFeasibilityRepository {
  int calls = 0;

  @override
  Future<PlanFeasibility> previewPlan({
    required ItineraryGenerationRequest request,
  }) async {
    calls++;
    throw UnimplementedError();
  }
}

const _generatedItinerary = GeneratedItinerary(
  schedulingRequestId: 1,
  itineraryId: 2,
  title: 'Generated itinerary',
  status: 'Draft',
  totalEstimatedCost: 0,
  totalDurationMinutes: 120,
  items: [],
);

final class _FailingRepository implements ItineraryRepository {
  _FailingRepository([this.error]);

  final Object? error;
  final keys = <String>[];

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    throw error ?? Exception('offline');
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

final class _ConflictRepository implements ItineraryRepository {
  final keys = <String>[];

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    throw ConflictFailure();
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

final class _DelayedRepository implements ItineraryRepository {
  final requests = <String, Completer<GeneratedItinerary>>{};
  var calls = 0;

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) {
    calls++;
    final requestKey = request.availableMinutes.toString();
    return (requests[requestKey] ??= Completer<GeneratedItinerary>()).future;
  }

  void complete(ItineraryGenerationRequest request, GeneratedItinerary result) {
    requests[request.availableMinutes.toString()]!.complete(result);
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
