import 'dart:async';

import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

/// Chùa Cầu, Hội An (POI 356).
const chuaCau = NavigationCoordinate(latitude: 15.8771, longitude: 108.3262);

/// A point [meters] north of [from].
NavigationCoordinate northOf(NavigationCoordinate from, double meters) =>
    NavigationCoordinate(
      latitude: from.latitude + meters / 111195,
      longitude: from.longitude,
    );

/// A point [meters] east of [from] (at Hội An's latitude).
NavigationCoordinate eastOf(NavigationCoordinate from, double meters) =>
    NavigationCoordinate(
      latitude: from.latitude,
      longitude: from.longitude + meters / 106960,
    );

/// A straight route of [meters] going north to [chuaCau] with one turn.
NavigationRoute straightRouteTo(
  NavigationCoordinate destination, {
  double meters = 2000,
  double seconds = 600,
}) {
  final start = northOf(destination, meters);
  final middle = northOf(destination, meters / 2);
  return NavigationRoute(
    geometry: [start, middle, destination],
    distanceMeters: meters,
    durationSeconds: seconds,
    steps: [
      NavigationStep(
        instruction: 'Đi về hướng nam',
        direction: ManeuverDirection.straight,
        location: start,
        distanceMeters: meters / 2,
      ),
      NavigationStep(
        instruction: 'Rẽ trái vào Trần Phú',
        direction: ManeuverDirection.turnLeft,
        location: middle,
        distanceMeters: meters / 2,
      ),
      NavigationStep(
        instruction: 'Bạn đã đến nơi',
        direction: ManeuverDirection.arrive,
        location: destination,
        distanceMeters: 0,
      ),
    ],
  );
}

final class DirectionsCall {
  const DirectionsCall(this.origin, this.destination, this.mode);

  final NavigationCoordinate origin;
  final NavigationCoordinate destination;
  final TransportMode? mode;
}

final class FakeRouteDirections implements RouteDirectionsRepository {
  FakeRouteDirections({this.isAvailable = true});

  @override
  final bool isAvailable;

  final calls = <DirectionsCall>[];

  /// Answers each call in order; the last answer repeats. An `Exception` is
  /// thrown, a [NavigationRoute] returned, a [Completer] awaited.
  final answers = <Object>[];

  @override
  Future<NavigationRoute> getRoute({
    required NavigationCoordinate origin,
    required NavigationCoordinate destination,
    TransportMode? transportMode,
  }) async {
    calls.add(DirectionsCall(origin, destination, transportMode));
    final answer = answers.length >= calls.length
        ? answers[calls.length - 1]
        : (answers.isEmpty ? straightRouteTo(destination) : answers.last);
    if (answer is Completer<NavigationRoute>) return answer.future;
    if (answer is Exception) throw answer;
    return answer as NavigationRoute;
  }
}

final class FakeRouteOriginService implements PoiRouteOriginService {
  FakeRouteOriginService({
    this.permitted,
    this.requested = const PoiRouteOrigin(
      access: NavigationLocationAccess.granted,
    ),
  });

  NavigationCoordinate? permitted;
  PoiRouteOrigin requested;
  int requestCount = 0;
  int appSettingsOpened = 0;
  int locationSettingsOpened = 0;

  @override
  Future<NavigationCoordinate?> readIfPermitted() async => permitted;

  @override
  Future<PoiRouteOrigin> request() async {
    requestCount++;
    return requested;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsOpened++;
    return true;
  }
}

final class FakeLocationTracker implements NavigationLocationTracker {
  FakeLocationTracker({this.access = NavigationLocationAccess.granted});

  NavigationLocationAccess access;
  StreamController<NavigationPosition>? controller;
  int watchCount = 0;
  int appSettingsOpened = 0;
  int locationSettingsOpened = 0;

  bool get isWatching => controller?.hasListener ?? false;

  @override
  Future<NavigationLocationAccess> ensureAccess() async => access;

  @override
  Stream<NavigationPosition> watchPosition() {
    watchCount++;
    controller = StreamController<NavigationPosition>();
    return controller!.stream;
  }

  void emit(
    NavigationCoordinate coordinate, {
    double? accuracy = 5,
    DateTime? at,
  }) {
    controller!.add(
      NavigationPosition(
        coordinate: coordinate,
        timestamp: at ?? DateTime.utc(2026, 12, 21, 9),
        accuracyMeters: accuracy,
      ),
    );
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsOpened++;
    return true;
  }
}
