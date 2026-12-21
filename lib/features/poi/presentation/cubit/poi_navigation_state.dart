import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';

enum PoiNavigationStatus {
  /// Waiting for the first position fix.
  acquiring,
  permissionDenied,
  serviceDisabled,
  routing,
  navigating,
  arrived,

  /// No route could be produced (MSG47); the position is still followed.
  failure,
}

final class PoiNavigationState extends Equatable {
  const PoiNavigationState({
    required this.mode,
    this.status = PoiNavigationStatus.acquiring,
    this.position,
    this.route,
    this.remainingDistanceMeters,
    this.remainingDurationSeconds,
    this.maneuver,
    this.isOffRoute = false,
    this.isRerouting = false,
    this.rerouteFailed = false,
    this.isSignalLost = false,
    this.failure,
  });

  final PoiNavigationStatus status;
  final TransportMode mode;
  final NavigationPosition? position;
  final NavigationRoute? route;
  final double? remainingDistanceMeters;
  final double? remainingDurationSeconds;
  final ActiveTripManeuver? maneuver;
  final bool isOffRoute;
  final bool isRerouting;

  /// The last reroute failed; the previous route is kept.
  final bool rerouteFailed;

  /// MSG36: no position for a while or the position stream failed.
  final bool isSignalLost;
  final Failure? failure;

  PoiNavigationState copyWith({
    PoiNavigationStatus? status,
    TransportMode? mode,
    NavigationPosition? position,
    NavigationRoute? route,
    double? remainingDistanceMeters,
    double? remainingDurationSeconds,
    ActiveTripManeuver? maneuver,
    bool clearManeuver = false,
    bool? isOffRoute,
    bool? isRerouting,
    bool? rerouteFailed,
    bool? isSignalLost,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return PoiNavigationState(
      status: status ?? this.status,
      mode: mode ?? this.mode,
      position: position ?? this.position,
      route: route ?? this.route,
      remainingDistanceMeters:
          remainingDistanceMeters ?? this.remainingDistanceMeters,
      remainingDurationSeconds:
          remainingDurationSeconds ?? this.remainingDurationSeconds,
      maneuver: clearManeuver ? null : (maneuver ?? this.maneuver),
      isOffRoute: isOffRoute ?? this.isOffRoute,
      isRerouting: isRerouting ?? this.isRerouting,
      rerouteFailed: rerouteFailed ?? this.rerouteFailed,
      isSignalLost: isSignalLost ?? this.isSignalLost,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
    status,
    mode,
    position,
    route,
    remainingDistanceMeters,
    remainingDurationSeconds,
    maneuver,
    isOffRoute,
    isRerouting,
    rerouteFailed,
    isSignalLost,
    failure,
  ];
}
