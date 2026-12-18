import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_discovery_models.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_page_model.dart';

void main() {
  group('PoiDiscoveryModels', () {
    test('maps PoiCityOptionModel and PoiCategoryOptionModel', () {
      final city = PoiCityOptionModel.fromJson({
        'city': 'Đà Nẵng',
        'poiCount': 2454,
        'centerLatitude': 16.0544,
        'centerLongitude': 108.2022,
      }).toEntity();

      expect(city.city, 'Đà Nẵng');
      expect(city.poiCount, 2454);
      expect(city.centerLatitude, 16.0544);
      expect(city.centerLongitude, 108.2022);

      final category = PoiCategoryOptionModel.fromJson({
        'id': 2,
        'name': 'Ẩm thực',
        'poiCount': 120,
      }).toEntity();

      expect(category.id, 2);
      expect(category.name, 'Ẩm thực');
      expect(category.poiCount, 120);
    });

    test('maps discovery metadata on PoiPageModel with safe defaults', () {
      final page = PoiPageModel.fromJson({
        'page': 1,
        'pageSize': 20,
        'totalCount': 1,
        'totalPages': 1,
        'hasPreferences': true,
        'personalizedCount': 12,
        'items': [
          {
            'id': 7,
            'name': 'Cầu Rồng',
            'categoryId': 1,
            'categoryName': 'Danh thắng',
            'latitude': 16.061,
            'longitude': 108.227,
            'address': 'Đà Nẵng',
            'indoorOutdoor': 'Outdoor',
            'averageVisitDurationMinutes': 45,
            'hasShelter': false,
            'averageRating': 4.8,
            'reviewCount': 90,
            'thumbnailUrl': null,
            'distanceKm': 1.2,
            'isOpenNow': true,
            'city': 'Đà Nẵng',
            'recommendationReason': 'Phù hợp với sở thích văn hóa của bạn',
            'isHighlight': true,
          },
        ],
      }).toEntity();

      expect(page.hasPreferences, isTrue);
      expect(page.personalizedCount, 12);
      expect(page.items.single.city, 'Đà Nẵng');
      expect(
        page.items.single.recommendationReason,
        'Phù hợp với sở thích văn hóa của bạn',
      );
      expect(page.items.single.isHighlight, isTrue);
    });
  });
}
