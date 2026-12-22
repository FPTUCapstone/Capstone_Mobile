import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_detail_model.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_page_model.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';

void main() {
  test('maps paged POIs and nullable list fields', () {
    final model = PoiPageModel.fromJson({
      'page': 1,
      'pageSize': 20,
      'totalCount': 1,
      'totalPages': 1,
      'items': [
        {
          'id': 42,
          'name': 'My Khe Beach',
          'categoryId': 3,
          'categoryName': 'Beach',
          'latitude': 16.061,
          'longitude': 108.246,
          'address': null,
          'indoorOutdoor': 'Outdoor',
          'averageVisitDurationMinutes': 90,
          'hasShelter': false,
          'averageRating': null,
          'reviewCount': 0,
          'thumbnailUrl': null,
          'distanceKm': null,
          'isOpenNow': true,
        },
      ],
    });

    final page = model.toEntity();
    expect(page.items.single.name, 'My Khe Beach');
    expect(page.items.single.averageRating, isNull);
    expect(page.items.single.distanceKm, isNull);
  });

  test('maps detail collections in API order', () {
    final detail = PoiDetailModel.fromJson({
      'id': 42,
      'name': 'My Khe Beach',
      'description': 'A public beach.',
      'status': 'Active',
      'categoryId': 3,
      'categoryName': 'Beach',
      'latitude': 16.061,
      'longitude': 108.246,
      'address': null,
      'indoorOutdoor': 'Outdoor',
      'averageVisitDurationMinutes': 90,
      'hasShelter': false,
      'scenicScore': null,
      'photoRating': null,
      'averageRating': 4.6,
      'reviewCount': 1284,
      'isOpenNow': true,
      'openingHours': [
        {'dayOfWeek': 0, 'openTime': null, 'closeTime': null, 'isClosed': true},
        {
          'dayOfWeek': 1,
          'openTime': '05:00:00',
          'closeTime': '21:00:00',
          'isClosed': false,
        },
      ],
      'photos': [
        {
          'id': 8,
          'url': 'https://example.test/photo.jpg',
          'caption': null,
          'sortOrder': 0,
        },
      ],
      'tags': [
        {'id': 2, 'name': 'Sunrise'},
      ],
      'createdAtUtc': '2026-09-09T11:20:00Z',
      'updatedAtUtc': '2026-09-09T11:20:00Z',
    }).toEntity();

    expect(detail.openingHours.first.dayOfWeek, 0);
    expect(detail.openingHours.first.openTime, isNull);
    expect(detail.openingHours.first.closeTime, isNull);
    expect(detail.photos.single.id, 8);
    expect(detail.tags.single.name, 'Sunrise');
  });

  test('accepts a null detail description', () {
    final detail = PoiDetailModel.fromJson({
      'id': 1,
      'name': 'POI',
      'description': null,
      'status': 'Active',
      'categoryId': 1,
      'categoryName': 'Attraction',
      'latitude': 1,
      'longitude': 1,
      'indoorOutdoor': 'Outdoor',
      'averageVisitDurationMinutes': 60,
      'hasShelter': false,
      'reviewCount': 0,
      'isOpenNow': true,
      'openingHours': [],
      'photos': [],
      'tags': [],
      'createdAtUtc': '2026-01-01T00:00:00Z',
      'updatedAtUtc': '2026-01-01T00:00:00Z',
    }).toEntity();
    expect(detail.description, isNull);
  });

  test('reads the estimated visit cost and its kind', () {
    Map<String, Object?> json(Map<String, Object?> extra) => {
      'id': 1,
      'name': 'POI',
      'description': null,
      'status': 'Active',
      'categoryId': 1,
      'categoryName': 'Food & Drink',
      'latitude': 1,
      'longitude': 1,
      'indoorOutdoor': 'Indoor',
      'averageVisitDurationMinutes': 60,
      'hasShelter': true,
      'reviewCount': 0,
      'isOpenNow': true,
      'openingHours': [],
      'photos': [],
      'tags': [],
      'createdAtUtc': '2026-01-01T00:00:00Z',
      'updatedAtUtc': '2026-01-01T00:00:00Z',
      ...extra,
    };

    final food = PoiDetailModel.fromJson(
      json({'estimatedVisitCost': 85000, 'costKind': 'AverageSpend'}),
    ).toEntity();
    expect(food.estimatedVisitCost, 85000);
    expect(food.costKind, CostKind.averageSpend);

    final older = PoiDetailModel.fromJson(json({})).toEntity();
    expect(older.estimatedVisitCost, isNull);
    expect(older.costKind, isNull);
  });

  test('reads estimated opening hours; absent or Verified means published', () {
    Map<String, Object?> json(Map<String, Object?> extra) => {
      'id': 1,
      'name': 'Cầu Rồng',
      'description': null,
      'status': 'Active',
      'categoryId': 1,
      'categoryName': 'Culture',
      'latitude': 16.06,
      'longitude': 108.23,
      'indoorOutdoor': 'Outdoor',
      'averageVisitDurationMinutes': 30,
      'hasShelter': false,
      'reviewCount': 0,
      'isOpenNow': true,
      'openingHours': [],
      'photos': [],
      'tags': [],
      'createdAtUtc': '2026-01-01T00:00:00Z',
      'updatedAtUtc': '2026-01-01T00:00:00Z',
      ...extra,
    };

    expect(
      PoiDetailModel.fromJson(
        json({'openingHoursStatus': 'Estimated'}),
      ).toEntity().hoursEstimated,
      isTrue,
    );
    expect(
      PoiDetailModel.fromJson(
        json({'openingHoursStatus': 'Verified'}),
      ).toEntity().hoursEstimated,
      isFalse,
    );
    expect(
      PoiDetailModel.fromJson(json({})).toEntity().hoursEstimated,
      isFalse,
    );
  });

  test(
    'reads lunch breaks, special days and the break state (UC-52 batch D)',
    () {
      final detail = PoiDetailModel.fromJson({
        'id': 1,
        'name': 'Bảo tàng',
        'description': null,
        'status': 'Active',
        'categoryId': 1,
        'categoryName': 'Museum',
        'latitude': 16.06,
        'longitude': 108.22,
        'indoorOutdoor': 'Indoor',
        'averageVisitDurationMinutes': 60,
        'hasShelter': true,
        'reviewCount': 0,
        'isOpenNow': false,
        'isOnBreakNow': true,
        'openingHours': [],
        'photos': [],
        'tags': [],
        'createdAtUtc': '2026-01-01T00:00:00Z',
        'updatedAtUtc': '2026-01-01T00:00:00Z',
        'openingBreaks': [
          {'dayOfWeek': 2, 'breakStart': '11:30:00', 'breakEnd': '13:30:00'},
          {'dayOfWeek': 3},
        ],
        'upcomingOpeningExceptions': [
          {'date': '2027-02-06', 'isClosed': true, 'note': 'Tết'},
          {'date': '2027-02-07', 'isClosed': false},
        ],
      }).toEntity();

      expect(detail.isOnBreakNow, isTrue);
      expect(detail.openingBreaks, const [
        PoiOpeningBreak(
          dayOfWeek: 2,
          breakStart: '11:30:00',
          breakEnd: '13:30:00',
        ),
      ]);
      expect(detail.upcomingSpecialDays, const [
        PoiSpecialDay(date: '2027-02-06', isClosed: true, note: 'Tết'),
      ]);
    },
  );
}
