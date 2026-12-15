import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_detail_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

void main() {
  test(
    'UC-10: reads tripId, dayNo and dayCount and keeps them on withItems',
    () {
      final data = <String, dynamic>{
        'itineraryId': 10,
        'schedulingRequestId': 20,
        'version': 1,
        'status': 'Draft',
        'canManage': true,
        'totalDurationMinutes': 60,
        'items': <dynamic>[],
      };

      final single = ItineraryDetailModel.fromJson(data).toEntity();
      expect(single.tripId, isNull);
      expect(single.dayNo, isNull);
      expect(single.dayCount, isNull);

      final day = ItineraryDetailModel.fromJson({
        ...data,
        'tripId': 7,
        'dayNo': 3,
        'dayCount': 4,
      }).toEntity();
      expect(day.tripId, 7);
      expect(day.dayNo, 3);
      expect(day.dayCount, 4);

      final refreshed = day.withItems(const []);
      expect(refreshed.tripId, 7);
      expect(refreshed.dayNo, 3);
      expect(refreshed.dayCount, 4);
      expect(refreshed, day);
    },
  );

  test('preserves confirmed service bookings when itinerary items refresh', () {
    final data = <String, dynamic>{
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'version': 1,
      'status': 'Active',
      'canManage': true,
      'totalDurationMinutes': 60,
      'items': [],
    };
    expect(
      ItineraryDetailModel.fromJson(data).toEntity().bookedServices,
      isEmpty,
    );
    final detail = ItineraryDetailModel.fromJson({
      ...data,
      'bookedServices': [
        {
          'id': 42,
          'serviceName': 'Double room',
          'startAtUtc': '2026-12-01T07:00:00Z',
          'quantity': 2,
          'status': 'Confirmed',
        },
      ],
    }).toEntity();
    final service = detail.withItems([]).bookedServices.single;
    expect(service.id, 42);
    expect(service.status, 'Confirmed');
    expect(service.startsAt, DateTime.utc(2026, 12, 1, 7));
  });

  // ADR-002 (G2/G3): the backend says how the schedule was produced; older
  // backends and malformed values leave it null instead of failing the page.
  test('parses schedule provenance and tolerates its absence', () {
    Map<String, dynamic> base() => {
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'version': 1,
      'status': 'Draft',
      'canManage': true,
      'totalDurationMinutes': 60,
      'items': <dynamic>[],
    };

    final fallback = ItineraryDetailModel.fromJson({
      ...base(),
      'provenance': {
        'solverOutcome': 'heuristic_fallback_csp_time_limit',
        'solverKind': 'CspFallback',
        'objectiveMode': 'Lexicographic',
        'searchCompleted': false,
        'timeOfDayRefined': false,
      },
    }).toEntity();

    expect(
      fallback.provenance,
      const ScheduleProvenance(
        solverOutcome: 'heuristic_fallback_csp_time_limit',
        solverKind: 'CspFallback',
        objectiveMode: 'Lexicographic',
        searchCompleted: false,
        timeOfDayRefined: false,
      ),
    );
    expect(fallback.provenance!.isHeuristicFallback, isTrue);
    expect(ItineraryDetailModel.fromJson(base()).toEntity().provenance, isNull);
    expect(
      ItineraryDetailModel.fromJson({
        ...base(),
        'provenance': {'solverKind': 'Csp'},
      }).toEntity().provenance,
      isNull,
    );
  });

  test('parses rest item, unavailable POI, and nullable fields safely', () {
    final detail = ItineraryDetailModel.fromJson({
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'title': 'Da Nang day',
      'version': 2,
      'status': 'Draft',
      'validFrom': '2026-09-20T01:00:00Z',
      'validTo': '2026-09-20T08:00:00Z',
      'canManage': true,
      'totalEstimatedCost': 150000,
      'totalDurationMinutes': 420,
      'items': [
        {
          'itemId': 1,
          'sequenceNo': 1,
          'poiId': null,
          'poiName': null,
          'category': null,
          'kind': 'Rest',
          'plannedArrival': '2026-09-20T04:00:00Z',
          'plannedDeparture': '2026-09-20T04:30:00Z',
          'travelDurationFromPreviousMinutes': 15,
          'stayDurationMinutes': 30,
          'estimatedCost': null,
          'isMandatory': false,
          'recommendationReason': 'Free/rest time',
          'isUnavailable': false,
        },
        {
          'itemId': 2,
          'sequenceNo': 2,
          'poiId': 99,
          'poiName': 'Closed museum',
          'category': 'Museum',
          'kind': 'Visit',
          'plannedArrival': '2026-09-20T05:00:00Z',
          'plannedDeparture': '2026-09-20T06:00:00Z',
          'travelDurationFromPreviousMinutes': 30,
          'stayDurationMinutes': 60,
          'estimatedCost': 150000,
          'isMandatory': true,
          'recommendationReason': 'Must-see',
          'isUnavailable': true,
        },
      ],
    }).toEntity();

    expect(detail.version, 2);
    expect(detail.items, hasLength(2));
    expect(detail.items.first.itemKind, ItineraryItemKind.rest);
    expect(detail.items.last.isUnavailable, isTrue);
    expect(detail.items.first.poiId, isNull);
  });

  test('rejects an unknown item kind', () {
    expect(
      () => ItineraryDetailModel.fromJson({
        'itineraryId': 1,
        'schedulingRequestId': 2,
        'version': 1,
        'status': 'Draft',
        'canManage': false,
        'totalDurationMinutes': 1,
        'items': [
          {
            'itemId': 1,
            'sequenceNo': 1,
            'kind': 'Unknown',
            'plannedArrival': '2026-09-20T05:00:00Z',
            'plannedDeparture': '2026-09-20T06:00:00Z',
            'stayDurationMinutes': 60,
            'isMandatory': false,
            'isUnavailable': false,
          },
        ],
      }).toEntity(),
      throwsFormatException,
    );
  });

  test('reads whether the trip is being navigated, defaulting to false', () {
    Map<String, dynamic> json([Object? flag]) => {
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'title': null,
      'version': 1,
      'status': 'Active',
      'validFrom': null,
      'validTo': null,
      'canManage': true,
      'totalEstimatedCost': 0,
      'totalDurationMinutes': 60,
      'items': <Object>[],
      'isNavigationInProgress': ?flag,
    };

    expect(
      ItineraryDetailModel.fromJson(json(true)).toEntity().canEdit,
      isFalse,
    );
    expect(
      ItineraryDetailModel.fromJson(json()).toEntity().isNavigationInProgress,
      isFalse,
    );
  });

  test('reads the Review 2 trip and leg fields', () {
    final detail = ItineraryDetailModel.fromJson({
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'title': 'Da Nang day',
      'version': 3,
      'status': 'Draft',
      'validFrom': '2026-09-20T01:00:00Z',
      'validTo': '2026-09-20T08:00:00Z',
      'canManage': true,
      'totalEstimatedCost': 235000,
      'totalDurationMinutes': 420,
      'transportMode': 'Motorbike',
      'budgetVnd': 800000,
      'startLocation': {
        'latitude': 16.06,
        'longitude': 108.22,
        'address': 'Hotel',
      },
      'endLocation': {'latitude': 16.07, 'longitude': 108.23, 'address': null},
      'items': [
        {
          'itemId': 1,
          'sequenceNo': 1,
          'poiId': 7,
          'poiName': 'Cham Museum',
          'category': 'Museum',
          'kind': 'Visit',
          'plannedArrival': '2026-09-20T01:10:00Z',
          'plannedDeparture': '2026-09-20T02:10:00Z',
          'travelDurationFromPreviousMinutes': 10,
          'stayDurationMinutes': 60,
          'estimatedCost': 60000,
          'isMandatory': true,
          'recommendationReason': null,
          'isUnavailable': false,
          'latitude': 16.0603,
          'longitude': 108.2234,
          'costKind': 'AdmissionTicket',
          'travelDistanceFromPreviousMeters': 9400,
          'transportModeFromPrevious': 'Walking',
          'address': '2 2 Thang 9',
        },
        {
          'itemId': 2,
          'sequenceNo': 2,
          'poiId': 8,
          'poiName': 'Noodle house',
          'category': 'Food & Drink',
          'kind': 'Visit',
          'plannedArrival': '2026-09-20T02:30:00Z',
          'plannedDeparture': '2026-09-20T03:30:00Z',
          'travelDurationFromPreviousMinutes': 20,
          'stayDurationMinutes': 60,
          'estimatedCost': 85000,
          'isMandatory': false,
          'recommendationReason': null,
          'isUnavailable': false,
          'costKind': 'AverageSpend',
        },
      ],
    }).toEntity();

    expect(detail.transportMode, TransportMode.motorbike);
    expect(detail.budgetVnd, 800000);
    expect(
      detail.startLocation,
      const ItineraryLocation(
        latitude: 16.06,
        longitude: 108.22,
        address: 'Hotel',
      ),
    );
    expect(detail.endLocation?.address, isNull);
    final museum = detail.items.first;
    expect(museum.travelDistanceFromPreviousMeters, 9400);
    expect(museum.transportModeFromPrevious, TransportMode.walking);
    expect(museum.costKind, CostKind.admissionTicket);
    expect(museum.address, '2 2 Thang 9');
    expect(museum.latitude, 16.0603);
    expect(museum.longitude, 108.2234);
    final food = detail.items.last;
    expect(food.costKind, CostKind.averageSpend);
    expect(food.travelDistanceFromPreviousMeters, isNull);
    expect(food.transportModeFromPrevious, isNull);
    expect(food.latitude, isNull);
  });

  test('older responses leave the Review 2 fields empty', () {
    final detail = ItineraryDetailModel.fromJson({
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'version': 1,
      'status': 'Draft',
      'canManage': true,
      'totalDurationMinutes': 60,
      'items': <Object>[],
    }).toEntity();

    expect(detail.transportMode, isNull);
    expect(detail.budgetVnd, isNull);
    expect(detail.startLocation, isNull);
    expect(detail.endLocation, isNull);
  });

  test('parses friendlyExplanation of an item and tolerates its absence', () {
    Map<String, dynamic> item({Object? friendly, bool include = true}) => {
      'itemId': 1,
      'sequenceNo': 1,
      'poiId': 99,
      'poiName': 'Museum',
      'category': 'Museum',
      'kind': 'Visit',
      'plannedArrival': '2026-09-20T05:00:00Z',
      'plannedDeparture': '2026-09-20T06:00:00Z',
      'stayDurationMinutes': 60,
      'isMandatory': false,
      'recommendationReason': 'Template reason',
      'isUnavailable': false,
      if (include) 'friendlyExplanation': friendly,
    };
    Map<String, dynamic> detail(Map<String, dynamic> item) => {
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'version': 1,
      'status': 'Draft',
      'canManage': true,
      'totalDurationMinutes': 60,
      'items': [item],
    };

    ItineraryDetailItem parse(Map<String, dynamic> json) =>
        ItineraryDetailModel.fromJson(detail(json)).toEntity().items.single;

    expect(
      parse(item(friendly: 'AI sentence')).friendlyExplanation,
      'AI sentence',
    );
    expect(parse(item(friendly: null)).friendlyExplanation, isNull);
    expect(parse(item(include: false)).friendlyExplanation, isNull);
    expect(
      parse(item(friendly: 'AI sentence')),
      isNot(equals(parse(item(friendly: 'Other')))),
    );
  });

  test(
    'parses initialLeg, returnLeg, location.name, tolerates legacy/malformed, and preserves in withItems',
    () {
      final detail = ItineraryDetailModel.fromJson({
        'itineraryId': 10,
        'schedulingRequestId': 20,
        'version': 1,
        'status': 'Draft',
        'canManage': true,
        'totalDurationMinutes': 60,
        'startLocation': {
          'latitude': 16.068,
          'longitude': 108.214,
          'address': null,
          'name': 'Chợ Cồn',
        },
        'endLocation': {
          'latitude': 16.07,
          'longitude': 108.25,
          'address': 'Phước Mỹ',
          'name': 'Bãi biển Mỹ Khê',
        },
        'initialLeg': {
          'durationMinutes': 11,
          'distanceMeters': 4500,
          'transportMode': 'Motorbike',
        },
        'returnLeg': {
          'durationMinutes': 0,
          'distanceMeters': null,
          'transportMode': 'Car',
        },
        'items': <Object>[],
      }).toEntity();

      expect(detail.startLocation?.name, 'Chợ Cồn');
      expect(detail.endLocation?.name, 'Bãi biển Mỹ Khê');
      expect(detail.endLocation?.address, 'Phước Mỹ');
      expect(
        detail.initialLeg,
        const ItineraryBoundaryLeg(
          durationMinutes: 11,
          distanceMeters: 4500,
          transportMode: TransportMode.motorbike,
        ),
      );
      expect(
        detail.returnLeg,
        const ItineraryBoundaryLeg(
          durationMinutes: 0,
          distanceMeters: null,
          transportMode: TransportMode.car,
        ),
      );

      final refreshed = detail.withItems(const []);
      expect(refreshed.initialLeg, detail.initialLeg);
      expect(refreshed.returnLeg, detail.returnLeg);

      final malformed = ItineraryDetailModel.fromJson({
        'itineraryId': 10,
        'schedulingRequestId': 20,
        'version': 1,
        'status': 'Draft',
        'canManage': true,
        'totalDurationMinutes': 60,
        'initialLeg': {
          'durationMinutes': -5,
          'distanceMeters': 100,
          'transportMode': 'Motorbike',
        },
        'returnLeg': {
          'durationMinutes': 10,
          'distanceMeters': 100,
          'transportMode': 'Plane',
        },
        'items': <Object>[],
      }).toEntity();
      expect(malformed.initialLeg, isNull);
      expect(malformed.returnLeg, isNull);
    },
  );

  test(
    'parses UC-10 draft overflow, isStayCustom, and addedByFill and preserves them in copies',
    () {
      final detail = ItineraryDetailModel.fromJson({
        'itineraryId': 10,
        'schedulingRequestId': 20,
        'version': 1,
        'status': 'Draft',
        'canManage': true,
        'totalDurationMinutes': 570,
        'overflow': {
          'windowEndUtc': '2026-12-12T07:00:00+00:00',
          'plannedReturnUtc': '2026-12-12T08:30:00+00:00',
          'lateMinutes': 90,
          'unplacedPoiIds': [3801, 3802],
        },
        'items': [
          {
            'itemId': 1,
            'sequenceNo': 1,
            'poiId': 101,
            'poiName': 'Cầu Vàng',
            'kind': 'Visit',
            'plannedArrival': '2026-12-12T00:00:00Z',
            'plannedDeparture': '2026-12-12T00:45:00Z',
            'stayDurationMinutes': 45,
            'isMandatory': true,
            'isUnavailable': false,
            'isStayCustom': true,
            'addedByFill': false,
          },
          {
            'itemId': 2,
            'sequenceNo': 2,
            'poiId': 102,
            'poiName': 'Chùa Linh Ứng',
            'kind': 'Visit',
            'plannedArrival': '2026-12-12T01:00:00Z',
            'plannedDeparture': '2026-12-12T01:30:00Z',
            'stayDurationMinutes': 30,
            'isMandatory': false,
            'isUnavailable': false,
            'isStayCustom': false,
            'addedByFill': true,
          },
        ],
      }).toEntity();

      expect(
        detail.overflow,
        ItineraryOverflow(
          windowEndUtc: DateTime.utc(2026, 12, 12, 7),
          plannedReturnUtc: DateTime.utc(2026, 12, 12, 8, 30),
          lateMinutes: 90,
          unplacedPoiIds: const [3801, 3802],
        ),
      );
      expect(detail.items[0].isStayCustom, isTrue);
      expect(detail.items[0].addedByFill, isFalse);
      expect(detail.items[1].isStayCustom, isFalse);
      expect(detail.items[1].addedByFill, isTrue);

      final refreshed = detail.withItems([
        detail.items[0].withFriendlyExplanation('Mới'),
      ]);
      expect(refreshed.overflow, detail.overflow);
      expect(refreshed.items.single.isStayCustom, isTrue);

      final legacy = ItineraryDetailModel.fromJson({
        'itineraryId': 10,
        'schedulingRequestId': 20,
        'version': 1,
        'status': 'Draft',
        'canManage': true,
        'totalDurationMinutes': 60,
        'items': <Object>[],
      }).toEntity();
      expect(legacy.overflow, isNull);
    },
  );
}
