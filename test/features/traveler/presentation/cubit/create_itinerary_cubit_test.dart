import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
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
