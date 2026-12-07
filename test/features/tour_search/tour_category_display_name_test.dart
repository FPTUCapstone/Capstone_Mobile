import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/tour_search/presentation/resources/public_search_copy.dart';

void main() {
  group('tourCategoryDisplayName', () {
    test(
      'translates all 6 known categories to Vietnamese by code and name',
      () {
        expect(
          tourCategoryDisplayName(code: 'BEACH_ISLAND', name: 'Beach & Island'),
          'Biển & Đảo',
        );
        expect(
          tourCategoryDisplayName(
            code: 'CITY_HIGHLIGHTS',
            name: 'City Highlights',
          ),
          'Điểm nhấn thành phố',
        );
        expect(
          tourCategoryDisplayName(
            code: 'CULTURE_HERITAGE',
            name: 'Culture & Heritage',
          ),
          'Văn hóa & Di sản',
        );
        expect(
          tourCategoryDisplayName(code: 'FAMILY_FUN', name: 'Family Fun'),
          'Gia đình & Giải trí',
        );
        expect(
          tourCategoryDisplayName(
            code: 'FOOD_CULINARY',
            name: 'Food & Culinary',
          ),
          'Ẩm thực',
        );
        expect(
          tourCategoryDisplayName(
            code: 'NATURE_ADVENTURE',
            name: 'Nature & Adventure',
          ),
          'Thiên nhiên & Khám phá',
        );
        expect(tourCategoryDisplayName(name: 'Beach & Island'), 'Biển & Đảo');
      },
    );

    test('preserves English name when useEnglish is true', () {
      expect(
        tourCategoryDisplayName(
          code: 'BEACH_ISLAND',
          name: 'Beach & Island',
          useEnglish: true,
        ),
        'Beach & Island',
      );
    });

    test('falls back to original name for unknown categories', () {
      expect(
        tourCategoryDisplayName(code: 'WELLNESS', name: 'Wellness Retreat'),
        'Wellness Retreat',
      );
    });
  });
}
