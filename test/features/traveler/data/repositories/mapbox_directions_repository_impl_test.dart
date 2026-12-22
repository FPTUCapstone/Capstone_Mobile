import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/mapbox_directions_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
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

  test('falls back to driving when walking returns 200 NoRoute', () async {
    final paths = <String>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            paths.add(options.path);
            if (options.path.contains('/mapbox/walking/')) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{
                    'code': 'NoRoute',
                    'routes': <dynamic>[],
                  },
                ),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: <String, dynamic>{
                  'code': 'Ok',
                  'routes': [
                    <String, dynamic>{
                      'distance': 5900,
                      'duration': 720,
                      'geometry': <String, dynamic>{
                        'type': 'LineString',
                        'coordinates': [
                          [108.309409, 16.112383],
                          [108.29, 16.105],
                          [108.277882, 16.100205],
                        ],
                      },
                      'legs': [
                        <String, dynamic>{'steps': <dynamic>[]},
                      ],
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
    final repository = MapboxDirectionsRepositoryImpl(
      accessToken: 'pk.test',
      dio: dio,
    );

    final route = await repository.getRoute(
      origin: const NavigationCoordinate(
        latitude: 16.112383,
        longitude: 108.309409,
      ),
      destination: const NavigationCoordinate(
        latitude: 16.100205,
        longitude: 108.277882,
      ),
      transportMode: TransportMode.walking,
    );

    expect(paths, hasLength(2));
    expect(paths[0], contains('/mapbox/walking/'));
    expect(paths[1], contains('/mapbox/driving/'));
    expect(route.geometry, hasLength(3));
    expect(route.distanceMeters, 5900);
  });

  test(
    'does not fall back to driving when walking fails with HTTP 403',
    () async {
      final paths = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              paths.add(options.path);
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: 403),
                ),
              );
            },
          ),
        );
      final repository = MapboxDirectionsRepositoryImpl(
        accessToken: 'pk.test',
        dio: dio,
      );

      await expectLater(
        repository.getRoute(
          origin: const NavigationCoordinate(
            latitude: 16.06,
            longitude: 108.22,
          ),
          destination: const NavigationCoordinate(
            latitude: 16.07,
            longitude: 108.23,
          ),
          transportMode: TransportMode.walking,
        ),
        throwsA(isA<RoutingProviderFailure>()),
      );

      expect(paths, hasLength(1));
      expect(paths[0], contains('/mapbox/walking/'));
    },
  );
}
