import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/services/poi_guidance_rules.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_navigation_state.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/route_progress_tracker.dart';

/// Live guidance to one POI outside any itinerary. Unlike UC-13 it creates no
/// navigation session and sends nothing to the TripMate backend; the route is
/// kept in memory only (Mapbox terms §2.10.1).
class PoiNavigationCubit extends Cubit<PoiNavigationState> {
  PoiNavigationCubit({
    required NavigationCoordinate destination,
    required NavigationLocationTracker tracker,
    required RouteDirectionsRepository directions,
    TransportMode initialMode = TransportMode.motorbike,
    DateTime Function()? clock,
    this.signalTimeout = const Duration(seconds: 20),
  }) : _destination = destination,
       _tracker = tracker,
       _directions = directions,
       _clock = clock ?? DateTime.now,
       super(PoiNavigationState(mode: initialMode));

  final NavigationCoordinate _destination;
  final NavigationLocationTracker _tracker;
  final RouteDirectionsRepository _directions;
  final DateTime Function() _clock;

  /// Without a fix for this long the signal counts as lost (MSG36).
  final Duration signalTimeout;

  final _offRoute = PoiOffRouteMonitor();
  StreamSubscription<NavigationPosition>? _positions;
  Timer? _signalWatchdog;
  RouteProgressTracker? _progress;
  int _routeGeneration = 0;
  bool _routeInFlight = false;

  Future<void> start() async {
    await stop();
    _emit(
      state.copyWith(status: PoiNavigationStatus.acquiring, clearFailure: true),
    );
    final access = await _tracker.ensureAccess();
    if (isClosed) return;
    switch (access) {
      case NavigationLocationAccess.denied:
      case NavigationLocationAccess.deniedForever:
        _emit(state.copyWith(status: PoiNavigationStatus.permissionDenied));
        return;
      case NavigationLocationAccess.serviceDisabled:
        _emit(state.copyWith(status: PoiNavigationStatus.serviceDisabled));
        return;
      case NavigationLocationAccess.granted:
        break;
    }
    _positions = _tracker.watchPosition().listen(
      _onPosition,
      onError: (Object _) => _emit(state.copyWith(isSignalLost: true)),
    );
    _armWatchdog();
  }

  /// Retries what failed: location access, or the route from the last fix.
  Future<void> retry() async {
    final position = state.position;
    if (state.status == PoiNavigationStatus.failure && position != null) {
      await _fetchRoute(position.coordinate);
      return;
    }
    await start();
  }

  Future<void> changeMode(TransportMode mode) async {
    if (mode == state.mode || state.status == PoiNavigationStatus.arrived) {
      return;
    }
    _emit(state.copyWith(mode: mode));
    final position = state.position;
    if (position != null) await _fetchRoute(position.coordinate);
  }

  Future<void> openSettings() async {
    if (state.status == PoiNavigationStatus.serviceDisabled) {
      await _tracker.openLocationSettings();
    } else {
      await _tracker.openAppSettings();
    }
  }

  /// Stops following the position ("Kết thúc", leaving the screen, arrival).
  Future<void> stop() async {
    _signalWatchdog?.cancel();
    _signalWatchdog = null;
    final positions = _positions;
    _positions = null;
    await positions?.cancel();
  }

  void _onPosition(NavigationPosition position) {
    if (isClosed || state.status == PoiNavigationStatus.arrived) return;
    _armWatchdog();
    var next = state.copyWith(position: position, isSignalLost: false);

    if (hasArrivedAtPoi(
      position.coordinate,
      position.accuracyMeters,
      _destination,
    )) {
      _routeGeneration++;
      _emit(
        next.copyWith(
          status: PoiNavigationStatus.arrived,
          remainingDistanceMeters: 0,
          remainingDurationSeconds: 0,
          clearManeuver: true,
          isOffRoute: false,
          isRerouting: false,
        ),
      );
      unawaited(stop());
      return;
    }

    final progress = _progress;
    if (progress == null) {
      _emit(next);
      if (!_routeInFlight && state.status == PoiNavigationStatus.acquiring) {
        unawaited(_fetchRoute(position.coordinate));
      }
      return;
    }

    next = _withProgress(next, progress, position.coordinate);
    final reroute = _offRoute.observe(
      progress.progress(position.coordinate).distanceFromRouteMeters,
      position.accuracyMeters,
      _clock(),
    );
    _emit(next);
    if (reroute && !_routeInFlight) {
      unawaited(_fetchRoute(position.coordinate, isReroute: true));
    }
  }

  PoiNavigationState _withProgress(
    PoiNavigationState base,
    RouteProgressTracker tracker,
    NavigationCoordinate at,
  ) {
    final progress = tracker.progress(at);
    final step = progress.nextStep;
    return base.copyWith(
      remainingDistanceMeters: progress.remainingDistanceMeters,
      remainingDurationSeconds: progress.remainingDurationSeconds,
      isOffRoute: progress.distanceFromRouteMeters > poiOffRouteThresholdMeters,
      maneuver: step == null
          ? null
          : ActiveTripManeuver(
              instruction: step.instruction,
              distanceMeters: progress.distanceToNextStepMeters.round(),
              direction: step.direction,
            ),
      clearManeuver: step == null,
    );
  }

  Future<void> _fetchRoute(
    NavigationCoordinate origin, {
    bool isReroute = false,
  }) async {
    final generation = ++_routeGeneration;
    final keepRoute = isReroute && _progress != null;
    _routeInFlight = true;
    _emit(
      keepRoute
          ? state.copyWith(isRerouting: true, rerouteFailed: false)
          : state.copyWith(
              status: PoiNavigationStatus.routing,
              clearFailure: true,
              isRerouting: _progress != null,
            ),
    );
    try {
      final route = await _directions.getRoute(
        origin: origin,
        destination: _destination,
        transportMode: state.mode,
      );
      if (isClosed || generation != _routeGeneration) return;
      final tracker = RouteProgressTracker(route);
      _progress = tracker;
      _offRoute.reset();
      final at = state.position?.coordinate ?? origin;
      _emit(
        _withProgress(
          state.copyWith(
            status: PoiNavigationStatus.navigating,
            route: route,
            isRerouting: false,
            rerouteFailed: false,
            clearFailure: true,
          ),
          tracker,
          at,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || generation != _routeGeneration) return;
      _emit(
        keepRoute
            ? state.copyWith(isRerouting: false, rerouteFailed: true)
            : _progress != null
            // A mode change failed: keep guiding on the route we have.
            ? state.copyWith(
                status: PoiNavigationStatus.navigating,
                isRerouting: false,
                rerouteFailed: true,
              )
            : state.copyWith(
                status: PoiNavigationStatus.failure,
                isRerouting: false,
                failure: failure,
              ),
      );
    } finally {
      if (generation == _routeGeneration) _routeInFlight = false;
    }
  }

  void _armWatchdog() {
    _signalWatchdog?.cancel();
    _signalWatchdog = Timer(signalTimeout, () {
      if (state.status != PoiNavigationStatus.arrived) {
        _emit(state.copyWith(isSignalLost: true));
      }
    });
  }

  void _emit(PoiNavigationState next) {
    if (!isClosed) emit(next);
  }

  @override
  Future<void> close() async {
    await stop();
    return super.close();
  }
}
