import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/offline_trip_manifest.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/arrival_detector.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/route_progress_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/active_trip_cubit.dart';

enum OfflineGuidanceStatus {
  waitingForPosition,
  locationError,
  onRoute,
  offRoute,
  noSavedRoute,
  arrived,
}

/// One destination of the offline trip, with the saved leg that ends at it.
final class OfflineGuidanceStop extends Equatable {
  const OfflineGuidanceStop({
    required this.name,
    required this.coordinate,
    required this.leg,
  });

  final String name;
  final NavigationCoordinate coordinate;

  /// Null when no saved leg leads here (same place as the previous stop, no
  /// start location, or a package whose legs cannot be matched).
  final NavigationRoute? leg;

  @override
  List<Object?> get props => [name, coordinate, leg];
}

final class OfflineGuidanceState extends Equatable {
  const OfflineGuidanceState({
    required this.stops,
    required this.targetIndex,
    this.status = OfflineGuidanceStatus.waitingForPosition,
    this.nextStep,
    this.distanceToNextStepMeters,
    this.remainingDistanceMeters,
    this.remainingDurationSeconds,
    this.straightLineMeters,
    this.compassDirection,
  });

  final List<OfflineGuidanceStop> stops;
  final int targetIndex;
  final OfflineGuidanceStatus status;
  final NavigationStep? nextStep;
  final double? distanceToNextStepMeters;
  final double? remainingDistanceMeters;
  final double? remainingDurationSeconds;

  /// Straight-line distance and compass direction to the target, shown when
  /// the saved leg cannot guide (off route or no leg).
  final double? straightLineMeters;
  final String? compassDirection;

  OfflineGuidanceStop? get target =>
      targetIndex < stops.length ? stops[targetIndex] : null;
  bool get hasNextStop => targetIndex < stops.length - 1;

  @override
  List<Object?> get props => [
    stops,
    targetIndex,
    status,
    nextStep,
    distanceToNextStepMeters,
    remainingDistanceMeters,
    remainingDurationSeconds,
    straightLineMeters,
    compassDirection,
  ];
}

/// UC-13 BR-40 / 5.a1: guidance from the downloaded UC-16 package while the
/// device is offline. Read-only: it never records progress (BR-40, UC-70).
class OfflineGuidanceCubit extends Cubit<OfflineGuidanceState> {
  OfflineGuidanceCubit({
    required OfflineTripSnapshot snapshot,
    DateTime Function()? clock,
    ArrivalDetector? arrivalDetector,
  }) : _arrivalDetector = arrivalDetector ?? ArrivalDetector(),
       super(_initialState(snapshot, (clock ?? DateTime.now)().toUtc())) {
    _resetTracker();
  }

  final ArrivalDetector _arrivalDetector;
  RouteProgressTracker? _tracker;
  NavigationPosition? _lastPosition;
  int _offRouteFixes = 0;

  void updatePosition(NavigationPosition position) {
    _lastPosition = position;
    final target = state.target;
    if (target == null || state.status == OfflineGuidanceStatus.arrived) {
      return;
    }

    final arrived = _arrivalDetector.update(
      position: position,
      candidates: [_asSessionItem(target)],
    );
    if (arrived != null) {
      emit(_base(OfflineGuidanceStatus.arrived));
      return;
    }

    final straight = distanceMeters(position.coordinate, target.coordinate);
    final compass = _compass(position.coordinate, target.coordinate);
    final tracker = _tracker;
    if (tracker == null) {
      emit(
        _base(
          OfflineGuidanceStatus.noSavedRoute,
          straightLineMeters: straight,
          compassDirection: compass,
        ),
      );
      return;
    }

    final progress = tracker.progress(position.coordinate);
    final threshold =
        ActiveTripCubit.offRouteThresholdMeters +
        math.min(
          position.accuracyMeters ?? 0,
          ActiveTripCubit.maxAccuracyAllowanceMeters,
        );
    _offRouteFixes = progress.distanceFromRouteMeters > threshold
        ? _offRouteFixes + 1
        : 0;
    if (_offRouteFixes >= ActiveTripCubit.offRouteConsecutiveFixes) {
      emit(
        _base(
          OfflineGuidanceStatus.offRoute,
          straightLineMeters: straight,
          compassDirection: compass,
        ),
      );
      return;
    }

    emit(
      OfflineGuidanceState(
        stops: state.stops,
        targetIndex: state.targetIndex,
        status: OfflineGuidanceStatus.onRoute,
        nextStep: progress.nextStep,
        distanceToNextStepMeters: progress.distanceToNextStepMeters,
        remainingDistanceMeters: progress.remainingDistanceMeters,
        remainingDurationSeconds: progress.remainingDurationSeconds,
      ),
    );
  }

  /// Surfaces a GPS stream failure so the UI never freezes silently on
  /// "waitingForPosition". The next valid fix recovers automatically.
  void reportLocationError() {
    if (state.target == null || state.status == OfflineGuidanceStatus.arrived) {
      return;
    }
    emit(_base(OfflineGuidanceStatus.locationError));
  }

  /// Moves to the following stop. The Traveler decides; nothing is recorded.
  void nextStop() {
    if (!state.hasNextStop) return;
    selectStop(state.targetIndex + 1);
  }

  /// Selects any stop in the downloaded package (read-only, BR-40).
  /// Immediately re-evaluates [_lastPosition] when available so standing still
  /// never stalls on "waitingForPosition".
  void selectStop(int index) {
    if (index < 0 ||
        index >= state.stops.length ||
        index == state.targetIndex) {
      return;
    }
    emit(OfflineGuidanceState(stops: state.stops, targetIndex: index));
    _resetTracker();
    final last = _lastPosition;
    if (last != null) {
      updatePosition(last);
    }
  }

  OfflineGuidanceState _base(
    OfflineGuidanceStatus status, {
    double? straightLineMeters,
    String? compassDirection,
  }) => OfflineGuidanceState(
    stops: state.stops,
    targetIndex: state.targetIndex,
    status: status,
    straightLineMeters: straightLineMeters,
    compassDirection: compassDirection,
  );

  void _resetTracker() {
    final leg = state.target?.leg;
    _tracker = leg == null ? null : RouteProgressTracker(leg);
    _offRouteFixes = 0;
    _arrivalDetector.reset();
  }

  /// [ArrivalDetector] reads only the id and the coordinate; the other fields
  /// are neutral placeholders because there is no session offline.
  NavigationSessionItem _asSessionItem(OfflineGuidanceStop stop) =>
      NavigationSessionItem(
        itemId: state.targetIndex + 1,
        sequenceNo: state.targetIndex + 1,
        poiId: 0,
        poiName: stop.name,
        latitude: stop.coordinate.latitude,
        longitude: stop.coordinate.longitude,
        plannedArrival: _epoch,
        plannedDeparture: _epoch,
        isMandatory: false,
        status: NavigationItemStatus.pending,
        reachedAt: null,
        skippedAt: null,
      );

  static OfflineGuidanceState _initialState(
    OfflineTripSnapshot snapshot,
    DateTime nowUtc,
  ) {
    final (stops, departures) = _stops(snapshot);
    var target = departures.indexWhere(
      (departure) => departure != null && departure.isAfter(nowUtc),
    );
    if (target < 0) target = 0;
    return OfflineGuidanceState(stops: stops, targetIndex: target);
  }

  /// Rebuilds the stop/leg pairing with the rule the UC-16 downloader uses: a
  /// leg is saved only between two different coordinates, in visit order,
  /// then to the end location.
  static (List<OfflineGuidanceStop>, List<DateTime?>) _stops(
    OfflineTripSnapshot snapshot,
  ) {
    final itinerary = snapshot.itinerary;
    final visits =
        itinerary.items
            .where(
              (item) =>
                  item.itemKind == ItineraryItemKind.visit &&
                  item.latitude != null &&
                  item.longitude != null,
            )
            .toList()
          ..sort((a, b) => a.sequenceNo.compareTo(b.sequenceNo));

    final targets = <(String, NavigationCoordinate, DateTime?)>[
      for (final (index, item) in visits.indexed)
        (
          item.poiName ?? 'Điểm ${index + 1}',
          NavigationCoordinate(
            latitude: item.latitude!,
            longitude: item.longitude!,
          ),
          item.plannedDeparture.toUtc(),
        ),
    ];

    final start = itinerary.startLocation;
    NavigationCoordinate? previous = start == null
        ? null
        : NavigationCoordinate(
            latitude: start.latitude,
            longitude: start.longitude,
          );
    final end = itinerary.endLocation;
    if (end != null && targets.isNotEmpty) {
      targets.add((
        'Điểm kết thúc',
        NavigationCoordinate(latitude: end.latitude, longitude: end.longitude),
        null,
      ));
    }

    final legIndexes = <int?>[];
    var saved = 0;
    for (final (_, coordinate, _) in targets) {
      final hasLeg = previous != null && previous != coordinate;
      legIndexes.add(hasLeg ? saved++ : null);
      previous = coordinate;
    }
    // A package from another pairing rule cannot be trusted leg by leg.
    final routes = snapshot.routes;
    final trusted = saved == routes.length;

    // An end location equal to the last stop is not a destination of its own.
    final stops = <OfflineGuidanceStop>[];
    final departures = <DateTime?>[];
    for (final (index, (name, coordinate, departure)) in targets.indexed) {
      final isEnd = end != null && index == targets.length - 1;
      final legIndex = legIndexes[index];
      if (isEnd && legIndex == null) continue;
      stops.add(
        OfflineGuidanceStop(
          name: name,
          coordinate: coordinate,
          leg: trusted && legIndex != null ? routes[legIndex] : null,
        ),
      );
      departures.add(departure);
    }
    return (stops, departures);
  }

  static final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  static const _compassPoints = [
    'Bắc',
    'Đông Bắc',
    'Đông',
    'Đông Nam',
    'Nam',
    'Tây Nam',
    'Tây',
    'Tây Bắc',
  ];

  static String _compass(NavigationCoordinate from, NavigationCoordinate to) {
    double rad(double degrees) => degrees * math.pi / 180;
    final lat1 = rad(from.latitude);
    final lat2 = rad(to.latitude);
    final dLon = rad(to.longitude - from.longitude);
    final y = math.sin(dLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final bearing = (math.atan2(y, x) * 180 / math.pi + 360) % 360;
    return _compassPoints[((bearing + 22.5) ~/ 45) % 8];
  }
}
