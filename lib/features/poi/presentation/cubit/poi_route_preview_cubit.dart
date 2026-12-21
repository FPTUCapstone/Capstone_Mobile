import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/poi/domain/services/poi_guidance_rules.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_state.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

/// "Chỉ đường đến đây" on POI detail: a route from the device position, open
/// to guests too. The route stays in memory only (Mapbox terms §2.10.1).
class PoiRoutePreviewCubit extends Cubit<PoiRoutePreviewState> {
  PoiRoutePreviewCubit({
    required NavigationCoordinate destination,
    required RouteDirectionsRepository directions,
    required PoiRouteOriginService originService,
  }) : _destination = destination,
       _directions = directions,
       _originService = originService,
       super(const PoiRoutePreviewState());

  final NavigationCoordinate _destination;
  final RouteDirectionsRepository _directions;
  final PoiRouteOriginService _originService;

  /// Bumped by every new request so a late answer cannot overwrite it.
  int _generation = 0;

  /// On page load: draws the route only if location access was already
  /// granted and the POI is within 50 km. Never prompts.
  Future<void> autoPreview() async {
    if (!_directions.isAvailable) {
      _emit(state.copyWith(status: PoiRoutePreviewStatus.unavailable));
      return;
    }
    final generation = ++_generation;
    final origin = await _originService.readIfPermitted();
    if (isClosed || generation != _generation || origin == null) return;
    final distance = distanceMeters(origin, _destination);
    if (!isWithinAutoPreviewRange(distance)) {
      _emit(
        state.copyWith(
          status: PoiRoutePreviewStatus.far,
          origin: origin,
          straightDistanceMeters: distance,
          clearRoute: true,
        ),
      );
      return;
    }
    await _route(origin, generation);
  }

  /// "Xem tuyến từ vị trí của tôi": asks for location access when needed.
  Future<void> preview() async {
    if (!_directions.isAvailable) {
      _emit(state.copyWith(status: PoiRoutePreviewStatus.unavailable));
      return;
    }
    final generation = ++_generation;
    _emit(state.copyWith(status: PoiRoutePreviewStatus.locating));
    final result = await _originService.request();
    if (isClosed || generation != _generation) return;
    final status = switch (result.access) {
      NavigationLocationAccess.denied ||
      NavigationLocationAccess.deniedForever =>
        PoiRoutePreviewStatus.permissionDenied,
      NavigationLocationAccess.serviceDisabled =>
        PoiRoutePreviewStatus.serviceDisabled,
      NavigationLocationAccess.granted =>
        result.coordinate == null
            ? PoiRoutePreviewStatus.locationUnavailable
            : null,
    };
    if (status != null) {
      _emit(state.copyWith(status: status));
      return;
    }
    await _route(result.coordinate!, generation);
  }

  /// Retries the route from the last known position, or locates again.
  Future<void> retry() {
    final origin = state.origin;
    if (origin == null) return preview();
    return _route(origin, ++_generation);
  }

  Future<void> changeMode(TransportMode mode) async {
    if (mode == state.mode) return;
    final origin = state.origin;
    final reroute =
        origin != null &&
        (state.status == PoiRoutePreviewStatus.ready ||
            state.status == PoiRoutePreviewStatus.routing ||
            state.status == PoiRoutePreviewStatus.failure);
    _emit(state.copyWith(mode: mode, failure: state.failure));
    if (reroute) await _route(origin, ++_generation);
  }

  Future<void> openSettings() async {
    if (state.status == PoiRoutePreviewStatus.serviceDisabled) {
      await _originService.openLocationSettings();
    } else {
      await _originService.openAppSettings();
    }
  }

  Future<void> _route(NavigationCoordinate origin, int generation) async {
    _emit(
      state.copyWith(
        status: PoiRoutePreviewStatus.routing,
        origin: origin,
        straightDistanceMeters: distanceMeters(origin, _destination),
      ),
    );
    try {
      final route = await _directions.getRoute(
        origin: origin,
        destination: _destination,
        transportMode: state.mode,
      );
      if (isClosed || generation != _generation) return;
      _emit(state.copyWith(status: PoiRoutePreviewStatus.ready, route: route));
    } on Failure catch (failure) {
      if (isClosed || generation != _generation) return;
      _emit(
        state.copyWith(
          status: PoiRoutePreviewStatus.failure,
          clearRoute: true,
          failure: failure,
        ),
      );
    }
  }

  void _emit(PoiRoutePreviewState next) {
    if (!isClosed) emit(next);
  }
}
