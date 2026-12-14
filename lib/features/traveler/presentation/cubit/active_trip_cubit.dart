import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/core/push/emergency_push_hint.dart';
import 'package:trip_mate_mobile/core/push/trip_push_messaging.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/services/offline_gps_sampler.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/services/offline_session_optimistic_updater.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/trip_alert_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/reroute_proposal.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/trip_alert.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/weather_advisory.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/rerouting_proposal_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_alert_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/arrival_detector.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/route_progress_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/weather_advisory_session_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/active_trip_state.dart';
import 'package:uuid/uuid.dart';

/// UC-13 live navigation. The Backend session records progress; GPS, arrival
/// detection, guidance, and deviation stay on the device.
class ActiveTripCubit extends Cubit<ActiveTripState> {
  ActiveTripCubit({
    required int itineraryId,
    required NavigationSessionRepository sessionRepository,
    NavigationLocationTracker? locationTracker,
    RouteDirectionsRepository? directionsRepository,
    ItineraryRepository? itineraryRepository,
    String itineraryTitle = 'Chuyến đi đang diễn ra',
    List<TripAlert>? initialAlerts,
    bool isDemoMode = false,
    ArrivalDetector? arrivalDetector,
    DateTime Function()? clock,
    String? idempotencyKey,
    NetworkInfo? networkInfo,
    TripAlertRepository? alertRepository,
    ReroutingProposalRepository? reroutingRepository,
    Stream<TripPushHint>? pushHints,
    Stream<EmergencyPushHint>? emergencyHints,
    WeatherAdvisorySessionStore? weatherAdvisoryStore,
    Duration overstayThreshold = defaultOverstayThreshold,
    OfflineSyncCubit? offlineSyncCubit,
    OfflineGpsSampler? offlineGpsSampler,
    String Function()? uuidGenerator,
  }) : _sessionRepository = sessionRepository,
       _networkInfo = networkInfo,
       _alertRepository = alertRepository,
       _reroutingRepository = reroutingRepository,
       _weatherAdvisoryStore =
           weatherAdvisoryStore ?? WeatherAdvisorySessionStore(),
       _overstayThreshold = overstayThreshold,
       _offlineSyncCubit = offlineSyncCubit,
       _offlineGpsSampler = offlineGpsSampler ?? OfflineGpsSampler(),
       _uuid = uuidGenerator ?? const Uuid().v4,
       _locationTracker = locationTracker,
       _directionsRepository = directionsRepository,
       _itineraryRepository = itineraryRepository,
       _arrivalDetector = arrivalDetector ?? ArrivalDetector(),
       _clock = clock ?? DateTime.now,
       _idempotencyKey = idempotencyKey ?? const Uuid().v4(),
       super(
         _initialState(
           itineraryId: itineraryId,
           itineraryTitle: itineraryTitle,
           initialAlerts: initialAlerts,
           isDemoMode: isDemoMode,
           isGuidanceAvailable: directionsRepository?.isAvailable ?? false,
         ),
       ) {
    _pushHintSubscription = pushHints?.listen((hint) {
      if (hint.sessionId == state.session?.sessionId) {
        unawaited(refreshAlerts());
      }
    });
    // Identifiers only: the Backend decides whether this session has ended.
    _emergencyHintSubscription = emergencyHints?.listen((hint) {
      if (hint is TravelerBookingHint) unawaited(refreshSession());
    });
    _syncedSessionSubscription = offlineSyncCubit?.syncedSessions.listen((
      updated,
    ) {
      if (!isClosed && updated.sessionId == state.session?.sessionId) {
        _applySession(updated, preferredTargetId: state.targetItemId);
      }
    });
  }

  static const offRouteThresholdMeters = 60.0;
  static const offRouteConsecutiveFixes = 3;
  static const maxAccuracyAllowanceMeters = 30.0;
  static const routeRequestCooldown = Duration(seconds: 30);

  /// Online guidance reacts faster than the offline fallback above.
  static const routeDeviationMeters = 30.0;
  static const routeDeviationFixes = 2;

  /// Shorter wait when the Traveler left the route: the old line is useless.
  static const offRouteRequestCooldown = Duration(seconds: 5);
  static const arrivalReevaluationInterval = Duration(seconds: 5);
  static const defaultOverstayThreshold = Duration(minutes: 15);

  final NavigationSessionRepository _sessionRepository;
  final NavigationLocationTracker? _locationTracker;
  final RouteDirectionsRepository? _directionsRepository;
  final ItineraryRepository? _itineraryRepository;
  final ArrivalDetector _arrivalDetector;
  final DateTime Function() _clock;
  final Duration _overstayThreshold;
  final NetworkInfo? _networkInfo;
  final TripAlertRepository? _alertRepository;
  final ReroutingProposalRepository? _reroutingRepository;
  final OfflineSyncCubit? _offlineSyncCubit;
  final OfflineGpsSampler _offlineGpsSampler;
  final String Function() _uuid;
  Timer? _rerouteExpiryTimer;
  final WeatherAdvisorySessionStore _weatherAdvisoryStore;
  StreamSubscription<bool>? _connectivitySubscription;
  StreamSubscription<TripPushHint>? _pushHintSubscription;
  StreamSubscription<EmergencyPushHint>? _emergencyHintSubscription;
  StreamSubscription<NavigationSession>? _syncedSessionSubscription;

  /// Set while another confirmation dialog is open, so an arrival question
  /// never stacks on top of it.
  bool _arrivalPromptsPaused = false;

  /// The last progress action that failed for a transport reason.
  Future<void> Function()? _retryAction;

  static const offlineMessage =
      'Bạn đang ngoại tuyến. Vui lòng kiểm tra kết nối mạng và thử lại.';

  /// One key per page instance so retried starts replay the same session.
  final String _idempotencyKey;

  StreamSubscription<NavigationPosition>? _positionSubscription;
  Timer? _arrivalTimer;
  Timer? _overstayTimer;
  NavigationPosition? _lastPosition;
  RouteProgressTracker? _routeTracker;
  int? _routeTargetItemId;
  bool _isRouteLoading = false;
  DateTime? _lastRouteRequestAt;
  int? _lastRouteRequestTargetId;
  int _trackingGeneration = 0;
  int _offRouteFixes = 0;
  DateTime? _arrivalDetectedAt;
  int _feedbackId = 0;
  int _alertRefreshGeneration = 0;

  static ActiveTripState _initialState({
    required int itineraryId,
    required String itineraryTitle,
    required List<TripAlert>? initialAlerts,
    required bool isDemoMode,
    required bool isGuidanceAvailable,
  }) {
    final alerts = initialAlerts ?? const <TripAlert>[];
    return ActiveTripState(
      itineraryId: itineraryId,
      itineraryTitle: itineraryTitle,
      alerts: alerts,
      activeBannerAlert: alerts.cast<TripAlert?>().firstWhere(
        (alert) => alert != null && !alert.isDismissedFromBanner,
        orElse: () => null,
      ),
      isGuidanceAvailable: isGuidanceAvailable,
      isDemoMode: isDemoMode,
    );
  }

  // ───────────────────────── Session lifecycle ───────────────────────── //

  /// Starts navigation, or resumes the Traveler's open session for this
  /// itinerary.
  Future<void> start() async {
    if (state.loadStatus == ActiveTripLoadStatus.ready) return;
    _watchConnectivity();
    _emit(
      state.copyWith(
        loadStatus: ActiveTripLoadStatus.loading,
        clearLoadError: true,
        canRetryLoad: true,
        clearConflictSession: true,
      ),
    );

    try {
      final session = await _sessionRepository.start(
        itineraryId: state.itineraryId,
        idempotencyKey: _idempotencyKey,
      );
      _onSessionLoaded(session);
    } on NavigationFailure catch (failure) {
      if (failure.reason == NavigationFailureReason.activeSessionExists &&
          failure.activeSessionId != null) {
        await _handleExistingSession(failure.activeSessionId!);
        return;
      }
      _failStart(
        failure.message,
        canRetry: !_permanentStartFailures.contains(failure.reason),
      );
    } on Failure catch (failure) {
      _failStart(failure.message);
    }
  }

  Future<void> _handleExistingSession(int sessionId) async {
    try {
      final existing = await _sessionRepository.getById(sessionId);
      if (await _isSameTrip(existing)) {
        _onSessionLoaded(existing, resumed: true);
      } else {
        _emit(
          state.copyWith(
            loadStatus: ActiveTripLoadStatus.conflict,
            conflictSession: existing,
            conflictSessionId: sessionId,
          ),
        );
      }
    } on NavigationFailure catch (failure) {
      // The Traveler may have lost access to the other trip (e.g. removed
      // from the group); its owner can still end it, so offer that.
      if (failure.reason == NavigationFailureReason.accessDenied) {
        _emit(
          state.copyWith(
            loadStatus: ActiveTripLoadStatus.conflict,
            conflictSessionId: sessionId,
          ),
        );
        return;
      }
      _failStart(failure.message);
    } on Failure catch (failure) {
      _failStart(failure.message);
    }
  }

  /// The session stores the itinerary version resolved at start, which may
  /// differ from the id this page was opened with; versions of one trip share
  /// the scheduling request.
  Future<bool> _isSameTrip(NavigationSession existing) async {
    if (existing.itineraryId == state.itineraryId) return true;
    final itineraries = _itineraryRepository;
    if (itineraries == null) return false;
    try {
      final requested = await itineraries.getById(state.itineraryId);
      final active = await itineraries.getById(existing.itineraryId);
      return requested.schedulingRequestId == active.schedulingRequestId;
    } catch (_) {
      return false;
    }
  }

  /// Closes the open session of another itinerary, then starts this one.
  Future<void> endConflictingSessionAndStart() async {
    final conflictId = state.conflictSessionId;
    if (conflictId == null || state.isSubmitting) return;
    _emit(state.copyWith(isSubmitting: true));
    try {
      await _sessionRepository.complete(conflictId);
      _emit(state.copyWith(isSubmitting: false));
      await start();
    } on Failure catch (failure) {
      _emit(
        state.copyWith(
          isSubmitting: false,
          feedback: _feedback(failure.message, isError: true),
        ),
      );
    }
  }

  /// Start rejections that a retry cannot change.
  static const _permanentStartFailures = {
    NavigationFailureReason.sessionInterrupted,
    NavigationFailureReason.outsideTripWindow,
    NavigationFailureReason.itineraryNotActive,
    NavigationFailureReason.tripAlreadyFinished,
    NavigationFailureReason.noNavigableItems,
    NavigationFailureReason.itineraryScheduleIncomplete,
    NavigationFailureReason.accessDenied,
  };

  void _failStart(String message, {bool canRetry = true}) {
    _emit(
      state.copyWith(
        loadStatus: ActiveTripLoadStatus.failed,
        loadErrorMessage: message,
        canRetryLoad: canRetry,
      ),
    );
  }

  void _onSessionLoaded(NavigationSession session, {bool resumed = false}) {
    _emit(
      state.copyWith(
        loadStatus: ActiveTripLoadStatus.ready,
        clearConflictSession: true,
        status: state.isDemoMode
            ? ActiveTripStatus.navigationActive
            : ActiveTripStatus.navigationInitial,
      ),
    );
    _applySession(
      session,
      feedback: resumed ? 'Đã tiếp tục chuyến đi đang diễn ra.' : null,
    );
    if (!state.isDemoMode) unawaited(refreshAlerts());
    if (!session.isCompleted) unawaited(_startTracking());
  }

  // ───────────────────────────── Location ───────────────────────────── //

  Future<void> _startTracking() async {
    final tracker = _locationTracker;
    if (tracker == null || state.isTerminal) return;
    final generation = ++_trackingGeneration;
    await _stopTracking();
    _emit(state.copyWith(status: ActiveTripStatus.navigationAcquiringPosition));

    final access = await tracker.ensureAccess();
    // A newer start, or a stop, superseded this attempt.
    if (isClosed || state.isTerminal || generation != _trackingGeneration) {
      return;
    }
    switch (access) {
      case NavigationLocationAccess.denied:
      case NavigationLocationAccess.deniedForever:
        _emit(
          state.copyWith(status: ActiveTripStatus.navigationPermissionDenied),
        );
        return;
      case NavigationLocationAccess.serviceDisabled:
        _emit(
          state.copyWith(
            status: ActiveTripStatus.navigationLocationServiceDisabled,
          ),
        );
        return;
      case NavigationLocationAccess.granted:
        break;
    }

    _positionSubscription = tracker.watchPosition().listen(
      updatePosition,
      onError: (Object _) {
        if (state.isTerminal) return;
        _emit(
          state.copyWith(
            status: ActiveTripStatus.navigationPositionUnavailable,
          ),
        );
      },
    );
    _arrivalTimer = Timer.periodic(arrivalReevaluationInterval, (_) {
      final last = _lastPosition;
      if (last != null) _detectArrival(last.coordinate, last.accuracyMeters);
    });
  }

  Future<void> _stopTracking({bool invalidate = false}) async {
    if (invalidate) _trackingGeneration++;
    _arrivalTimer?.cancel();
    _arrivalTimer = null;
    await _positionSubscription?.cancel();
    _positionSubscription = null;
  }

  /// Retries location access after the Traveler fixed permissions/settings.
  Future<void> retryLocation() => _startTracking();

  Future<void> openLocationSettings() async {
    await _locationTracker?.openLocationSettings();
  }

  Future<void> openAppSettings() async {
    await _locationTracker?.openAppSettings();
  }

  /// Applies a device position fix.
  void updatePosition(NavigationPosition position) {
    if (state.isTerminal || state.session == null) return;
    _lastPosition = position;

    var status = state.status;
    if (status == ActiveTripStatus.navigationInitial ||
        status == ActiveTripStatus.navigationAcquiringPosition ||
        status == ActiveTripStatus.navigationPositionUnavailable) {
      status = ActiveTripStatus.navigationActive;
    }
    _emit(
      _withProgress(
        state.copyWith(
          status: status,
          currentPosition: position,
          currentLatitude: position.coordinate.latitude,
          currentLongitude: position.coordinate.longitude,
        ),
        position,
      ),
    );

    _detectArrival(position.coordinate, position.accuracyMeters);
    _maybeBufferOfflineGps(position);
    _maybeRequestRoute();
  }

  void _maybeBufferOfflineGps(NavigationPosition position) {
    final syncCubit = _offlineSyncCubit;
    final session = state.session;
    if (syncCubit == null ||
        session == null ||
        state.isDemoMode ||
        state.isOnline ||
        state.isTerminal) {
      return;
    }
    final capturedAt = position.timestamp.toUtc();
    if (!_offlineGpsSampler.shouldRecord(
      sessionId: session.sessionId,
      coordinate: position.coordinate,
      timestampUtc: capturedAt,
    )) {
      return;
    }
    _offlineGpsSampler.markRecorded(
      sessionId: session.sessionId,
      coordinate: position.coordinate,
      timestampUtc: capturedAt,
    );
    final record = OfflineSyncRecord.gpsPoint(
      clientRecordId: _uuid(),
      sessionId: session.sessionId,
      itineraryId: session.itineraryId,
      capturedAtUtc: capturedAt,
      localVersion: session.itineraryVersion > 0 ? session.itineraryVersion : 1,
      latitude: position.coordinate.latitude,
      longitude: position.coordinate.longitude,
      itineraryTitle: state.itineraryTitle,
    );
    unawaited(syncCubit.enqueueRecord(record).catchError((Object _) {}));
  }

  ActiveTripState _withProgress(
    ActiveTripState next,
    NavigationPosition position,
  ) {
    final target = next.targetItem;
    if (target == null) {
      _offRouteFixes = 0;
      return next.copyWith(
        clearDistance: true,
        clearRemainingDuration: true,
        clearManeuver: true,
        status: next.status == ActiveTripStatus.navigationOffRouteDeviation
            ? ActiveTripStatus.navigationActive
            : null,
      );
    }

    final tracker = _routeTargetItemId == target.itemId ? _routeTracker : null;
    if (tracker == null) {
      _offRouteFixes = 0;
      return next.copyWith(
        status: next.status == ActiveTripStatus.navigationOffRouteDeviation
            ? ActiveTripStatus.navigationActive
            : null,
        distanceToTargetMeters: distanceMeters(
          position.coordinate,
          _coordinateOf(target),
        ),
        clearRemainingDuration: true,
        clearManeuver: true,
      );
    }

    final progress = tracker.progress(position.coordinate);
    final threshold =
        routeDeviationMeters +
        math.min(position.accuracyMeters ?? 0, maxAccuracyAllowanceMeters);
    _offRouteFixes = progress.distanceFromRouteMeters > threshold
        ? _offRouteFixes + 1
        : 0;
    final isOffRoute = _offRouteFixes >= routeDeviationFixes;
    if (isOffRoute &&
        next.status != ActiveTripStatus.navigationOffRouteDeviation) {
      unawaited(_reportDeviation(target.itemId));
    }
    final step = progress.nextStep;

    return next.copyWith(
      status: isOffRoute
          ? ActiveTripStatus.navigationOffRouteDeviation
          : (next.status == ActiveTripStatus.navigationOffRouteDeviation
                ? ActiveTripStatus.navigationActive
                : null),
      distanceToTargetMeters: progress.remainingDistanceMeters,
      remainingDurationSeconds: progress.remainingDurationSeconds,
      currentManeuver: step == null
          ? null
          : ActiveTripManeuver(
              instruction: step.instruction,
              distanceMeters: progress.distanceToNextStepMeters.round(),
              direction: step.direction,
            ),
      clearManeuver: step == null,
    );
  }

  // ───────────────────────────── Guidance ───────────────────────────── //

  void _maybeRequestRoute() {
    final directions = _directionsRepository;
    final target = state.targetItem;
    final position = _lastPosition;
    if (directions == null ||
        !directions.isAvailable ||
        target == null ||
        position == null ||
        _isRouteLoading ||
        state.isTerminal) {
      return;
    }

    final needsRoute =
        _routeTargetItemId != target.itemId ||
        state.status == ActiveTripStatus.navigationOffRouteDeviation;
    if (!needsRoute) return;
    final lastRequest = _lastRouteRequestAt;
    final cooldown =
        state.status == ActiveTripStatus.navigationOffRouteDeviation
        ? offRouteRequestCooldown
        : routeRequestCooldown;
    // The cooldown applies per target whether or not the last request
    // succeeded, so an offline device or an unroutable stop cannot cause a
    // request on every GPS fix.
    if (lastRequest != null &&
        _lastRouteRequestTargetId == target.itemId &&
        _clock().difference(lastRequest) < cooldown) {
      return;
    }
    unawaited(_fetchRoute(directions, position.coordinate, target));
  }

  Future<void> _fetchRoute(
    RouteDirectionsRepository directions,
    NavigationCoordinate origin,
    NavigationSessionItem target,
  ) async {
    _isRouteLoading = true;
    _lastRouteRequestAt = _clock();
    _lastRouteRequestTargetId = target.itemId;
    try {
      final route = await directions.getRoute(
        origin: origin,
        destination: _coordinateOf(target),
        // Each leg may use its own mode; older sessions only carry the
        // trip-wide one.
        transportMode:
            target.transportModeFromPrevious ?? state.session?.transportMode,
      );
      if (isClosed || state.targetItemId != target.itemId) return;
      _routeTracker = RouteProgressTracker(route);
      _routeTargetItemId = target.itemId;
      _offRouteFixes = 0;
      var next = state.copyWith(
        route: route,
        status: state.status == ActiveTripStatus.navigationOffRouteDeviation
            ? ActiveTripStatus.navigationActive
            : null,
      );
      final position = _lastPosition;
      if (position != null) next = _withProgress(next, position);
      _emit(next);
    } on Failure {
      // Guidance is best effort: keep straight-line distance and retry after
      // the cooldown.
    } finally {
      _isRouteLoading = false;
    }
  }

  /// Chooses which stop to head to. Any Pending or Skipped stop is allowed.
  /// While exploring, the Traveler first departs from the current stop.
  Future<void> selectTarget(int itemId) async {
    final item = state.session?.itemById(itemId);
    if (item == null || !item.isReachable || state.isTerminal) return;
    if (state.isExploring) {
      await depart(targetItemId: itemId);
      return;
    }
    _setTarget(itemId);
  }

  void _setTarget(int? itemId) {
    if (state.targetItemId == itemId) return;
    _routeTracker = null;
    _routeTargetItemId = null;
    _lastRouteRequestAt = null;
    _lastRouteRequestTargetId = null;
    _offRouteFixes = 0;
    var next = state.copyWith(
      targetItemId: itemId,
      clearTarget: itemId == null,
      clearRoute: true,
      clearManeuver: true,
      clearDistance: true,
      clearRemainingDuration: true,
    );
    final position = _lastPosition;
    if (position != null) next = _withProgress(next, position);
    _emit(next);
    _maybeRequestRoute();
  }

  // ───────────────────────────── Arrival ────────────────────────────── //

  void _detectArrival(NavigationCoordinate coordinate, double? accuracy) {
    final session = state.session;
    final position = NavigationPosition(
      coordinate: coordinate,
      timestamp: _clock(),
      accuracyMeters: accuracy,
    );
    // A pending question about a stop the Traveler has since walked away from
    // is withdrawn instead of lingering with a stale stop name.
    final promptItemId = state.arrivalPromptItemId;
    final promptItem = promptItemId == null
        ? null
        : session?.itemById(promptItemId);
    if (promptItem != null &&
        !state.isSubmitting &&
        _arrivalDetector.hasLeft(position: position, item: promptItem)) {
      _emit(state.copyWith(clearArrivalPrompt: true));
      return;
    }
    // While exploring, the Traveler is at a stop; nearby stops must not be
    // proposed until they depart (they can still pick a stop manually).
    if (session == null ||
        session.isCompleted ||
        session.isExploring ||
        state.arrivalPromptItemId != null ||
        state.isSubmitting) {
      return;
    }
    // Dwell time keeps counting while another dialog is open, so the question
    // appears as soon as that dialog closes.
    final itemId = _arrivalDetector.update(
      position: position,
      candidates: session.reachableItems,
    );
    if (itemId != null && !_arrivalPromptsPaused) _promptArrival(itemId);
  }

  void _promptArrival(int itemId) {
    _arrivalDetectedAt = _clock();
    _emit(state.copyWith(arrivalPromptItemId: itemId));
  }

  /// The Traveler confirmed the detected arrival.
  Future<void> confirmArrival() async {
    final itemId = state.arrivalPromptItemId;
    if (itemId == null) return;
    final occurredAt = _arrivalDetectedAt ?? _clock();
    _emit(state.copyWith(clearArrivalPrompt: true));
    await reachItem(itemId, occurredAt: occurredAt);
  }

  /// Holds arrival questions while another dialog is on screen.
  void pauseArrivalPrompts() => _arrivalPromptsPaused = true;

  void resumeArrivalPrompts() => _arrivalPromptsPaused = false;

  /// Sends the last failed progress action again (SnackBar "Retry").
  Future<void> retryLastAction() async {
    final action = _retryAction;
    _retryAction = null;
    if (action != null) await action();
  }

  /// The Traveler answered "Not yet": stop proposing this stop until they
  /// leave its area.
  void dismissArrivalPrompt() {
    final itemId = state.arrivalPromptItemId;
    if (itemId == null) return;
    _arrivalDetector.suppress(itemId);
    _emit(state.copyWith(clearArrivalPrompt: true));
  }

  // ─────────────────────────── Progress actions ──────────────────────── //

  Future<void> reachItem(int itemId, {DateTime? occurredAt}) async {
    final item = state.session?.itemById(itemId);
    if (item == null) return;
    final time = (occurredAt ?? _clock()).toUtc();
    await _mutate(
      (sessionId) => _sessionRepository.reachItem(
        sessionId: sessionId,
        itemId: itemId,
        occurredAt: time,
      ),
      successMessage: 'Đã đến ${item.poiName}.',
      retry: () => reachItem(itemId, occurredAt: time),
      offlineRecordBuilder: (session) => OfflineSyncRecord.itemReached(
        clientRecordId: _uuid(),
        sessionId: session.sessionId,
        itineraryId: session.itineraryId,
        capturedAtUtc: time,
        localVersion: session.itineraryVersion > 0
            ? session.itineraryVersion
            : 1,
        itemId: itemId,
        stopName: item.poiName,
        itineraryTitle: state.itineraryTitle,
      ),
    );
  }

  Future<void> skipItem(int itemId) async {
    final item = state.session?.itemById(itemId);
    if (item == null) return;
    final time = _clock().toUtc();
    await _mutate(
      (sessionId) => _sessionRepository.skipItem(
        sessionId: sessionId,
        itemId: itemId,
        occurredAt: time,
      ),
      successMessage: 'Đã bỏ qua ${item.poiName}.',
      retry: () => skipItem(itemId),
      // Skipping the stop the Traveler was heading to moves on to the next one.
      keepCurrentTarget: itemId != state.targetItemId,
      offlineRecordBuilder: (session) => OfflineSyncRecord.itemSkipped(
        clientRecordId: _uuid(),
        sessionId: session.sessionId,
        itineraryId: session.itineraryId,
        capturedAtUtc: time,
        localVersion: session.itineraryVersion > 0
            ? session.itineraryVersion
            : 1,
        itemId: itemId,
        stopName: item.poiName,
        itineraryTitle: state.itineraryTitle,
      ),
    );
  }

  /// Leaves the current stop and heads to [targetItemId] or the suggested
  /// next stop.
  Future<void> depart({int? targetItemId}) async {
    final time = _clock().toUtc();
    final exploringName = state.exploringItem?.poiName;
    await _mutate(
      (sessionId) =>
          _sessionRepository.depart(sessionId: sessionId, occurredAt: time),
      preferredTargetId: targetItemId,
      retry: () => depart(targetItemId: targetItemId),
      offlineRecordBuilder: (session) => OfflineSyncRecord.departed(
        clientRecordId: _uuid(),
        sessionId: session.sessionId,
        itineraryId: session.itineraryId,
        capturedAtUtc: time,
        localVersion: session.itineraryVersion > 0
            ? session.itineraryVersion
            : 1,
        stopName: exploringName,
        itineraryTitle: state.itineraryTitle,
      ),
    );
  }

  Future<void> finish() async {
    final time = _clock().toUtc();
    await _mutate(
      _sessionRepository.complete,
      retry: finish,
      offlineRecordBuilder: (session) => OfflineSyncRecord.finished(
        clientRecordId: _uuid(),
        sessionId: session.sessionId,
        itineraryId: session.itineraryId,
        capturedAtUtc: time,
        localVersion: session.itineraryVersion > 0
            ? session.itineraryVersion
            : 1,
        itineraryTitle: state.itineraryTitle,
      ),
    );
  }

  /// UC-70 (BR-164): Captures a trip note into the local offline sync queue
  /// with local version and UTC timestamp for automatic sync upon reconnect.
  Future<void> captureOfflineNote(String noteText, {int? itemId}) async {
    final session = state.session;
    final syncCubit = _offlineSyncCubit;
    final trimmed = noteText.trim();
    if (session == null ||
        session.isCompleted ||
        syncCubit == null ||
        state.isDemoMode ||
        trimmed.isEmpty) {
      return;
    }
    final item = itemId != null ? session.itemById(itemId) : null;
    final record = OfflineSyncRecord.note(
      clientRecordId: _uuid(),
      sessionId: session.sessionId,
      itineraryId: session.itineraryId,
      capturedAtUtc: _clock().toUtc(),
      localVersion: session.itineraryVersion > 0 ? session.itineraryVersion : 1,
      itemId: item?.itemId ?? itemId,
      stopName: item?.poiName,
      itineraryTitle: state.itineraryTitle,
      noteText: trimmed,
    );
    await _queueOfflineMutation(
      session: session,
      record: record,
      feedbackMessage: 'Đã lưu ghi chú chuyến đi để đồng bộ khi có mạng.',
      preferredTargetId: state.targetItemId,
      keepCurrentTarget: true,
    );
  }

  /// UC-70 (BR-164): Captures a trip photo reference into the local offline
  /// sync queue with local version and UTC timestamp.
  Future<void> captureOfflinePhoto(String photoRef, {int? itemId}) async {
    final session = state.session;
    final syncCubit = _offlineSyncCubit;
    final trimmed = photoRef.trim();
    if (session == null ||
        session.isCompleted ||
        syncCubit == null ||
        state.isDemoMode ||
        trimmed.isEmpty) {
      return;
    }
    final item = itemId != null ? session.itemById(itemId) : null;
    final record = OfflineSyncRecord.photo(
      clientRecordId: _uuid(),
      sessionId: session.sessionId,
      itineraryId: session.itineraryId,
      capturedAtUtc: _clock().toUtc(),
      localVersion: session.itineraryVersion > 0 ? session.itineraryVersion : 1,
      itemId: item?.itemId ?? itemId,
      stopName: item?.poiName,
      itineraryTitle: state.itineraryTitle,
      photoRef: trimmed,
    );
    await _queueOfflineMutation(
      session: session,
      record: record,
      feedbackMessage: 'Đã lưu ảnh chuyến đi để đồng bộ khi có mạng.',
      preferredTargetId: state.targetItemId,
      keepCurrentTarget: true,
    );
  }

  Future<void> _mutate(
    Future<NavigationSession> Function(int sessionId) action, {
    String? successMessage,
    int? preferredTargetId,
    bool keepCurrentTarget = true,
    Future<void> Function()? retry,
    OfflineSyncRecord Function(NavigationSession session)? offlineRecordBuilder,
  }) async {
    final session = state.session;
    if (session == null || session.isCompleted || state.isSubmitting) return;
    if (!state.isOnline) {
      if (_offlineSyncCubit != null &&
          !state.isDemoMode &&
          offlineRecordBuilder != null) {
        await _queueOfflineMutation(
          session: session,
          record: offlineRecordBuilder(session),
          feedbackMessage: successMessage == null
              ? 'Đã lưu thao tác ngoại tuyến để tự động đồng bộ khi có mạng.'
              : '$successMessage (Đã lưu ngoại tuyến)',
          preferredTargetId: preferredTargetId,
          keepCurrentTarget: keepCurrentTarget,
        );
        return;
      }
      _retryAction = retry;
      _emit(
        state.copyWith(
          feedback: _feedback(
            offlineMessage,
            isError: true,
            canRetry: retry != null,
          ),
        ),
      );
      return;
    }
    _retryAction = null;
    _emit(state.copyWith(isSubmitting: true));
    try {
      final updated = await action(session.sessionId);
      _applySession(
        updated,
        feedback: successMessage,
        preferredTargetId:
            preferredTargetId ??
            (keepCurrentTarget ? state.targetItemId : null),
      );
    } on NavigationFailure catch (failure) {
      final refreshed =
          failure.reason == NavigationFailureReason.sessionCompleted ||
              failure.reason == NavigationFailureReason.sessionInterrupted ||
              failure.reason == NavigationFailureReason.itemAlreadyReached
          ? await _tryRefresh(session.sessionId)
          : null;
      if (refreshed != null) {
        _applySession(
          refreshed,
          feedback: failure.message,
          isError: true,
          preferredTargetId: state.targetItemId,
        );
      } else {
        _emit(
          state.copyWith(
            isSubmitting: false,
            feedback: _feedback(failure.message, isError: true),
          ),
        );
      }
    } on NetworkFailure catch (failure) {
      if (_offlineSyncCubit != null &&
          !state.isDemoMode &&
          offlineRecordBuilder != null) {
        await _queueOfflineMutation(
          session: session,
          record: offlineRecordBuilder(session),
          feedbackMessage:
              'Mất kết nối — đã lưu thao tác để tự động đồng bộ khi có mạng.',
          preferredTargetId: preferredTargetId,
          keepCurrentTarget: keepCurrentTarget,
        );
        return;
      }
      _retryAction = retry;
      _emit(
        state.copyWith(
          isSubmitting: false,
          feedback: _feedback(
            failure.message,
            isError: true,
            canRetry: retry != null,
          ),
        ),
      );
    } on Failure catch (failure) {
      // Transport failures (timeout, no connection) are worth retrying;
      // business rejections are not.
      _retryAction = retry;
      _emit(
        state.copyWith(
          isSubmitting: false,
          feedback: _feedback(
            failure.message,
            isError: true,
            canRetry: retry != null,
          ),
        ),
      );
    }
  }

  Future<void> _queueOfflineMutation({
    required NavigationSession session,
    required OfflineSyncRecord record,
    required String feedbackMessage,
    required int? preferredTargetId,
    required bool keepCurrentTarget,
  }) async {
    final syncCubit = _offlineSyncCubit;
    if (syncCubit == null) return;
    try {
      await syncCubit.enqueueRecord(record);
      final optimistic = OfflineSessionOptimisticUpdater.apply(session, record);
      _applySession(
        optimistic,
        feedback: feedbackMessage,
        preferredTargetId:
            preferredTargetId ??
            (keepCurrentTarget ? state.targetItemId : null),
      );
    } on Failure catch (failure) {
      _emit(
        state.copyWith(
          isSubmitting: false,
          feedback: _feedback(failure.message, isError: true),
        ),
      );
    }
  }

  /// Re-reads the Backend session on resume and reconnect, so a stop made while
  /// the app was away ends local progression. A failed read keeps the current
  /// session: the next mutation is still rejected by the Backend.
  Future<void> refreshSession() async {
    final session = state.session;
    if (session == null || state.isTerminal || state.isDemoMode) return;
    final refreshed = await _tryRefresh(session.sessionId);
    if (refreshed != null && refreshed.isCompleted) {
      _applySession(refreshed);
    }
  }

  Future<NavigationSession?> _tryRefresh(int sessionId) async {
    try {
      return await _sessionRepository.getById(sessionId);
    } on Failure {
      return null;
    }
  }

  void _applySession(
    NavigationSession session, {
    String? feedback,
    bool isError = false,
    int? preferredTargetId,
  }) {
    if (isClosed) return;
    final completed = session.isCompleted;
    // A new leg starts after departing: dwell time is counted afresh.
    if (state.isExploring && !session.isExploring) _arrivalDetector.reset();
    final targetId = completed || session.isExploring
        ? null
        : _chooseTarget(session, preferredTargetId);
    final now = _clock().toUtc();
    bool isAlertResolvedBySession(TripAlert alert) {
      if (alert.isResolved) return true;
      if (completed) return true;
      if (alert.isOverstay) {
        return !session.isExploring ||
            session.exploringItemId != alert.affectedItemId;
      }
      if (alert.type == TripAlertType.delay && alert.affectedItemId != null) {
        final item = session.itemById(alert.affectedItemId);
        return item != null &&
            (item.isReached || item.status == NavigationItemStatus.skipped);
      }
      return false;
    }

    final resolvedAlerts = [
      for (final alert in state.alerts)
        if (!alert.isResolved && isAlertResolvedBySession(alert))
          alert.copyWith(resolvedAt: now)
        else
          alert,
    ];
    final currentBanner = state.activeBannerAlert;
    final clearBanner =
        currentBanner != null && isAlertResolvedBySession(currentBanner);

    _emit(
      state.copyWith(
        session: session,
        itineraryVersion: session.itineraryVersion,
        isSubmitting: false,
        alerts: resolvedAlerts,
        clearBannerAlert: clearBanner,
        clearArrivalPrompt:
            completed ||
            (state.arrivalPromptItemId != null &&
                !(session.itemById(state.arrivalPromptItemId)?.isReachable ??
                    false)),
        status: completed ? ActiveTripStatus.navigationTripCompleted : null,
        isRerouteSheetVisible: completed ? false : null,
        feedback: feedback == null
            ? null
            : _feedback(feedback, isError: isError),
      ),
    );
    if (completed) {
      _syncOverstayMonitor(session);
      unawaited(_stopTracking(invalidate: true));
      _routeTracker = null;
      _routeTargetItemId = null;
      _emit(
        state.copyWith(
          clearTarget: true,
          clearRoute: true,
          clearManeuver: true,
          clearDistance: true,
          clearRemainingDuration: true,
        ),
      );
      return;
    }
    _syncOverstayMonitor(session);
    _setTarget(targetId);
  }

  /// Keeps the current target while it is still reachable; otherwise uses the
  /// Backend suggestion. Skipped stops are targeted only when the Traveler
  /// explicitly chooses them.
  static int? _chooseTarget(NavigationSession session, int? preferredId) {
    final preferred = session.itemById(preferredId);
    if (preferred != null && preferred.isReachable) return preferred.itemId;
    return session.nextItemId;
  }

  static NavigationCoordinate _coordinateOf(NavigationSessionItem item) =>
      NavigationCoordinate(latitude: item.latitude, longitude: item.longitude);

  ActiveTripFeedback _feedback(
    String message, {
    bool isError = false,
    bool canRetry = false,
  }) => ActiveTripFeedback(
    id: ++_feedbackId,
    message: message,
    isError: isError,
    canRetry: canRetry,
  );

  void _emit(ActiveTripState next) {
    if (!isClosed) emit(next);
  }

  @override
  Future<void> close() async {
    _trackingGeneration++;
    _arrivalTimer?.cancel();
    _arrivalTimer = null;
    _overstayTimer?.cancel();
    _overstayTimer = null;
    _cancelRerouteExpiry();
    await _connectivitySubscription?.cancel();
    await _pushHintSubscription?.cancel();
    await _emergencyHintSubscription?.cancel();
    await _syncedSessionSubscription?.cancel();
    await _stopTracking(invalidate: true);
    return super.close();
  }

  /// Keeps the Online/Offline badge in step with the device connection.
  void _watchConnectivity() {
    final networkInfo = _networkInfo;
    if (networkInfo == null || _connectivitySubscription != null) return;
    _connectivitySubscription = networkInfo.onConnectivityChanged.listen((
      isOnline,
    ) {
      if (state.isOnline != isOnline) _emit(state.copyWith(isOnline: isOnline));
      if (isOnline && state.session != null && !state.isDemoMode) {
        unawaited(refreshSession());
        unawaited(refreshAlerts());
      }
    }, onError: (Object _) {});
    unawaited(
      networkInfo.isConnected
          .then((isOnline) {
            if (!isClosed && state.isOnline != isOnline) {
              _emit(state.copyWith(isOnline: isOnline));
            }
          })
          .catchError((Object _) {}),
    );
  }

  // ─────────────────────────── UC-14 alerts ─────────────────────────── //

  Future<void> refreshAlerts() async {
    final repository = _alertRepository;
    final sessionId = state.session?.sessionId;
    if (repository == null || sessionId == null || state.isTerminal) return;
    final generation = ++_alertRefreshGeneration;
    _emit(
      state.copyWith(
        alertRefreshStatus: AlertRefreshStatus.loading,
        clearAlertRefreshError: true,
      ),
    );
    List<TripAlert>? loadedAlerts;
    List<WeatherAdvisory>? loadedAdvisories;
    var alertFailed = false;
    var advisoryFailed = false;
    await Future.wait<void>([
      () async {
        try {
          loadedAlerts = await repository.listAlerts(sessionId);
        } on Failure {
          alertFailed = true;
          // Preserve the last server-backed alert list.
        }
      }(),
      () async {
        try {
          loadedAdvisories = await repository.listWeatherAdvisories(sessionId);
        } on Failure {
          advisoryFailed = true;
          // Preserve the current advisory independently from alert history.
        }
      }(),
    ]);
    if (isClosed || generation != _alertRefreshGeneration) return;
    if (loadedAlerts == null && loadedAdvisories == null) {
      _emit(
        state.copyWith(
          alertRefreshStatus: AlertRefreshStatus.failure,
          alertRefreshError: 'Không thể làm mới cảnh báo. Vui lòng thử lại.',
        ),
      );
      return;
    }

    final serverAlerts = (loadedAlerts ?? state.alerts)
        .where((alert) => !alert.isLocalOverstay)
        .toList();
    final previousById = {for (final alert in state.alerts) alert.id: alert};
    final persistedOverstayItemIds = serverAlerts
        .where((alert) => alert.isOverstay && alert.affectedItemId != null)
        .map((alert) => alert.affectedItemId!)
        .toSet();
    final exploringItemId = state.session?.isExploring == true
        ? state.session?.exploringItemId
        : null;
    final retainedLocalOverstays = state.alerts
        .where(
          (alert) =>
              alert.isLocalOverstay &&
              alert.affectedItemId != null &&
              alert.affectedItemId == exploringItemId &&
              !persistedOverstayItemIds.contains(alert.affectedItemId),
        )
        .toList(growable: false);
    final mergedServer = serverAlerts.map((alert) {
      final previous = previousById[alert.id];
      final previousLocal = alert.isOverstay && alert.affectedItemId != null
          ? previousById['${TripAlert.localOverstayIdPrefix}${alert.affectedItemId}']
          : null;
      return alert.copyWith(
        isRead:
            alert.isRead ||
            (previous?.isRead ?? false) ||
            (previousLocal?.isRead ?? false),
        isDismissedFromBanner:
            alert.isDismissedFromBanner ||
            (previous?.isDismissedFromBanner ?? false) ||
            (previousLocal?.isDismissedFromBanner ?? false),
      );
    });
    final merged = [...retainedLocalOverstays, ...mergedServer]
      ..sort((left, right) => right.timestamp.compareTo(left.timestamp));
    final banner = merged.cast<TripAlert?>().firstWhere(
      (alert) =>
          alert != null &&
          !alert.isRead &&
          !alert.isResolved &&
          !alert.isDismissedFromBanner,
      orElse: () => null,
    );
    final persistedRainItemIds = merged
        .where(
          (alert) =>
              alert.messageCode == 'trip_alert.weather_advisory' &&
              !alert.isResolved &&
              alert.affectedItemId != null,
        )
        .map((alert) => alert.affectedItemId)
        .toSet();
    final advisory = loadedAdvisories == null
        ? state.activeWeatherAdvisory
        : loadedAdvisories!.cast<WeatherAdvisory?>().firstWhere(
            (item) =>
                item != null &&
                !persistedRainItemIds.contains(item.itemId) &&
                !_weatherAdvisoryStore.isDismissed(item.advisoryKey),
            orElse: () => null,
          );
    _emit(
      state.copyWith(
        alerts: merged,
        activeBannerAlert: banner,
        clearBannerAlert: banner == null,
        activeWeatherAdvisory: advisory,
        clearWeatherAdvisory:
            advisory == null || persistedRainItemIds.contains(advisory.itemId),
        alertRefreshStatus: alertFailed || advisoryFailed
            ? AlertRefreshStatus.failure
            : AlertRefreshStatus.success,
        alertRefreshError: alertFailed || advisoryFailed
            ? 'Một số cảnh báo không thể làm mới.'
            : null,
        clearAlertRefreshError: !alertFailed && !advisoryFailed,
      ),
    );
  }

  void _syncOverstayMonitor(NavigationSession session) {
    _overstayTimer?.cancel();
    _overstayTimer = null;
    final exploringItem = session.isCompleted || !session.isExploring
        ? null
        : session.exploringItem;
    if (exploringItem == null) {
      _clearLocalOverstayAlerts();
      return;
    }
    _clearLocalOverstayAlerts(exceptItemId: exploringItem.itemId);
    final deadline = exploringItem.plannedDeparture.add(_overstayThreshold);
    final now = _clock();
    if (now.isAfter(deadline)) {
      _raiseLocalOverstayAlert(exploringItem);
      return;
    }
    _overstayTimer = Timer(deadline.difference(now), () {
      if (isClosed) return;
      final active = state.session;
      if (active == null ||
          active.isCompleted ||
          !active.isExploring ||
          active.exploringItemId != exploringItem.itemId) {
        return;
      }
      _raiseLocalOverstayAlert(exploringItem);
    });
  }

  void _clearLocalOverstayAlerts({int? exceptItemId}) {
    final hadRemoved = state.alerts.any(
      (alert) => alert.isLocalOverstay && alert.affectedItemId != exceptItemId,
    );
    if (!hadRemoved) return;
    final remaining = state.alerts
        .where(
          (alert) =>
              !alert.isLocalOverstay || alert.affectedItemId == exceptItemId,
        )
        .toList(growable: false);
    final currentBanner = state.activeBannerAlert;
    final clearBanner =
        currentBanner != null &&
        currentBanner.isLocalOverstay &&
        currentBanner.affectedItemId != exceptItemId;
    final nextBanner = clearBanner
        ? remaining.cast<TripAlert?>().firstWhere(
            (alert) =>
                alert != null &&
                !alert.isRead &&
                !alert.isResolved &&
                !alert.isDismissedFromBanner,
            orElse: () => null,
          )
        : currentBanner;
    _emit(
      state.copyWith(
        alerts: remaining,
        activeBannerAlert: nextBanner,
        clearBannerAlert: nextBanner == null,
      ),
    );
  }

  void _raiseLocalOverstayAlert(NavigationSessionItem item) {
    final alreadyExists = state.alerts.any(
      (alert) =>
          alert.isOverstay &&
          !alert.isResolved &&
          alert.affectedItemId == item.itemId,
    );
    if (alreadyExists) return;
    addAlert(
      TripAlert(
        id: '${TripAlert.localOverstayIdPrefix}${item.itemId}',
        title: 'Quá thời gian dừng chân',
        description: TripAlertModel.overstayDescription(
          item.poiName,
          item.plannedDeparture,
        ),
        severity: AlertSeverity.warning,
        type: TripAlertType.delay,
        affectedStopName: item.poiName,
        timestamp: _clock().toUtc(),
        messageCode: TripAlert.stopOverstayMessageCode,
        affectedItemId: item.itemId,
        plannedDeparture: item.plannedDeparture,
      ),
    );
  }

  Future<void> acknowledgeAlert(TripAlert alert) async {
    if (alert.isLocalOverstay) {
      final updated = state.alerts
          .map(
            (item) => item.id == alert.id
                ? item.copyWith(isRead: true, isDismissedFromBanner: true)
                : item,
          )
          .toList(growable: false);
      _emit(
        state.copyWith(
          alerts: updated,
          clearBannerAlert: state.activeBannerAlert?.id == alert.id,
        ),
      );
      return;
    }
    final repository = _alertRepository;
    final sessionId = state.session?.sessionId;
    final incidentId = int.tryParse(alert.id);
    if (repository == null || sessionId == null || incidentId == null) return;
    try {
      await repository.acknowledgeAlert(
        sessionId: sessionId,
        incidentId: incidentId,
      );
      final updated = state.alerts
          .map(
            (item) => item.id == alert.id ? item.copyWith(isRead: true) : item,
          )
          .toList(growable: false);
      _emit(
        state.copyWith(
          alerts: updated,
          clearBannerAlert: state.activeBannerAlert?.id == alert.id,
        ),
      );
    } on Failure catch (failure) {
      _emit(
        state.copyWith(feedback: _feedback(failure.message, isError: true)),
      );
    }
  }

  void dismissWeatherAdvisory() {
    final advisory = state.activeWeatherAdvisory;
    if (advisory == null) return;
    _weatherAdvisoryStore.dismiss(advisory.advisoryKey);
    _emit(state.copyWith(clearWeatherAdvisory: true));
  }

  Future<void> _reportDeviation(int targetItemId) async {
    final repository = _alertRepository;
    final sessionId = state.session?.sessionId;
    if (repository == null || sessionId == null) return;
    final eventId = const Uuid().v4();
    final observedAtUtc = _clock().toUtc();
    var transportAttempts = 0;
    try {
      late TripAlert alert;
      while (true) {
        try {
          alert = await repository.reportDeviation(
            sessionId: sessionId,
            eventId: eventId,
            observedAtUtc: observedAtUtc,
            targetItemId: targetItemId,
          );
          break;
        } on NetworkFailure {
          if (++transportAttempts >= 2) rethrow;
        }
      }
      if (!state.alerts.any((item) => item.id == alert.id)) addAlert(alert);
    } on RateLimitFailure {
      // Backend cooldown is authoritative. Do not retry this transition.
    } on Failure {
      // A future on-route -> off-route transition creates a fresh event.
    }
  }

  /// Dismisses banner alert. The alert REMAINS in alerts history.
  void dismissBannerAlert(String alertId) {
    final updatedAlerts = state.alerts.map((a) {
      if (a.id == alertId) {
        return a.copyWith(isDismissedFromBanner: true);
      }
      return a;
    }).toList();

    emit(state.copyWith(alerts: updatedAlerts, clearBannerAlert: true));
  }

  /// Adds an alert to the active feed and surfaces it in the banner if appropriate.
  void addAlert(TripAlert alert) {
    if (state.isTerminal) return;
    final updatedAlerts = [alert, ...state.alerts];
    emit(state.copyWith(alerts: updatedAlerts, activeBannerAlert: alert));
  }

  // ───────────────────────── UC-15 re-routing ───────────────────────── //

  /// SRS MSG42 / MSG43 / MSG44.
  static const rerouteAcceptedMessage =
      'Lịch trình của bạn đã được cập nhật. Tiếp tục dẫn đường theo lộ trình mới.';
  static const rerouteDeclinedMessage =
      'Đã từ chối đề xuất. Tiếp tục theo lộ trình hiện tại.';
  static const rerouteUnavailableMessage =
      'Hiện không có đề xuất đổi lộ trình nào khả dụng.';

  /// Loads the proposal attached to [alert] and opens the comparison sheet.
  /// Only a proposal the Traveler can still answer is shown (BR-33); anything
  /// else is MSG44. Nothing is invented when the Backend has none.
  Future<void> openRerouteProposal(TripAlert alert) async {
    final repository = _reroutingRepository;
    final session = state.session;
    final proposalId = alert.reroutingProposalId;
    if (repository == null ||
        session == null ||
        proposalId == null ||
        state.isTerminal ||
        state.isSubmitting) {
      return;
    }
    final current = state.activeRerouteProposal;
    if (current != null &&
        current.proposalId == proposalId &&
        current.isActionableAt(_clock())) {
      _emit(state.copyWith(isRerouteSheetVisible: true));
      return;
    }
    if (!state.isOnline) {
      _failOffline(() => openRerouteProposal(alert));
      return;
    }
    _retryAction = null;
    _emit(state.copyWith(isSubmitting: true));
    try {
      final proposal = await repository.getProposal(
        sessionId: session.sessionId,
        proposalId: proposalId,
      );
      if (isClosed) return;
      if (state.isTerminal || !proposal.isActionableAt(_clock())) {
        _dropRerouteProposal(rerouteUnavailableMessage);
        return;
      }
      _watchRerouteExpiry(proposal);
      _emit(
        state.copyWith(
          isSubmitting: false,
          activeRerouteProposal: proposal,
          isRerouteSheetVisible: true,
        ),
      );
    } on ReroutingFailure catch (failure) {
      _dropRerouteProposal(failure.message);
    } on Failure catch (failure) {
      _failRerouteRequest(failure, () => openRerouteProposal(alert));
    }
  }

  /// Closes the proposal sheet without a decision.
  void closeRerouteProposalSheet() {
    if (!state.isRerouteSheetVisible) return;
    _emit(state.copyWith(isRerouteSheetVisible: false));
  }

  /// The Traveler accepts: the Backend stores a new itinerary version and
  /// returns the session now running on it (BR-26, BR-27).
  Future<void> acceptRerouteProposal() async {
    final repository = _reroutingRepository;
    final proposal = state.activeRerouteProposal;
    final session = state.session;
    if (repository == null ||
        proposal == null ||
        session == null ||
        proposal.status != RerouteStatus.pending ||
        state.isTerminal ||
        state.isSubmitting) {
      return;
    }
    _emit(state.copyWith(isRerouteSheetVisible: false));
    if (proposal.isExpiredAt(_clock())) {
      expireRerouteProposal();
      return;
    }
    if (!state.isOnline) {
      _failOffline(acceptRerouteProposal);
      return;
    }
    _retryAction = null;
    _emit(state.copyWith(isSubmitting: true));
    try {
      final updated = await repository.acceptProposal(
        sessionId: session.sessionId,
        proposalId: proposal.proposalId,
      );
      if (isClosed) return;
      _cancelRerouteExpiry();
      _arrivalDetector.reset();
      _routeTracker = null;
      _routeTargetItemId = null;
      _lastRouteRequestAt = null;
      _lastRouteRequestTargetId = null;
      _offRouteFixes = 0;
      // The accepted plan has new stops: drop the old target and guidance so
      // the Backend's suggestion for the new session is used.
      _emit(
        state.copyWith(
          activeRerouteProposal: proposal.copyWith(
            status: RerouteStatus.accepted,
            decidedAt: _clock().toUtc(),
          ),
          clearTarget: true,
          clearRoute: true,
          clearManeuver: true,
          clearDistance: true,
          clearRemainingDuration: true,
        ),
      );
      _applySession(updated, feedback: rerouteAcceptedMessage);
      unawaited(refreshAlerts());
    } on ReroutingFailure catch (failure) {
      _dropRerouteProposal(failure.message);
      unawaited(_refreshAfterClosedProposal(session.sessionId));
    } on Failure catch (failure) {
      _failRerouteRequest(failure, acceptRerouteProposal);
    }
  }

  /// The Traveler keeps the current route; the itinerary is untouched.
  Future<void> declineRerouteProposal() async {
    final repository = _reroutingRepository;
    final proposal = state.activeRerouteProposal;
    final session = state.session;
    if (repository == null ||
        proposal == null ||
        session == null ||
        proposal.status != RerouteStatus.pending ||
        state.isTerminal ||
        state.isSubmitting) {
      return;
    }
    _emit(state.copyWith(isRerouteSheetVisible: false));
    if (!state.isOnline) {
      _failOffline(declineRerouteProposal);
      return;
    }
    _retryAction = null;
    _emit(state.copyWith(isSubmitting: true));
    try {
      await repository.rejectProposal(
        sessionId: session.sessionId,
        proposalId: proposal.proposalId,
      );
      if (isClosed) return;
      _cancelRerouteExpiry();
      _emit(
        state.copyWith(
          isSubmitting: false,
          activeRerouteProposal: proposal.copyWith(
            status: RerouteStatus.declined,
            decidedAt: _clock().toUtc(),
          ),
          feedback: _feedback(rerouteDeclinedMessage),
        ),
      );
      unawaited(refreshAlerts());
    } on ReroutingFailure catch (failure) {
      _dropRerouteProposal(failure.message);
      unawaited(_refreshAfterClosedProposal(session.sessionId));
    } on Failure catch (failure) {
      _failRerouteRequest(failure, declineRerouteProposal);
    }
  }

  /// The answer window ended: the proposal closes as expired and the current
  /// itinerary stays in force (SRS 3.3.6, 6.a1).
  void expireRerouteProposal() {
    final proposal = state.activeRerouteProposal;
    if (state.isTerminal ||
        proposal == null ||
        proposal.status != RerouteStatus.pending) {
      return;
    }
    _cancelRerouteExpiry();
    _emit(
      state.copyWith(
        activeRerouteProposal: proposal.copyWith(status: RerouteStatus.expired),
        isRerouteSheetVisible: false,
        feedback: _feedback(rerouteUnavailableMessage, isError: true),
      ),
    );
    // The Backend hides an expired proposal from the alert list; reading it
    // again removes the stale Review button.
    unawaited(refreshAlerts());
  }

  void _watchRerouteExpiry(RerouteProposal proposal) {
    _rerouteExpiryTimer?.cancel();
    _rerouteExpiryTimer = Timer(proposal.expiresAt.difference(_clock()), () {
      if (!isClosed &&
          state.activeRerouteProposal?.proposalId == proposal.proposalId) {
        expireRerouteProposal();
      }
    });
  }

  void _cancelRerouteExpiry() {
    _rerouteExpiryTimer?.cancel();
    _rerouteExpiryTimer = null;
  }

  /// The proposal is gone or closed: forget it and say so (MSG44). The alerts
  /// are read again because the Backend no longer offers this proposal, so the
  /// stale Review button goes away.
  void _dropRerouteProposal(String message) {
    _cancelRerouteExpiry();
    _emit(
      state.copyWith(
        isSubmitting: false,
        clearRerouteProposal: true,
        isRerouteSheetVisible: false,
        feedback: _feedback(message, isError: true),
      ),
    );
    unawaited(refreshAlerts());
  }

  /// A closed proposal may mean another device already answered it, so the
  /// session is read again too.
  Future<void> _refreshAfterClosedProposal(int sessionId) async {
    final refreshed = await _tryRefresh(sessionId);
    if (refreshed != null && !isClosed && !state.isTerminal) {
      _applySession(refreshed, preferredTargetId: state.targetItemId);
    }
  }

  void _failRerouteRequest(Failure failure, Future<void> Function() retry) {
    _retryAction = retry;
    _emit(
      state.copyWith(
        isSubmitting: false,
        feedback: _feedback(failure.message, isError: true, canRetry: true),
      ),
    );
  }

  void _failOffline(Future<void> Function() retry) {
    _retryAction = retry;
    _emit(
      state.copyWith(
        feedback: _feedback(offlineMessage, isError: true, canRetry: true),
      ),
    );
  }

  // =========================================================================
  // DEMO_ONLY SIMULATION CONTROLS
  // Clearly isolated from production actions for visual review & testing
  // =========================================================================

  /// DEMO_ONLY: Simulates GPS arrival detection at the current target, which
  /// raises the same confirmation prompt as a real detection.
  void demoSimulateArrivalAtNextStop() {
    if (!state.isDemoMode || state.isTerminal) return;
    final itemId =
        state.targetItemId ??
        (state.session?.reachableItems.firstOrNull?.itemId);
    if (itemId == null || state.arrivalPromptItemId != null) return;
    _promptArrival(itemId);
  }

  /// DEMO_ONLY: Toggles GPS acquiring state.
  void demoSimulateGpsAcquiring() {
    if (!state.isDemoMode || state.isTerminal) return;
    emit(state.copyWith(status: ActiveTripStatus.navigationAcquiringPosition));
  }

  /// DEMO_ONLY: Simulates GPS unavailable state.
  void demoSimulateGpsLost() {
    if (!state.isDemoMode || state.isTerminal) return;
    emit(
      state.copyWith(status: ActiveTripStatus.navigationPositionUnavailable),
    );
  }

  /// DEMO_ONLY: Simulates permission denied state.
  void demoSimulatePermissionDenied() {
    if (!state.isDemoMode || state.isTerminal) return;
    emit(state.copyWith(status: ActiveTripStatus.navigationPermissionDenied));
  }
}
