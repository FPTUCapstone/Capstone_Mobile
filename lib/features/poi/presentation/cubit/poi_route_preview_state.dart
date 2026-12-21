import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';

enum PoiRoutePreviewStatus {
  /// Nothing shown yet; the user may ask for the distance.
  idle,

  /// No Mapbox token in this build.
  unavailable,
  locating,
  routing,

  /// At least one of the walking and vehicle routes is known.
  ready,

  /// Opened more than 50 km away: only the straight-line distance is shown.
  far,
  permissionDenied,
  serviceDisabled,
  locationUnavailable,

  /// Neither route could be computed.
  failure,
}

/// The vehicle route uses [TransportMode.motorbike]: Mapbox has no motorbike
/// profile, so motorbikes and cars share the driving road graph.
final class PoiRoutePreviewState extends Equatable {
  const PoiRoutePreviewState({
    this.status = PoiRoutePreviewStatus.idle,
    this.selected = TransportMode.motorbike,
    this.origin,
    this.vehicleRoute,
    this.walkingRoute,
    this.vehicleFailure,
    this.walkingFailure,
    this.computedAt,
    this.straightDistanceMeters,
    this.failure,
  });

  final PoiRoutePreviewStatus status;

  /// Whose route is drawn on the map: [TransportMode.motorbike] or walking.
  final TransportMode selected;
  final NavigationCoordinate? origin;
  final NavigationRoute? vehicleRoute;
  final NavigationRoute? walkingRoute;
  final Failure? vehicleFailure;
  final Failure? walkingFailure;

  /// When the routes arrived; the arrival times count from here.
  final DateTime? computedAt;
  final double? straightDistanceMeters;

  /// Why neither route could be computed.
  final Failure? failure;

  bool get isBusy =>
      status == PoiRoutePreviewStatus.locating ||
      status == PoiRoutePreviewStatus.routing;

  NavigationRoute? routeFor(TransportMode mode) =>
      mode == TransportMode.walking ? walkingRoute : vehicleRoute;

  Failure? failureFor(TransportMode mode) =>
      mode == TransportMode.walking ? walkingFailure : vehicleFailure;

  /// The route drawn on the map.
  NavigationRoute? get route => routeFor(selected);

  PoiRoutePreviewState copyWith({
    PoiRoutePreviewStatus? status,
    TransportMode? selected,
    NavigationCoordinate? origin,
    double? straightDistanceMeters,
    Failure? failure,
  }) {
    return PoiRoutePreviewState(
      status: status ?? this.status,
      selected: selected ?? this.selected,
      origin: origin ?? this.origin,
      vehicleRoute: vehicleRoute,
      walkingRoute: walkingRoute,
      vehicleFailure: vehicleFailure,
      walkingFailure: walkingFailure,
      computedAt: computedAt,
      straightDistanceMeters:
          straightDistanceMeters ?? this.straightDistanceMeters,
      // A failure only lives as long as its status.
      failure: failure,
    );
  }

  /// Same position and selection, without any route.
  PoiRoutePreviewState withoutRoutes({
    required PoiRoutePreviewStatus status,
    NavigationCoordinate? origin,
    double? straightDistanceMeters,
    Failure? failure,
  }) {
    return PoiRoutePreviewState(
      status: status,
      selected: selected,
      origin: origin ?? this.origin,
      straightDistanceMeters:
          straightDistanceMeters ?? this.straightDistanceMeters,
      failure: failure,
    );
  }

  @override
  List<Object?> get props => [
    status,
    selected,
    origin,
    vehicleRoute,
    walkingRoute,
    vehicleFailure,
    walkingFailure,
    computedAt,
    straightDistanceMeters,
    failure,
  ];
}
