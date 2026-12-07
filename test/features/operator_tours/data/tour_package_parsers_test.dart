import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/operator_tours/data/models/tour_package_parsers.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';

Map<String, Object?> _detailJson() => {
  'id': 42,
  'title': 'Tour',
  'destination': 'Da Nang, Hoi An',
  'description': 'Description',
  'categoryId': null,
  'basePrice': 1000000,
  'durationDays': 2,
  'status': 'Rejected',
  'rejectionReason': 'Needs a better description',
  'inclusions': 'Meals',
  'exclusions': null,
  'destinations': [
    {'destinationId': 1, 'name': 'Da Nang'},
    {'destinationId': 2, 'name': 'Hoi An'},
  ],
  'cancellationPolicyTemplateId': 7,
  'cancellationPolicyRules': [
    {'daysBeforeDeparture': 30, 'cancellationFeePercent': 0},
  ],
  'itineraryItems': [
    {
      'dayNo': 1,
      'sequenceNo': 1,
      'poiId': 11,
      'plannedTime': '08:00:00',
      'stayDurationMinutes': 90,
      'notes': null,
    },
  ],
  'departures': [
    {
      'id': 5,
      'startAtUtc': '2027-03-01T01:00:00+00:00',
      'endAtUtc': '2027-03-01T09:00:00+00:00',
      'meetingPoint': 'Hotel',
      'minimumCapacity': 4,
      'totalCapacity': 20,
      'reservedCapacity': 0,
      'registrationDeadlineAtUtc': '2027-02-27T00:00:00+00:00',
      'adultPrice': 1200000,
      'childPrice': null,
      'infantPrice': 100000,
      'status': 'Scheduled',
    },
  ],
  'mediaCount': 0,
  'hasPrimaryImage': false,
  'canSubmitForReview': false,
  'reviewBlockers': ['primary_image_missing'],
  'warnings': [
    {'code': 'outside_opening_hours', 'dayNo': 1, 'sequenceNo': 1, 'poiId': 11},
  ],
  'timeZoneId': 'Asia/Bangkok',
  'highlights': 'Cable car',
  'travellerRequirements': null,
};

void main() {
  test('submission metadata is additive and UTC', () {
    final legacy = parseTourPackageDetail(_detailJson());
    expect(legacy.submissionNote, isNull);
    expect(legacy.submittedAtUtc, isNull);
    final detail = parseTourPackageDetail({
      ..._detailJson(),
      'submissionNote': 'Ready for Staff',
      'submittedAtUtc': '2026-11-18T10:00:00Z',
    });
    expect(detail.submissionNote, 'Ready for Staff');
    expect(detail.submittedAtUtc, DateTime.utc(2026, 11, 18, 10));
  });
  test('parses the full detail including readiness, warnings and terms', () {
    final detail = parseTourPackageDetail(_detailJson());

    expect(detail.status, TourPackageStatus.rejected);
    expect(detail.status.isEditable, isTrue);
    expect(detail.rejectionReason, 'Needs a better description');
    expect(detail.destinationIds, [1, 2]);
    expect(detail.destinationNames, ['Da Nang', 'Hoi An']);
    expect(detail.cancellationPolicyTemplateId, 7);
    expect(detail.cancellationFeeRules, [(30, 0)]);
    expect(detail.reviewBlockers, ['primary_image_missing']);
    expect(detail.warnings.single.code, 'outside_opening_hours');
    expect(detail.warnings.single.poiId, 11);
    expect(detail.timeZoneId, 'Asia/Bangkok');
    expect(detail.highlights, 'Cable car');
    expect(detail.travellerRequirements, isNull);
    expect(detail.departures.single.minimumCapacity, 4);
    expect(detail.departures.single.childPrice, isNull);
    expect(detail.departures.single.infantPrice, 100000);
    expect(detail.departures.single.startAtUtc.isUtc, isTrue);
    expect(detail.itineraryItems.single.plannedTime, '08:00:00');
  });

  test('an unknown status is a format error, never an editable Draft', () {
    expect(
      () => parseTourPackageDetail({..._detailJson(), 'status': 'Archived'}),
      throwsFormatException,
    );
  });

  test('a missing required field is a format error', () {
    final json = _detailJson()..remove('title');

    expect(() => parseTourPackageDetail(json), throwsFormatException);
    expect(() => parseTourPackageDetail('not json'), throwsFormatException);
  });

  test('parses a paged list', () {
    final page = parseTourPackagePage({
      'items': [
        {
          'id': 1,
          'title': 'A',
          'status': 'Published',
          'basePrice': 5,
          'durationDays': 1,
          'updatedAtUtc': '2026-10-01T00:00:00Z',
          'nextDepartureAtUtc': null,
          'destination': 'Da Nang',
        },
      ],
      'page': 1,
      'pageSize': 20,
      'totalCount': 1,
    });

    expect(page.items.single.status, TourPackageStatus.published);
    expect(page.items.single.destination, 'Da Nang');
    expect(page.totalCount, 1);
    expect(() => parseTourPackagePage([]), throwsFormatException);
  });

  test('orders media by sort order and keeps the primary flag', () {
    final media = parseTourMediaList([
      {
        'tourMediaId': 9,
        'deliveryUrl': 'b',
        'sortOrder': 2,
        'isPrimary': false,
      },
      {
        'tourMediaId': 8,
        'deliveryUrl': 'a',
        'sortOrder': 1,
        'isPrimary': true,
        'altText': 'Cover',
      },
    ]);

    expect(media.map((item) => item.id), [8, 9]);
    expect(media.first.isPrimary, isTrue);
    expect(media.first.altText, 'Cover');
  });

  test('parses destination and policy catalogues', () {
    final options = parseTourPackageOptions(
      [
        {'destinationId': 1, 'name': ' Da Nang '},
      ],
      [
        {'id': 7, 'name': 'Standard', 'description': ' '},
      ],
    );

    expect(options.destinations.single.name, 'Da Nang');
    expect(options.policies.single.description, isNull);
    expect(
      () => parseTourPackageOptions([
        {'destinationId': 0, 'name': 'x'},
      ], []),
      throwsFormatException,
    );
  });

  test(
    'parses deposit terms, version history, categories, and added departure',
    () {
      final detail = parseTourPackageDetail({
        ..._detailJson(),
        'status': 'Approved',
        'versionNo': 2,
        'publishedAtUtc': '2026-11-20T00:00:00Z',
        'allowDeposit': true,
        'depositPercent': 30,
        'balanceDueDaysBeforeDeparture': 7,
        'versions': [
          {
            'tourId': 41,
            'versionNo': 1,
            'status': 'Inactive',
            'createdAtUtc': '2026-11-01T00:00:00Z',
            'publishedAtUtc': '2026-11-02T00:00:00Z',
            'rejectionReason': null,
          },
          {
            'tourId': 42,
            'versionNo': 2,
            'status': 'Approved',
            'createdAtUtc': '2026-11-19T00:00:00Z',
            'publishedAtUtc': '2026-11-20T00:00:00Z',
            'rejectionReason': null,
          },
        ],
      });
      expect(detail.versionNo, 2);
      expect(detail.allowDeposit, isTrue);
      expect(detail.depositPercent, 30);
      expect(detail.balanceDueDaysBeforeDeparture, 7);
      expect(detail.versions.map((v) => v.versionNo), [1, 2]);
      expect(detail.isLivePublished, isTrue);

      final options = parseTourPackageOptions(
        [
          {'destinationId': 1, 'name': 'Da Nang'},
        ],
        [
          {'id': 7, 'name': 'Standard'},
        ],
        [
          {'categoryId': 3, 'code': 'BEACH', 'name': 'Coastal'},
        ],
      );
      expect(options.categories.single.name, 'Coastal');

      final departure = parseAddedDeparture({
        'tourId': 42,
        'scheduleId': 99,
        'status': 'Scheduled',
        'startAtUtc': '2027-06-01T01:00:00Z',
        'endAtUtc': '2027-06-02T09:00:00Z',
        'meetingPoint': 'Da Nang Airport',
        'minimumCapacity': 2,
        'totalCapacity': 20,
        'reservedCapacity': 0,
        'adultPrice': 2000000,
        'meetingLatitude': 16.0544,
        'meetingLongitude': 108.2022,
      });
      expect(departure.id, 99);
      expect(departure.meetingLatitude, 16.0544);
    },
  );

  test(
    'parses transport modes and structured travel-time warnings from detail and preview',
    () {
      final detail = parseTourPackageDetail({
        ..._detailJson(),
        'transportMode': 'Car',
        'itineraryItems': [
          {
            'dayNo': 1,
            'sequenceNo': 1,
            'poiId': 11,
            'plannedTime': '08:00:00',
            'stayDurationMinutes': 60,
            'transportModeToNext': 'Motorbike',
            'notes': null,
          },
        ],
        'warnings': [
          {
            'code': 'insufficient_travel_time',
            'dayNo': 1,
            'sequenceNo': 1,
            'poiId': 11,
            'targetSequenceNo': 2,
            'targetPoiId': 12,
            'fromPoiName': 'Chợ Hàn',
            'toPoiName': 'Ngũ Hành Sơn',
            'transportMode': 'Motorbike',
            'requiredTravelMinutes': 120,
            'availableMinutes': 15,
            'shortfallMinutes': 105,
            'durationSource': 'Catalog',
            'reason': null,
          },
        ],
      });

      expect(detail.transportMode, TourTransportMode.car);
      expect(
        detail.itineraryItems.single.transportModeToNext,
        TourTransportMode.motorbike,
      );
      expect(detail.warnings.single.requiredTravelMinutes, 120);
      expect(detail.warnings.single.shortfallMinutes, 105);

      final preview = parseTourItineraryWarningsResponse({
        'warnings': [
          {
            'code': 'travel_time_unverifiable',
            'dayNo': 1,
            'sequenceNo': 1,
            'targetSequenceNo': 2,
            'fromPoiName': 'Ngũ Hành Sơn',
            'toPoiName': 'Hội An',
            'transportMode': 'PublicTransit',
            'reason': 'public_transit_route_unavailable',
          },
        ],
      });

      expect(preview, hasLength(1));
      expect(preview.single.code, 'travel_time_unverifiable');
      expect(preview.single.transportMode, TourTransportMode.publicTransit);
      expect(preview.single.reason, 'public_transit_route_unavailable');

      final evaluation = parseTourItineraryEvaluation({
        'warnings': const [],
        'legs': [
          {
            'dayNo': 1,
            'fromSequenceNo': 1,
            'toSequenceNo': 2,
            'fromPoiId': 11,
            'toPoiId': 12,
            'fromPoiName': 'Chợ Hàn',
            'toPoiName': 'Ngũ Hành Sơn',
            'transportMode': 'Car',
            'travelMinutes': 22,
            'availableMinutes': 30,
            'idleMinutes': 8,
            'durationSource': 'Mapbox',
            'status': 'Ok',
          },
        ],
      });
      expect(evaluation.warnings, isEmpty);
      expect(evaluation.legs, hasLength(1));
      expect(evaluation.legs.single.travelMinutes, 22);
      expect(evaluation.legs.single.idleMinutes, 8);
      expect(evaluation.legs.single.transportMode, TourTransportMode.car);
      expect(evaluation.legs.single.durationSource, 'Mapbox');

      final legacy = parseTourItineraryEvaluation({'warnings': const []});
      expect(legacy.legs, isEmpty);
    },
  );
}
