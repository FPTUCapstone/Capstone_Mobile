import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';

enum PoiRoutePreviewStatus {
  /// Nothing shown yet; the user may ask for a route.
  idle,

  /// No Mapbox token in this build.
  unavailable,
  locating,
  routing,
  ready,

  /// Opened more than 50 km away: only the distance is shown.
  far,
  permissionDenied,
  serviceDisabled,
  locationUnavailable,
  failure,
}

final class PoiRoutePreviewState extends Equatable {
  const PoiRoutePreviewState({
    this.status = PoiRoutePreviewStatus.idle,
    this.mode = TransportMode.motorbike,
    this.origin,
    this.route,
    this.straightDistanceMeters,
    this.failure,
  });

  final PoiRoutePreviewStatus status;
  final TransportMode mode;
  final NavigationCoordinate? origin;
  final NavigationRoute? route;
  final double? straightDistanceMeters;
  final Failure? failure;

  bool get isBusy =>
      status == PoiRoutePreviewStatus.locating ||
      status == PoiRoutePreviewStatus.routing;

  PoiRoutePreviewState copyWith({
    PoiRoutePreviewStatus? status,
    TransportMode? mode,
    NavigationCoordinate? origin,
    NavigationRoute? route,
    bool clearRoute = false,
    double? straightDistanceMeters,
    Failure? failure,
  }) {
    return PoiRoutePreviewState(
      status: status ?? this.status,
      mode: mode ?? this.mode,
      origin: origin ?? this.origin,
      route: clearRoute ? null : (route ?? this.route),
      straightDistanceMeters:
          straightDistanceMeters ?? this.straightDistanceMeters,
      // A failure only lives as long as its status.
      failure: failure,
    );
  }

  @override
  List<Object?> get props => [
    status,
    mode,
    origin,
    route,
    straightDistanceMeters,
    failure,
  ];
}
