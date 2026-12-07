import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/entities/operator_check_in_models.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/usecases/operator_check_in_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_check_in/presentation/cubit/operator_check_in_state.dart';

class OperatorCheckInCubit extends Cubit<OperatorCheckInState> {
  OperatorCheckInCubit({
    required this.getTodayDepartures,
    required this.getDepartureProgress,
    required this.scanCheckIn,
    required this.markParticipantPresence,
    required this.getParticipantChecklist,
  }) : super(const OperatorCheckInInitial());

  final GetOperatorTodayDeparturesUseCase getTodayDepartures;
  final GetDepartureProgressUseCase getDepartureProgress;
  final ScanCheckInUseCase scanCheckIn;
  final MarkParticipantPresenceUseCase markParticipantPresence;
  final GetParticipantChecklistUseCase getParticipantChecklist;
  int _requestGeneration = 0;
  bool _scanInFlight = false;
  bool _checklistActionInFlight = false;
  static const int _maxRecentScans = 20;

  Future<void> loadInitial({int? preselectedScheduleId}) async {
    // Keep the selected departure and its eventual scan feedback together.
    if (isClosed || _scanInFlight) return;
    final previous = state is OperatorCheckInLoaded
        ? state as OperatorCheckInLoaded
        : null;
    if (previous?.isManualEntryActive ?? false) return;
    final generation = ++_requestGeneration;
    if (previous == null) {
      emit(const OperatorCheckInLoading());
    } else {
      emit(previous.copyWith(isRefreshing: true));
    }
    try {
      final departures = await getTodayDepartures();
      if (!_isCurrent(generation)) return;
      final previousSelection = previous?.selectedDeparture;
      final selectionUnavailable =
          previous != null &&
          (previousSelection == null ||
              !departures.any(
                (d) => d.scheduleId == previousSelection.scheduleId,
              ));
      final selectedId = preselectedScheduleId ?? previousSelection?.scheduleId;
      final candidates = departures.where((d) => d.scheduleId == selectedId);
      final selected = selectionUnavailable
          ? null
          : candidates.firstOrNull ??
                (previous == null ? departures.firstOrNull : previousSelection);
      if (selected == null) {
        final latest = state;
        emit(
          latest is OperatorCheckInLoaded
              ? latest.copyWith(
                  departures: departures,
                  clearDeparture: true,
                  isRefreshing: false,
                  scanArmed: false,
                )
              : OperatorCheckInLoaded(departures: departures, scanArmed: false),
        );
        return;
      }

      final switchesDeparture =
          previousSelection != null &&
          previousSelection.scheduleId != selected.scheduleId;
      var progress = _snapshot(selected);
      try {
        final fetched = await getDepartureProgress(selected.scheduleId);
        if (fetched.scheduleId == selected.scheduleId) progress = fetched;
      } catch (_) {
        // The departure list already supplied a matching progress snapshot.
      }
      if (!_isCurrent(generation)) return;

      final latest = state;
      final retained = latest is OperatorCheckInLoaded ? latest : previous;
      emit(
        retained?.copyWith(
              departures: departures,
              selectedDeparture: selected,
              progress: progress,
              isRefreshing: false,
              clearLastResult: switchesDeparture,
              clearLastFailure: switchesDeparture,
              clearActiveChecklist: switchesDeparture,
              scanArmed: switchesDeparture ? true : retained.scanArmed,
              scanSession: retained.scanSession + (switchesDeparture ? 1 : 0),
            ) ??
            OperatorCheckInLoaded(
              departures: departures,
              selectedDeparture: selected,
              progress: progress,
            ),
      );
    } catch (e) {
      if (!_isCurrent(generation)) return;
      if (previous != null) return; // Keep held feedback on a refresh failure.
      emit(
        OperatorCheckInError(
          e is CheckInFailure
              ? (e.message ?? 'Không thể tải danh sách chuyến khởi hành')
              : 'Không thể tải danh sách chuyến khởi hành: $e',
        ),
      );
    } finally {
      if (_isCurrent(generation)) {
        final latest = state;
        if (latest is OperatorCheckInLoaded && latest.isRefreshing) {
          emit(latest.copyWith(isRefreshing: false));
        }
      }
    }
  }

  Future<void> selectDeparture(int scheduleId) async {
    if (isClosed || _scanInFlight) return;
    final current = state;
    if (current is! OperatorCheckInLoaded ||
        current.isManualEntryActive ||
        current.isRefreshing) {
      return;
    }
    if (current.selectedDeparture?.scheduleId == scheduleId) return;
    if (!current.departures.any((d) => d.scheduleId == scheduleId)) return;

    final selected = current.departures.firstWhere(
      (d) => d.scheduleId == scheduleId,
      orElse: () => current.departures.first,
    );
    final generation = ++_requestGeneration;

    emit(
      current.copyWith(
        selectedDeparture: selected,
        progress: _snapshot(selected),
        clearLastResult: true,
        clearLastFailure: true,
        clearActiveChecklist: true,
        scanArmed: true,
        scanSession: current.scanSession + 1,
      ),
    );

    try {
      final progress = await getDepartureProgress(scheduleId);
      if (!_isCurrent(generation) || progress.scheduleId != scheduleId) return;
      final latest = state;
      if (latest is OperatorCheckInLoaded &&
          latest.selectedDeparture?.scheduleId == scheduleId) {
        final syncedDepartures = _syncDepartures(latest.departures, progress);
        final syncedSelected = _syncDeparture(
          latest.selectedDeparture!,
          progress,
        );
        emit(
          latest.copyWith(
            departures: syncedDepartures,
            selectedDeparture: syncedSelected,
            progress: progress,
          ),
        );
      }
    } catch (_) {
      // Keep the newly selected departure's own snapshot on a read failure.
    }
  }

  Future<void> submitScan({
    String? qrContent,
    String? bookingCode,
    double? latitude,
    double? longitude,
  }) async {
    if (isClosed || _scanInFlight) return;
    final current = state;
    if (current is! OperatorCheckInLoaded) return;
    if (current.isSubmittingScan || current.isRefreshing) return;
    if (qrContent != null &&
        (!current.scanArmed || current.isManualEntryActive)) {
      return;
    }

    final schedule = current.selectedDeparture;
    if (schedule == null) return;

    _scanInFlight = true;
    // A pending pre-scan read must not replace the returned updated counts.
    ++_requestGeneration;
    emit(current.copyWith(isSubmittingScan: true, scanArmed: false));

    try {
      final result = await scanCheckIn(
        scheduleId: schedule.scheduleId,
        qrContent: qrContent,
        bookingCode: bookingCode,
        latitude: latitude,
        longitude: longitude,
      );
      if (isClosed) return;
      if (result.departure.scheduleId != schedule.scheduleId) {
        throw const CheckInFailure(kind: CheckInFailureKind.system);
      }
      final latest = state;
      if (latest is! OperatorCheckInLoaded) return;

      final scanItem = CheckInScanItem(
        code: result.ticketCode,
        passengerName: result.passengerName,
        participantCount: result.participantCount,
        timestamp: result.checkedInAtUtc,
        status: CheckInScanStatus.valid,
      );

      final updatedScans = _prependRecentScan(scanItem, latest.recentScans);
      final syncedDepartures = _syncDepartures(
        latest.departures,
        result.departure,
      );
      final syncedSelected = latest.selectedDeparture != null
          ? _syncDeparture(latest.selectedDeparture!, result.departure)
          : null;

      emit(
        latest.copyWith(
          isSubmittingScan: false,
          lastResult: result,
          clearLastFailure: true,
          departures: syncedDepartures,
          selectedDeparture: syncedSelected,
          progress: result.departure,
          recentScans: updatedScans,
          activeChecklist: result.participants.isEmpty
              ? null
              : result.participants,
          clearActiveChecklist: result.participants.isEmpty,
          clearChecklistActionFailure: true,
        ),
      );
    } on CheckInFailure catch (failure) {
      if (isClosed) return;
      final latest = state;
      if (latest is! OperatorCheckInLoaded) return;
      final uncertain =
          failure.kind == CheckInFailureKind.network ||
          failure.kind == CheckInFailureKind.system;
      final scanStatus = failure.kind == CheckInFailureKind.alreadyUsed
          ? CheckInScanStatus.alreadyUsed
          : uncertain
          ? CheckInScanStatus.notConfirmed
          : CheckInScanStatus.rejected;

      final scanItem = CheckInScanItem(
        code: failure.ticketCode ?? bookingCode ?? 'Vé',
        passengerName: failure.passengerName ?? 'Hành khách',
        participantCount: 0,
        timestamp: DateTime.now(),
        status: scanStatus,
        reason: uncertain
            ? 'Chưa thể xác nhận điểm danh'
            : failure.message ?? _reasonFromKind(failure.kind),
      );

      final updatedScans = _prependRecentScan(scanItem, latest.recentScans);

      emit(
        latest.copyWith(
          isSubmittingScan: false,
          lastFailure: failure,
          clearLastResult: true,
          clearActiveChecklist: true,
          recentScans: updatedScans,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      final latest = state;
      if (latest is! OperatorCheckInLoaded) return;
      emit(
        latest.copyWith(
          isSubmittingScan: false,
          lastFailure: const CheckInFailure(kind: CheckInFailureKind.system),
          clearLastResult: true,
          clearActiveChecklist: true,
        ),
      );
    } finally {
      _scanInFlight = false;
    }
  }

  bool get canScanQr {
    final current = state;
    return !isClosed &&
        !_scanInFlight &&
        current is OperatorCheckInLoaded &&
        current.selectedDeparture != null &&
        current.scanArmed &&
        !current.isRefreshing &&
        !current.isManualEntryActive;
  }

  List<CheckInScanItem> _prependRecentScan(
    CheckInScanItem item,
    List<CheckInScanItem> history,
  ) => [item, ...history].take(_maxRecentScans).toList();

  void clearActiveBanner() {
    if (isClosed || _scanInFlight) return;
    final current = state;
    if (current is OperatorCheckInLoaded &&
        current.selectedDeparture != null &&
        !current.isManualEntryActive &&
        !current.isRefreshing) {
      emit(
        current.copyWith(
          clearLastResult: true,
          clearLastFailure: true,
          clearActiveChecklist: true,
          scanArmed: true,
          scanSession: current.scanSession + 1,
        ),
      );
    }
  }

  Future<void> toggleParticipantPresence(
    int bookingParticipantId,
    bool present,
  ) async {
    if (isClosed || _checklistActionInFlight) return;
    final current = state;
    if (current is! OperatorCheckInLoaded) return;
    if (current.activeChecklist == null) return;

    _checklistActionInFlight = true;
    emit(current.copyWith(clearChecklistActionFailure: true));
    try {
      final updated = await markParticipantPresence(
        bookingParticipantId: bookingParticipantId,
        present: present,
      );
      if (isClosed) return;
      final latest = state;
      if (latest is! OperatorCheckInLoaded) return;
      emit(latest.copyWith(activeChecklist: updated));
    } on CheckInFailure catch (failure) {
      if (isClosed) return;
      final latest = state;
      if (latest is! OperatorCheckInLoaded) return;
      emit(latest.copyWith(checklistActionFailure: failure));
    } catch (_) {
      if (isClosed) return;
      final latest = state;
      if (latest is! OperatorCheckInLoaded) return;
      emit(
        latest.copyWith(
          checklistActionFailure: const CheckInFailure(
            kind: CheckInFailureKind.system,
          ),
        ),
      );
    } finally {
      _checklistActionInFlight = false;
    }
  }

  bool beginManualEntry() {
    final current = state;
    if (isClosed ||
        _scanInFlight ||
        current is! OperatorCheckInLoaded ||
        current.isManualEntryActive ||
        current.isRefreshing ||
        current.selectedDeparture == null) {
      return false;
    }
    emit(current.copyWith(isManualEntryActive: true));
    return true;
  }

  void endManualEntry() {
    if (isClosed) return;
    final current = state;
    if (current is OperatorCheckInLoaded) {
      emit(current.copyWith(isManualEntryActive: false));
    }
  }

  void setCameraPermission(bool granted) {
    if (isClosed) return;
    final current = state;
    if (current is OperatorCheckInLoaded) {
      emit(current.copyWith(cameraPermissionGranted: granted));
    }
  }

  bool _isCurrent(int generation) =>
      !isClosed && generation == _requestGeneration;

  DepartureProgress _snapshot(OperatorDepartureSummary departure) =>
      DepartureProgress(
        scheduleId: departure.scheduleId,
        tourTitle: departure.tourTitle,
        startAtUtc: departure.startAtUtc,
        endAtUtc: departure.endAtUtc,
        meetingPoint: departure.meetingPoint,
        checkedInParticipants: departure.checkedInParticipants,
        totalEligibleParticipants: departure.totalEligibleParticipants,
        waitingParticipants: departure.waitingParticipants,
      );

  List<OperatorDepartureSummary> _syncDepartures(
    List<OperatorDepartureSummary> departures,
    DepartureProgress progress,
  ) => departures
      .map((departure) => _syncDeparture(departure, progress))
      .toList();

  OperatorDepartureSummary _syncDeparture(
    OperatorDepartureSummary departure,
    DepartureProgress progress,
  ) {
    if (departure.scheduleId != progress.scheduleId) return departure;
    return departure.copyWith(
      checkedInParticipants: progress.checkedInParticipants,
      totalEligibleParticipants: progress.totalEligibleParticipants,
      waitingParticipants: progress.waitingParticipants,
    );
  }

  String _reasonFromKind(CheckInFailureKind kind) => switch (kind) {
    CheckInFailureKind.alreadyUsed => 'Vé đã được điểm danh trước đó',
    CheckInFailureKind.departureNotToday => 'Không phải ngày khởi hành hôm nay',
    CheckInFailureKind.wrongSchedule => 'Sai chuyến khởi hành',
    CheckInFailureKind.bookingCancelled => 'Đơn đặt tour đã bị hủy',
    CheckInFailureKind.bookingNotConfirmed => 'Đơn đặt tour chưa thanh toán',
    CheckInFailureKind.invalidQr => 'Mã QR không hợp lệ',
    CheckInFailureKind.ticketNotFound => 'Không tìm thấy vé',
    _ => 'Điểm danh bị từ chối',
  };
}
