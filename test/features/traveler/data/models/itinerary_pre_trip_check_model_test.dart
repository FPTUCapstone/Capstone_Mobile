import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_pre_trip_check_model.dart';

Map<String, Object?> _body() => {
  'itineraryId': 42,
  'date': '2026-12-10',
  'timeZoneId': 'Asia/Ho_Chi_Minh',
  'checkedAtUtc': '2026-12-09T12:00:00Z',
  'weatherAvailable': true,
  'stops': [
    {
      'itineraryItemId': 9,
      'poiId': 41,
      'name': 'Bãi biển Mỹ Khê',
      'risks': [
        {
          'code': 'pre_trip.storm',
          'severity': 'Warning',
          'text': 'Dự báo có dông',
        },
      ],
    },
  ],
  'tips': <Object?>[],
};

void main() {
  test('reads the TM-234 contract', () {
    final check = ItineraryPreTripCheckModel.tryParse(_body())!;

    expect(check.itineraryId, 42);
    expect(check.date, '2026-12-10');
    expect(check.weatherAvailable, isTrue);
    expect(check.stops.single.itineraryItemId, 9);
    expect(check.stops.single.name, 'Bãi biển Mỹ Khê');
    expect(check.stops.single.hasStorm, isTrue);
    expect(check.stops.single.hasClosure, isFalse);
    expect(check.stops.single.risks.single.text, 'Dự báo có dông');
  });

  test('accepts the empty answer of a finished itinerary', () {
    final check = ItineraryPreTripCheckModel.tryParse({
      ..._body(),
      'date': null,
      'weatherAvailable': false,
      'stops': <Object?>[],
    })!;

    expect(check.date, isNull);
    expect(check.stops, isEmpty);
  });

  test('anything off-contract is null', () {
    expect(ItineraryPreTripCheckModel.tryParse(null), isNull);
    expect(
      ItineraryPreTripCheckModel.tryParse({..._body(), 'weatherAvailable': 1}),
      isNull,
    );
    expect(
      ItineraryPreTripCheckModel.tryParse({
        ..._body(),
        'stops': [
          {'itineraryItemId': 9, 'poiId': 41, 'name': 'x', 'risks': null},
        ],
      }),
      isNull,
    );
    expect(
      ItineraryPreTripCheckModel.tryParse({..._body(), 'date': '10/12/2026'}),
      isNull,
    );
  });
}
