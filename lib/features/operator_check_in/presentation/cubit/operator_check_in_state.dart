import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/entities/operator_check_in_models.dart';

sealed class OperatorCheckInState extends Equatable {
  const OperatorCheckInState();

  @override
  List<Object?> get props => [];
}

final class OperatorCheckInInitial extends OperatorCheckInState {
  const OperatorCheckInInitial();
}

final class OperatorCheckInLoading extends OperatorCheckInState {
  const OperatorCheckInLoading();
}

final class OperatorCheckInLoaded extends OperatorCheckInState {
  const OperatorCheckInLoaded({
    required this.departures,
    this.selectedDeparture,
    this.progress,
    this.recentScans = const [],
    this.isSubmittingScan = false,
    this.isRefreshing = false,
    this.scanArmed = true,
    this.scanSession = 0,
    this.isManualEntryActive = false,
    this.lastResult,
    this.lastFailure,
    this.cameraPermissionGranted = true,
    this.activeChecklist,
    this.checklistActionFailure,
  });

  final List<OperatorDepartureSummary> departures;
  final OperatorDepartureSummary? selectedDeparture;
  final DepartureProgress? progress;
  final List<CheckInScanItem> recentScans;
  final bool isSubmittingScan;
  final bool isRefreshing;
  final bool scanArmed;
  final int scanSession;
  final bool isManualEntryActive;
  final CheckInResult? lastResult;
  final CheckInFailure? lastFailure;
  final bool cameraPermissionGranted;
  final List<BookingParticipantPresence>? activeChecklist;
  final CheckInFailure? checklistActionFailure;

  OperatorCheckInLoaded copyWith({
    List<OperatorDepartureSummary>? departures,
    OperatorDepartureSummary? selectedDeparture,
    DepartureProgress? progress,
    bool clearDeparture = false,
    List<CheckInScanItem>? recentScans,
    bool? isSubmittingScan,
    bool? isRefreshing,
    bool? scanArmed,
    int? scanSession,
    bool? isManualEntryActive,
    CheckInResult? lastResult,
    bool clearLastResult = false,
    CheckInFailure? lastFailure,
    bool clearLastFailure = false,
    bool? cameraPermissionGranted,
    List<BookingParticipantPresence>? activeChecklist,
    bool clearActiveChecklist = false,
    CheckInFailure? checklistActionFailure,
    bool clearChecklistActionFailure = false,
  }) {
    return OperatorCheckInLoaded(
      departures: departures ?? this.departures,
      selectedDeparture: clearDeparture
          ? null
          : selectedDeparture ?? this.selectedDeparture,
      progress: clearDeparture ? null : progress ?? this.progress,
      recentScans: recentScans ?? this.recentScans,
      isSubmittingScan: isSubmittingScan ?? this.isSubmittingScan,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      scanArmed: scanArmed ?? this.scanArmed,
      scanSession: scanSession ?? this.scanSession,
      isManualEntryActive: isManualEntryActive ?? this.isManualEntryActive,
      lastResult: clearLastResult ? null : (lastResult ?? this.lastResult),
      lastFailure: clearLastFailure ? null : (lastFailure ?? this.lastFailure),
      cameraPermissionGranted:
          cameraPermissionGranted ?? this.cameraPermissionGranted,
      activeChecklist: clearActiveChecklist
          ? null
          : (activeChecklist ?? this.activeChecklist),
      checklistActionFailure: clearChecklistActionFailure
          ? null
          : (checklistActionFailure ?? this.checklistActionFailure),
    );
  }

  @override
  List<Object?> get props => [
    departures,
    selectedDeparture,
    progress,
    recentScans,
    isSubmittingScan,
    isRefreshing,
    scanArmed,
    scanSession,
    isManualEntryActive,
    lastResult,
    lastFailure,
    cameraPermissionGranted,
    activeChecklist,
    checklistActionFailure,
  ];
}

final class OperatorCheckInError extends OperatorCheckInState {
  const OperatorCheckInError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
