import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/entities/booking_cancellation_failure.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/entities/booking_cancellation_preview.dart';

enum BookingCancellationPhase { loading, ready, submitting, success, failure }

/// Whole booking, or only some travellers of a group booking (BR-158).
enum BookingCancellationMode { full, partial }

const _confirmationRequiredCode = 'booking.cancellation.confirmation_required';

final class BookingCancellationState extends Equatable {
  const BookingCancellationState({
    this.phase = BookingCancellationPhase.loading,
    this.preview,
    this.confirmed = false,
    this.failure,
    this.mode = BookingCancellationMode.full,
    this.selectedParticipantIds = const [],
    this.partialPreview,
    this.partialPreviewLoading = false,
  });

  final BookingCancellationPhase phase;

  /// Full-booking preview; also carries the participant list.
  final BookingCancellationPreview? preview;

  /// Ticked by the Traveler when [needsConfirmation] is true.
  final bool confirmed;
  final BookingCancellationFailureKind? failure;
  final BookingCancellationMode mode;
  final List<int> selectedParticipantIds;

  /// Preview for the current [selectedParticipantIds]; null while loading or invalid.
  final BookingCancellationPreview? partialPreview;
  final bool partialPreviewLoading;

  bool get isPartial => mode == BookingCancellationMode.partial;

  bool get canChoosePartial =>
      (preview?.partialCancellationAvailable ?? false) &&
      (preview?.activeParticipants.length ?? 0) > 1;

  bool get selectionCoversAll =>
      selectedParticipantIds.isNotEmpty &&
      selectedParticipantIds.length >=
          (preview?.activeParticipants.length ?? 0);

  bool get selectionValid =>
      selectedParticipantIds.isNotEmpty && !selectionCoversAll;

  /// The preview the refund amount and confirmation refer to.
  BookingCancellationPreview? get effectivePreview =>
      isPartial ? partialPreview : preview;

  bool get needsConfirmation =>
      effectivePreview?.blockingReasonCode == _confirmationRequiredCode;

  bool get canSubmit =>
      phase != BookingCancellationPhase.submitting &&
      (!isPartial || (selectionValid && !partialPreviewLoading)) &&
      (effectivePreview?.canCancel ?? false) &&
      (!needsConfirmation || confirmed);

  BookingCancellationState copyWith({
    BookingCancellationPhase? phase,
    BookingCancellationPreview? preview,
    bool? confirmed,
    BookingCancellationFailureKind? failure,
    bool clearFailure = false,
    BookingCancellationMode? mode,
    List<int>? selectedParticipantIds,
    BookingCancellationPreview? partialPreview,
    bool clearPartialPreview = false,
    bool? partialPreviewLoading,
  }) => BookingCancellationState(
    phase: phase ?? this.phase,
    preview: preview ?? this.preview,
    confirmed: confirmed ?? this.confirmed,
    failure: clearFailure ? null : (failure ?? this.failure),
    mode: mode ?? this.mode,
    selectedParticipantIds:
        selectedParticipantIds ?? this.selectedParticipantIds,
    partialPreview: clearPartialPreview
        ? null
        : (partialPreview ?? this.partialPreview),
    partialPreviewLoading: partialPreviewLoading ?? this.partialPreviewLoading,
  );

  @override
  List<Object?> get props => [
    phase,
    preview,
    confirmed,
    failure,
    mode,
    selectedParticipantIds,
    partialPreview,
    partialPreviewLoading,
  ];
}
