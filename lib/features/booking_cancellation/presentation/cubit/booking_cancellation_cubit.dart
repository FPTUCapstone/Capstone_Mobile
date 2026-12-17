import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/entities/booking_cancellation_failure.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/usecases/cancel_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/usecases/get_booking_cancellation_preview_use_case.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/presentation/cubit/booking_cancellation_state.dart';
import 'package:uuid/uuid.dart';

/// UC-41 cancellation sheet state. An Idempotency-Key belongs to one cancellation intent: a
/// retried submit after a transient failure replays the same key, while choosing another mode
/// or another set of travellers (BR-158) is a different request and gets a fresh key.
final class BookingCancellationCubit extends Cubit<BookingCancellationState> {
  BookingCancellationCubit({
    required int bookingId,
    required GetBookingCancellationPreviewUseCase getPreview,
    required CancelBookingUseCase cancel,
  }) : _bookingId = bookingId,
       _getPreview = getPreview,
       _cancel = cancel,
       _idempotencyKey = const Uuid().v4(),
       super(const BookingCancellationState());

  final int _bookingId;
  final GetBookingCancellationPreviewUseCase _getPreview;
  final CancelBookingUseCase _cancel;
  String _idempotencyKey;
  int _partialRequest = 0;

  Future<void> load() async {
    emit(
      state.copyWith(
        phase: BookingCancellationPhase.loading,
        clearFailure: true,
      ),
    );
    try {
      final preview = await _getPreview(_bookingId);
      if (!isClosed) {
        emit(
          state.copyWith(
            phase: BookingCancellationPhase.ready,
            preview: preview,
          ),
        );
      }
    } on BookingCancellationFailure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            phase: BookingCancellationPhase.failure,
            failure: failure.kind,
          ),
        );
      }
    }
  }

  void toggleConfirmed(bool value) => emit(state.copyWith(confirmed: value));

  void setMode(BookingCancellationMode mode) {
    if (mode == state.mode) return;
    if (mode == BookingCancellationMode.partial && !state.canChoosePartial) {
      return;
    }
    _idempotencyKey = const Uuid().v4();
    emit(
      state.copyWith(
        mode: mode,
        confirmed: false,
        clearFailure: true,
        phase: BookingCancellationPhase.ready,
      ),
    );
    if (mode == BookingCancellationMode.partial) _refreshPartialPreview();
  }

  void toggleParticipant(int participantId) {
    final selected = [...state.selectedParticipantIds];
    selected.contains(participantId)
        ? selected.remove(participantId)
        : selected.add(participantId);
    selected.sort();
    _idempotencyKey = const Uuid().v4();
    emit(
      state.copyWith(
        selectedParticipantIds: selected,
        confirmed: false,
        clearFailure: true,
        phase: BookingCancellationPhase.ready,
        clearPartialPreview: true,
      ),
    );
    _refreshPartialPreview();
  }

  /// Fetches the preview for the current selection; a stale answer is dropped.
  Future<void> _refreshPartialPreview() async {
    if (!state.isPartial || !state.selectionValid) {
      emit(
        state.copyWith(clearPartialPreview: true, partialPreviewLoading: false),
      );
      return;
    }
    final request = ++_partialRequest;
    final selection = state.selectedParticipantIds;
    emit(state.copyWith(partialPreviewLoading: true));
    try {
      final preview = await _getPreview(_bookingId, participantIds: selection);
      if (isClosed || request != _partialRequest) return;
      emit(
        state.copyWith(partialPreview: preview, partialPreviewLoading: false),
      );
    } on BookingCancellationFailure catch (failure) {
      if (isClosed || request != _partialRequest) return;
      emit(
        state.copyWith(
          partialPreviewLoading: false,
          phase: BookingCancellationPhase.failure,
          failure: failure.kind,
        ),
      );
    }
  }

  Future<void> submit({String? reasonCategory, String? reasonDetail}) async {
    if (!state.canSubmit) return;
    emit(
      state.copyWith(
        phase: BookingCancellationPhase.submitting,
        clearFailure: true,
      ),
    );
    try {
      await _cancel(
        _bookingId,
        reasonCategory: reasonCategory,
        reasonDetail: reasonDetail,
        confirmed: state.confirmed,
        idempotencyKey: _idempotencyKey,
        participantIds: state.isPartial ? state.selectedParticipantIds : null,
      );
      if (!isClosed) {
        emit(state.copyWith(phase: BookingCancellationPhase.success));
      }
    } on BookingCancellationFailure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            phase: BookingCancellationPhase.failure,
            failure: failure.kind,
          ),
        );
      }
    }
  }
}
