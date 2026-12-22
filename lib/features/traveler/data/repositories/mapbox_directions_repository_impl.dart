import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/constants/api_constants.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/mapbox_directions_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';

/// Mapbox Directions client. It uses its own [Dio] without the TripMate auth
/// or logging interceptors, so the TripMate token is never sent to Mapbox and
/// the Mapbox token never reaches logs.
final class MapboxDirectionsRepositoryImpl
    implements RouteDirectionsRepository {
  MapboxDirectionsRepositoryImpl({
    required String accessToken,
    Dio? dio,
    CancelToken? cancelToken,
  }) : _accessToken = accessToken,
       _cancelToken = cancelToken,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: 'https://api.mapbox.com',
               connectTimeout: ApiConstants.connectTimeout,
               receiveTimeout: ApiConstants.receiveTimeout,
             ),
           );

  /// Mapbox has no motorbike profile; driving is the closest road network.
  /// Public transit is not offered by Mapbox Directions and cannot be planned
  /// yet, so it also uses driving.
  static String profileFor(TransportMode? mode) => switch (mode) {
    TransportMode.walking => 'mapbox/walking',
    TransportMode.motorbike ||
    TransportMode.car ||
    TransportMode.publicTransit ||
    null => 'mapbox/driving',
  };

  final String _accessToken;
  final Dio _dio;
  final CancelToken? _cancelToken;

  @override
  bool get isAvailable => true;

  @override
  Future<NavigationRoute> getRoute({
    required NavigationCoordinate origin,
    required NavigationCoordinate destination,
    TransportMode? transportMode,
  }) async {
    try {
      return await _fetchRoute(
        profile: profileFor(transportMode),
        origin: origin,
        destination: destination,
      );
    } on DioException catch (error) {
      if (error.response == null) throw const NetworkFailure();
      throw const RoutingProviderFailure();
    } on FormatException {
      // Some coastal/mountain roads (e.g., Sơn Trà peninsula) lack OSM pedestrian tags so
      // `mapbox/walking` answers HTTP 200 with NoRoute while `mapbox/driving` follows the road.
      if (transportMode == TransportMode.walking) {
        try {
          return await _fetchRoute(
            profile: 'mapbox/driving',
            origin: origin,
            destination: destination,
          );
        } on DioException catch (error) {
          if (error.response == null) throw const NetworkFailure();
          throw const RoutingProviderFailure();
        } on FormatException {
          // Fall through to unified RoutingProviderFailure below.
        }
      }
      throw const RoutingProviderFailure(
        'Không tìm thấy tuyến đường đến điểm dừng này.',
      );
    }
  }

  Future<NavigationRoute> _fetchRoute({
    required String profile,
    required NavigationCoordinate origin,
    required NavigationCoordinate destination,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/directions/v5/$profile/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}',
      queryParameters: {
        'alternatives': 'false',
        'geometries': 'geojson',
        'overview': 'full',
        'steps': 'true',
        // Turn instructions are shown to Vietnamese travelers, live and offline.
        'language': 'vi',
        'access_token': _accessToken,
      },
      cancelToken: _cancelToken,
    );
    final data = response.data;
    if (data == null) throw const FormatException('Empty directions.');
    return MapboxDirectionsModel.fromJson(data);
  }
}

/// Used when no Mapbox token is configured: guidance is disabled, navigation
/// sessions still work with straight-line distance.
final class UnavailableRouteDirectionsRepository
    implements RouteDirectionsRepository {
  const UnavailableRouteDirectionsRepository();

  @override
  bool get isAvailable => false;

  @override
  Future<NavigationRoute> getRoute({
    required NavigationCoordinate origin,
    required NavigationCoordinate destination,
    TransportMode? transportMode,
  }) async => throw const RoutingProviderFailure(
    'Tính năng dẫn đường từng chặng chưa được cấu hình.',
  );
}
