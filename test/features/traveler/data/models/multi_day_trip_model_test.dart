import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/multi_day_trip_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';

Map<String, dynamic> tripJson() => {
  'tripId': 7,
  'title': 'Đà Nẵng 3 ngày',
  'startDate': '2026-12-21',
  'dayCount': 2,
  'timeZoneId': 'Asia/Ho_Chi_Minh',
  'budgetVnd': 2000000,
  'lodging': {'poiId': 3801, 'name': 'Hotel'},
  'days': [
    {
      'dayNo': 1,
      'date': '2026-12-21',
      'itineraryId': 101,
      'schedulingRequestId': 201,
      'status': 'Draft',
      'validFrom': '2026-12-21T01:00:00+00:00',
      'validTo': '2026-12-21T12:10:00+00:00',
      'lateMinutes': 10,
      'totalEstimatedCost': 150000,
      'stopCount': 5,
    },
    {
      'dayNo': 2,
      'date': '2026-12-22',
      'itineraryId': 102,
      'schedulingRequestId': 202,
      'status': 'Active',
      'validFrom': null,
      'validTo': null,
      'lateMinutes': 0,
      'totalEstimatedCost': 0,
      'stopCount': 0,
    },
  ],
  'unplacedPlaces': [
    {'poiId': 40, 'name': 'Bà Nà Hills'},
  ],
};

void main() {
  test('parses the trip response', () {
    final trip = MultiDayTripModel.fromJson(tripJson()).toEntity();

    expect(trip.tripId, 7);
    expect(trip.title, 'Đà Nẵng 3 ngày');
    expect(trip.startDate, DateTime.utc(2026, 12, 21));
    expect(trip.dayCount, 2);
    expect(trip.timeZoneId, 'Asia/Ho_Chi_Minh');
    expect(trip.budgetVnd, 2000000);
    expect(trip.lodging, const TripPlace(poiId: 3801, name: 'Hotel'));
    expect(trip.days, hasLength(2));
    final first = trip.days.first;
    expect(first.dayNo, 1);
    expect(first.itineraryId, 101);
    expect(first.status, 'Draft');
    expect(first.validFrom, DateTime.utc(2026, 12, 21, 1));
    expect(first.lateMinutes, 10);
    expect(first.totalEstimatedCost, 150000);
    expect(first.stopCount, 5);
    expect(trip.days.last.validFrom, isNull);
    expect(trip.unplacedPlaces, const [
      TripPlace(poiId: 40, name: 'Bà Nà Hills'),
    ]);
  });

  test('tolerates a missing title, budget, lodging and unplaced places', () {
    final json = tripJson()
      ..['title'] = null
      ..['budgetVnd'] = null
      ..['lodging'] = null
      ..remove('unplacedPlaces');

    final trip = MultiDayTripModel.fromJson(json).toEntity();

    expect(trip.title, isNull);
    expect(trip.budgetVnd, isNull);
    expect(trip.lodging, isNull);
    expect(trip.unplacedPlaces, isEmpty);
  });

  test('rejects a malformed trip', () {
    expect(
      () => MultiDayTripModel.fromJson({'tripId': 7}),
      throwsFormatException,
    );
    expect(
      () => MultiDayTripModel.fromJson({...tripJson(), 'days': 'x'}),
      throwsFormatException,
    );
    final badDay = tripJson();
    (badDay['days'] as List<dynamic>)[0] = {'dayNo': 1};
    expect(() => MultiDayTripModel.fromJson(badDay), throwsFormatException);
  });

  group('CreateTripRequest.toJson', () {
    CreateTripRequest request({
      String? title,
      List<int> mandatory = const [40, 12],
      String? startLocationName,
    }) => CreateTripRequest(
      title: title,
      startDate: DateTime(2026, 12, 21),
      days: const [
        TripDayHours(startMinutes: 480, endMinutes: 1200),
        TripDayHours(startMinutes: 570, endMinutes: 1080),
      ],
      timeZoneId: 'Asia/Ho_Chi_Minh',
      startLatitude: 16.05,
      startLongitude: 108.2,
      explorationLatitude: 16.04,
      explorationLongitude: 108.21,
      searchRadiusKm: 10,
      transportMode: TransportMode.motorbike,
      restPreference: RestPreference.auto,
      mandatoryPoiIds: mandatory,
      startLocationName: startLocationName,
      lodgingPoiId: 3801,
      budgetVnd: 2000000,
    );

    test('matches the Backend contract', () {
      final json = request(title: '  Đà Nẵng  ').toJson();

      expect(json['title'], 'Đà Nẵng');
      expect(json['startDate'], '2026-12-21');
      expect(json['days'], [
        {'startTime': '08:00', 'endTime': '20:00'},
        {'startTime': '09:30', 'endTime': '18:00'},
      ]);
      expect(json['timeZoneId'], 'Asia/Ho_Chi_Minh');
      expect(json['transportMode'], 'Motorbike');
      expect(json['restPreference'], 'Auto');
      expect(json['lodgingPoiId'], 3801);
      expect(json['endPoiId'], isNull);
      expect(json['budgetVnd'], 2000000);
      expect(json['searchRadiusKm'], 10);
      expect(json['allowShorterVisits'], isFalse);
      expect(json['lunchBreak'], isFalse);
    });

    test('sorts and de-duplicates the chosen places', () {
      final json = request(mandatory: const [40, 12, 40]).toJson();

      expect(json['mandatoryPoiIds'], [12, 40]);
    });

    test('trims the title and caps the names at 200 characters', () {
      final long = 'a' * 250;
      final json = request(title: long, startLocationName: long).toJson();

      expect((json['title'] as String).length, 200);
      expect((json['startLocationName'] as String).length, 200);
      expect(request(title: '   ').toJson()['title'], isNull);
    });

    test('equal requests compare equal so a retry keeps its key', () {
      expect(request(title: 'a'), request(title: 'a'));
      expect(request(title: 'a'), isNot(request(title: 'b')));
    });
  });
}
