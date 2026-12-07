import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preference_options.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/resources/interest_groups.dart';

void main() {
  group('interest_groups', () {
    test('folds Vietnamese diacritics and đ/Đ cleanly', () {
      expect(foldVietnamese('  Đường phố '), 'duong pho');
      expect(foldVietnamese('Ẩm thực'), 'am thuc');
      expect(foldVietnamese('Ngắm cảnh'), 'ngam canh');
    });

    test(
      'maps general tags into 3 semantic groups and falls back to other',
      () {
        const sample = [
          InterestOption(key: 'culture', source: 'Tag', label: 'Văn hóa'),
          InterestOption(key: 'Ngắm cảnh', source: 'Tag', label: 'Ngắm cảnh'),
          InterestOption(key: 'culinary', source: 'Tag', label: 'Ẩm thực'),
          InterestOption(key: 'photography', source: 'Tag', label: 'Chụp ảnh'),
          InterestOption(
            key: 'Khinh khí cầu',
            source: 'Tag',
            label: 'Khinh khí cầu',
          ),
        ];

        expect(
          getInterestGroupId(sample[0], 'Văn hóa'),
          InterestGroupId.culture,
        );
        expect(
          getInterestGroupId(sample[1], 'Ngắm cảnh'),
          InterestGroupId.nature,
        );
        expect(
          getInterestGroupId(sample[2], 'Ẩm thực'),
          InterestGroupId.activities,
        );
        expect(
          getInterestGroupId(sample[3], 'Chụp ảnh'),
          InterestGroupId.activities,
        );
        expect(
          getInterestGroupId(sample[4], 'Khinh khí cầu'),
          InterestGroupId.other,
        );

        final grouped = groupInterestOptions(
          sample,
          (opt) => opt.label ?? opt.key,
        );
        expect(grouped.map((g) => g.id).toList(), [
          InterestGroupId.culture,
          InterestGroupId.nature,
          InterestGroupId.activities,
          InterestGroupId.other,
        ]);
      },
    );

    test('matches diacritic-insensitive Vietnamese queries', () {
      const culinary = InterestOption(
        key: 'culinary',
        source: 'Tag',
        label: 'Ẩm thực',
      );
      const scenic = InterestOption(
        key: 'Ngắm cảnh',
        source: 'Tag',
        label: 'Ngắm cảnh',
      );

      expect(matchesInterestQuery(culinary, 'Ẩm thực', 'am thuc'), isTrue);
      expect(matchesInterestQuery(scenic, 'Ngắm cảnh', 'ngam canh'), isTrue);
      expect(matchesInterestQuery(culinary, 'Ẩm thực', 'bảo tàng'), isFalse);
    });
  });
}
