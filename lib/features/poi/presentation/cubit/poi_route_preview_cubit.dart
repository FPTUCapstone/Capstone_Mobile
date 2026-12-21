import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_state.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

/// Routes are computed on page load only within this straight-line distance;
/// farther away the page shows the distance and waits for the user to ask.
const poiAutoPreviewMaxMeters = 50000.0;

/// "Khoảng cách đến đây" on POI detail: road distance and time from the device
/// position on foot and by motorbike or car, open to everyone. Information
/// only, no live guidance (21/12/2026 decision). Routes stay in memory only
/// (Mapbox terms §2.10.1).
class PoiRoutePreviewCubit extends Cubit<PoiRoutePreviewState> {
  PoiRoutePreviewCubit({
    required NavigationCoordinate destination,
    required RouteDirectionsRepository directions,
    required PoiRouteOriginService originService,
    DateTime Function() clock = DateTime.now,
  }) : _destination = destination,
       _directions = directions,
       _originService = originService,
       _clock = clock,
       super(const PoiRoutePreviewState());

  final NavigationCoordinate _destination;
  final RouteDirectionsRepository _directions;
  final PoiRouteOriginService _originService;
  final DateTime Function() _clock;

  /// Bumped by every new request so a late answer cannot overwrite it.
  int _generation = 0;

  /// On page load: computes the routes only if location access was already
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
    if (distance > poiAutoPreviewMaxMeters) {
      _emit(
        state.withoutRoutes(
          status: PoiRoutePreviewStatus.far,
          origin: origin,
          straightDistanceMeters: distance,
        ),
      );
      return;
    }
    await _route(origin, generation);
  }

  /// "Xem khoảng cách từ vị trí của tôi": asks for location access when needed.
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

  /// Computes the routes again from the last known position, or locates again.
  Future<void> retry() {
    final origin = state.origin;
    if (origin == null) return preview();
    return _route(origin, ++_generation);
  }

  /// Draws [mode]'s route on the map; ignored when that mode has no route.
  void select(TransportMode mode) {
    if (state.routeFor(mode) == null) return;
    _emit(state.copyWith(selected: mode));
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
    final ((vehicle, vehicleFailure), (walking, walkingFailure)) = await (
      _attempt(origin, TransportMode.motorbike),
      _attempt(origin, TransportMode.walking),
    ).wait;
    if (isClosed || generation != _generation) return;
    if (vehicle == null && walking == null) {
      _emit(
        state.withoutRoutes(
          status: PoiRoutePreviewStatus.failure,
          failure: vehicleFailure ?? walkingFailure,
        ),
      );
      return;
    }
    _emit(
      PoiRoutePreviewState(
        status: PoiRoutePreviewStatus.ready,
        selected: vehicle != null
            ? TransportMode.motorbike
            : TransportMode.walking,
        origin: origin,
        vehicleRoute: vehicle,
        walkingRoute: walking,
        vehicleFailure: vehicleFailure,
        walkingFailure: walkingFailure,
        computedAt: _clock(),
        straightDistanceMeters: state.straightDistanceMeters,
      ),
    );
  }

  /// One mode's route, or why Mapbox could not give it.
  Future<(NavigationRoute?, Failure?)> _attempt(
    NavigationCoordinate origin,
    TransportMode mode,
  ) async {
    try {
      final route = await _directions.getRoute(
        origin: origin,
        destination: _destination,
        transportMode: mode,
      );
      return (route, null);
    } on Failure catch (failure) {
      return (null, failure);
    }
  }

  void _emit(PoiRoutePreviewState next) {
    if (!isClosed) emit(next);
  }
}
