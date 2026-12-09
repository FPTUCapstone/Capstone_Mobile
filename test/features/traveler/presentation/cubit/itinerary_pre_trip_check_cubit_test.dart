import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_pre_trip_check_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_pre_trip_check_cubit.dart';

// 09/12/2026 20:00 in Vietnam (UTC+7).
final _now = DateTime.utc(2026, 12, 9, 13);

ItineraryDetail _detail({
  int id = 42,
  String status = 'Active',
  DateTime? firstArrival,
}) {
  final arrival =
      firstArrival ?? DateTime.utc(2026, 12, 10, 2); // 09:00 tomorrow
  return ItineraryDetail(
    itineraryId: id,
    schedulingRequestId: 7,
    title: 'Đà Nẵng',
    version: 1,
    status: status,
    validFrom: arrival,
    validTo: arrival.add(const Duration(hours: 2)),
    canManage: true,
    totalEstimatedCost: 0,
    totalDurationMinutes: 60,
    items: [
      ItineraryDetailItem(
        itemId: 9,
        sequenceNo: 1,
        poiId: 41,
        poiName: 'Bãi biển Mỹ Khê',
        category: null,
        itemKind: ItineraryItemKind.visit,
        plannedArrival: arrival,
        plannedDeparture: arrival.add(const Duration(hours: 1)),
        travelDurationFromPreviousMinutes: null,
        stayDurationMinutes: 60,
        estimatedCost: null,
        isMandatory: false,
        recommendationReason: null,
        isUnavailable: false,
      ),
    ],
  );
}

ItineraryPreTripCheck _check(int id) => ItineraryPreTripCheck(
  itineraryId: id,
  date: '2026-12-10',
  weatherAvailable: true,
  stops: const [
    PreTripStopRisk(
      itineraryItemId: 9,
      poiId: 41,
      name: 'Bãi biển Mỹ Khê',
      risks: [PreTripRisk(code: 'pre_trip.storm', text: 'Dự báo có dông')],
    ),
  ],
);

final class _Repository implements ItineraryPreTripCheckRepository {
  final calls = <int>[];
  Object? failure;

  @override
  Future<ItineraryPreTripCheck?> getPreTripCheck(int itineraryId) async {
    calls.add(itineraryId);
    if (failure case final failure?) throw failure;
    return _check(itineraryId);
  }
}

void main() {
  late _Repository repository;
  late ItineraryPreTripCheckCubit cubit;

  setUp(() {
    repository = _Repository();
    cubit = ItineraryPreTripCheckCubit(repository: repository, now: () => _now);
  });

  tearDown(() => cubit.close());

  test(
    'an Active itinerary for tomorrow is checked once per version',
    () async {
      await cubit.load(_detail());
      await cubit.load(_detail());

      expect(repository.calls, [42]);
      expect(cubit.state.check?.stops.single.itineraryItemId, 9);

      // A swap creates a new version: it is checked again.
      await cubit.load(_detail(id: 43));
      expect(repository.calls, [42, 43]);
      expect(cubit.state.check?.itineraryId, 43);
    },
  );

  test('a trip today is checked too', () async {
    await cubit.load(_detail(firstArrival: DateTime.utc(2026, 12, 9, 14)));

    expect(repository.calls, [42]);
  });

  test('a draft or a trip after tomorrow is not checked', () async {
    await cubit.load(_detail(status: 'Draft'));
    await cubit.load(_detail(firstArrival: DateTime.utc(2026, 12, 11, 2)));

    expect(repository.calls, isEmpty);
    expect(cubit.state.check, isNull);
  });

  test('a failure shows nothing', () async {
    repository.failure = Exception('boom');

    await cubit.load(_detail());

    expect(cubit.state.check, isNull);
  });

  test('without a repository nothing is asked', () async {
    final none = ItineraryPreTripCheckCubit(repository: null, now: () => _now);
    addTearDown(none.close);

    await none.load(_detail());

    expect(none.state.check, isNull);
  });
}
