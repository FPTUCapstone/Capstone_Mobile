import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/entities/booking_participants.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/repositories/booking_participants_repository.dart';

enum BookingParticipantsPhase { loading, ready, saving, failure }

final class BookingParticipantsState extends Equatable {
  const BookingParticipantsState({
    this.phase = BookingParticipantsPhase.loading,
    this.data,
    this.failure,
    this.savedParticipantId,
  });

  final BookingParticipantsPhase phase;
  final BookingParticipants? data;
  final BookingParticipantsFailureKind? failure;

  /// Set after a successful save, so the sheet can confirm it.
  final int? savedParticipantId;

  BookingParticipantsState copyWith({
    BookingParticipantsPhase? phase,
    BookingParticipants? data,
    BookingParticipantsFailureKind? failure,
    bool clearFailure = false,
    int? savedParticipantId,
    bool clearSaved = false,
  }) => BookingParticipantsState(
    phase: phase ?? this.phase,
    data: data ?? this.data,
    failure: clearFailure ? null : (failure ?? this.failure),
    savedParticipantId: clearSaved
        ? null
        : (savedParticipantId ?? this.savedParticipantId),
  );

  @override
  List<Object?> get props => [phase, data, failure, savedParticipantId];
}

/// Lets the Traveler review and correct passenger details before departure.
final class BookingParticipantsCubit extends Cubit<BookingParticipantsState> {
  BookingParticipantsCubit({
    required int bookingId,
    required BookingParticipantsRepository repository,
  }) : _bookingId = bookingId,
       _repository = repository,
       super(const BookingParticipantsState());

  final int _bookingId;
  final BookingParticipantsRepository _repository;

  Future<void> load() async {
    emit(
      state.copyWith(
        phase: BookingParticipantsPhase.loading,
        clearFailure: true,
        clearSaved: true,
      ),
    );
    try {
      final data = await _repository.getParticipants(_bookingId);
      if (!isClosed) {
        emit(state.copyWith(phase: BookingParticipantsPhase.ready, data: data));
      }
    } on BookingParticipantsFailure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            phase: BookingParticipantsPhase.failure,
            failure: failure.kind,
          ),
        );
      }
    }
  }

  /// Returns true when the server accepted the correction.
  Future<bool> save(int participantId, BookingParticipantUpdate update) async {
    final data = state.data;
    if (data == null || !data.canEdit) return false;
    emit(
      state.copyWith(
        phase: BookingParticipantsPhase.saving,
        clearFailure: true,
        clearSaved: true,
      ),
    );
    try {
      final saved = await _repository.updateParticipant(
        _bookingId,
        participantId,
        update,
      );
      final masked = update.idDocumentNumber == null
          ? null
          : _mask(update.idDocumentNumber!);
      if (!isClosed) {
        emit(
          state.copyWith(
            phase: BookingParticipantsPhase.ready,
            data: data.withParticipant(
              saved.copyWith(idDocumentNumberMasked: masked),
            ),
            savedParticipantId: participantId,
          ),
        );
      }
      return true;
    } on BookingParticipantsFailure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            phase: BookingParticipantsPhase.ready,
            failure: failure.kind,
          ),
        );
      }
      return false;
    }
  }

  static String _mask(String value) {
    final text = value.trim();
    if (text.length <= 4) return '•' * text.length;
    return '${'•' * (text.length - 4)}${text.substring(text.length - 4)}';
  }
}
