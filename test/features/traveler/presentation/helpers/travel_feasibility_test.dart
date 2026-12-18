import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/travel_feasibility.dart';

void main() {
  const center = (latitude: 16.0544, longitude: 108.2022);
  const near = (latitude: 16.0611, longitude: 108.2275);
  // About 23 km west of the centre.
  const far = (latitude: 15.9977, longitude: 107.9881);

  TravelFeasibility? estimate({
    List<GeoPoint> places = const [far],
    TransportMode mode = TransportMode.motorbike,
    int available = 120,
    GeoPoint? end,
    bool multiDay = false,
  }) => estimateTravelFeasibility(
    start: center,
    end: end,
    places: places,
    transportMode: mode,
    availableMinutes: available,
    multiDayEnabled: multiDay,
  );

  group('estimateTravelFeasibility (BUG-04)', () {
    test('uses the farthest chosen place, not only the first one', () {
      final result = estimate(places: const [near, far]);
      expect(result!.transitMinutes, estimate()!.transitMinutes);
      expect(result.isWarning, isTrue);
    });

    test('suggests at least six hours when more time helps', () {
      expect(
        estimate()!.message,
        'Thời gian di chuyển 2 chiều (~1.4h) chiếm hơn một nửa chuyến đi. '
        'Bạn nên tăng thời lượng lên từ 6 giờ để có thời gian trải nghiệm '
        'trọn vẹn.',
      );
    });

    test('never asks a walker for more than one day can hold', () {
      expect(
        estimate(mode: TransportMode.walking, available: 480)!.message,
        'Thời gian di chuyển 2 chiều (~10.6h) chiếm hơn một nửa chuyến đi. '
        'Bạn nên đổi sang xe máy hoặc ô tô, hoặc chọn điểm gần hơn.',
      );
    });

    test('offers several days only when that form exists', () {
      const veryFar = (latitude: 12.2388, longitude: 109.1967);
      expect(
        estimate(places: const [veryFar])!.message,
        endsWith('Bạn nên chọn điểm gần hơn.'),
      );
      expect(
        estimate(places: const [veryFar], multiDay: true)!.message,
        endsWith('Bạn nên chọn điểm gần hơn hoặc lập chuyến nhiều ngày.'),
      );
    });

    test('counts the way to another end point', () {
      final back = estimate();
      final oneWay = estimate(end: far);
      expect(oneWay!.transitMinutes, lessThan(back!.transitMinutes));
    });

    test('no warning for a near place', () {
      expect(estimate(places: const [near])!.isWarning, isFalse);
      expect(estimate(places: const []), isNull);
    });
  });

  test('mayBeVeryLate asks the server only when time looks short', () {
    expect(mayBeVeryLate(10, 2, 480), isFalse);
    expect(mayBeVeryLate(70, 1, 120), isTrue);
    expect(mayBeVeryLate(60, 6, 400), isTrue);
  });

  group('veryLatePlanOf (BUG-01)', () {
    PlanOption option(PlanOptionKind kind, {List<int> dropped = const []}) =>
        PlanOption(
          kind: kind,
          startAtUtc: DateTime.utc(2026, 12, 20),
          availableMinutes: 480,
          mandatoryPoiIds: const [],
          allowShorterVisits: false,
          endAtUtc: DateTime.utc(2026, 12, 20, 8),
          droppedPoiIds: dropped,
        );
    PlanFeasibility answer({
      bool feasible = false,
      int? required = 600,
      String reason = 'ExceedsEndTime',
      List<PlanOption> options = const [],
    }) => PlanFeasibility(
      feasible: feasible,
      requiredMinutes: required,
      blockedPlaces: [BlockedPlace(poiId: 1, poiName: 'A', reason: reason)],
      options: options,
    );

    test('reports how late and which places to leave out', () {
      final late = veryLatePlanOf(
        answer(
          options: [
            option(PlanOptionKind.dropPlaces, dropped: const [7]),
          ],
        ),
        480,
      );
      expect(late!.lateMinutes, 120);
      expect(late.droppedPoiIds, [7]);
    });

    test('stays quiet under one hour, when feasible, or without an answer', () {
      expect(veryLatePlanOf(answer(required: 539), 480), isNull);
      expect(veryLatePlanOf(answer(required: 540), 480), isNotNull);
      expect(veryLatePlanOf(answer(feasible: true), 480), isNull);
      expect(veryLatePlanOf(null, 480), isNull);
    });

    test('leaves other reasons and budget problems to creation', () {
      expect(veryLatePlanOf(answer(reason: 'ClosedThatDay'), 480), isNull);
      expect(
        veryLatePlanOf(
          answer(
            required: null,
            options: [option(PlanOptionKind.increaseBudget)],
          ),
          480,
        ),
        isNull,
      );
    });

    test('a plan that does not fit before midnight has no late minutes', () {
      final late = veryLatePlanOf(answer(required: null), 480);
      expect(late, isNotNull);
      expect(late!.lateMinutes, isNull);
    });
  });
}
