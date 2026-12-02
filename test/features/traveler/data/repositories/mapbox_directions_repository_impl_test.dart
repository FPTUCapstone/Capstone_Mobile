import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/mapbox_directions_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';

void main() {
  // Audit 2026-12-02 bug #5: every turn instruction (live and offline) came back in English.
  test('asks Mapbox for Vietnamese turn-by-turn instructions', () async {
    late RequestOptions captured;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            captured = options;
            handler.reject(DioException(requestOptions: options));
          },
        ),
      );
    final repository = MapboxDirectionsRepositoryImpl(
      accessToken: 'pk.test',
      dio: dio,
    );

    await expectLater(
      repository.getRoute(
        origin: const NavigationCoordinate(latitude: 16.06, longitude: 108.22),
        destination: const NavigationCoordinate(
          latitude: 16.07,
          longitude: 108.23,
        ),
      ),
      throwsA(isA<NetworkFailure>()),
    );

    expect(captured.queryParameters['language'], 'vi');
    expect(captured.queryParameters['steps'], 'true');
  });
}
