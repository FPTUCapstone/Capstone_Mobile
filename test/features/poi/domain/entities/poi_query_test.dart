import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';

void main() {
  group('PoiQuery', () {
    test('omits distance parameters when origin is incomplete', () {
      const query = PoiQuery(
        originLatitude: 16.061,
        maxDistanceKm: 5,
        sort: PoiSort.distance,
      );

      final parameters = query.toQueryParameters();

      expect(parameters, isNot(contains('originLatitude')));
      expect(parameters, isNot(contains('originLongitude')));
      expect(parameters, isNot(contains('maxDistanceKm')));
      expect(parameters['sort'], 'popular');
    });

    test('defaults to popular sort with no active filters', () {
      const defaultQuery = PoiQuery();
      expect(defaultQuery.sort, PoiSort.popular);
      expect(defaultQuery.hasActiveFilters, isFalse);
      expect(const PoiQuery(sort: PoiSort.name).hasActiveFilters, isTrue);
    });

    test('trims search without silently truncating it', () {
      const query = PoiQuery(search: '  biển Mỹ Khê  ', openNow: true);

      expect(query.toQueryParameters(), containsPair('search', 'biển Mỹ Khê'));
      expect(query.toQueryParameters(), containsPair('openNow', true));
    });

    test('rejects search longer than the API contract', () {
      final query = PoiQuery(search: List.filled(201, 'a').join());

      expect(
        query.toQueryParameters,
        throwsA(
          isA<ValidationFailure>().having(
            (failure) => failure.fieldErrors,
            'fieldErrors',
            contains('search'),
          ),
        ),
      );
    });

    test('includes trimmed city and popular sort in query parameters', () {
      const query = PoiQuery(city: '  Đà Nẵng  ', sort: PoiSort.popular);

      final parameters = query.toQueryParameters();
      expect(parameters['city'], 'Đà Nẵng');
      expect(parameters['sort'], 'popular');
      expect(query.hasActiveFilters, isTrue);
    });

    test('rejects city longer than 100 characters', () {
      final query = PoiQuery(city: List.filled(101, 'a').join());

      expect(
        query.toQueryParameters,
        throwsA(
          isA<ValidationFailure>().having(
            (failure) => failure.fieldErrors,
            'fieldErrors',
            contains('city'),
          ),
        ),
      );
    });
  });
}
