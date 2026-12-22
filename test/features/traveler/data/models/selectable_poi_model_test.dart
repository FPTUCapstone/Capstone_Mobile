import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/selectable_poi_model.dart';

void main() {
  test('parses only the traveler POI search contract', () {
    final poi = SelectablePoiModel.fromJson({
      'id': 12,
      'name': 'Marble Mountains',
      'address': 'Ngũ Hành Sơn, Đà Nẵng, 550000, Việt Nam',
      'latitude': 16.0038,
      'longitude': 108.2631,
      'averageVisitDurationMinutes': 90,
      'estimatedVisitCost': 40000,
      'openingHoursKnown': true,
      'hasShelter': false,
      'categoryName': 'Attraction',
      'todayOpenTime': '07:00:00',
      'todayCloseTime': '17:00:00',
      'isClosedToday': false,
    }).toEntity();

    expect(poi.id, 12);
    expect(poi.openingHoursKnown, isTrue);
    expect(poi.name, 'Marble Mountains');
    expect(poi.address, 'Ngũ Hành Sơn, Đà Nẵng, Việt Nam');
    expect(poi.todayOpenTime, '07:00:00');
    expect(poi.todayCloseTime, '17:00:00');
    expect(poi.isClosedToday, isFalse);
    expect(poi.hoursEstimated, isFalse);
  });

  test('reads estimated opening hours (UC-52 batch C)', () {
    final poi = SelectablePoiModel.fromJson({
      'id': 1,
      'name': 'Cầu Rồng',
      'latitude': 16.06,
      'longitude': 108.23,
      'averageVisitDurationMinutes': 30,
      'openingHoursKnown': true,
      'hasShelter': false,
      'openingHoursStatus': 'Estimated',
    }).toEntity();

    expect(poi.hoursEstimated, isTrue);
  });
}
