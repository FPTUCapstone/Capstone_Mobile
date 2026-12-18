import 'package:equatable/equatable.dart';

/// Why a UC-41 request failed; each kind maps to one reviewed message.
enum BookingCancellationFailureKind {
  signIn,
  forbidden,
  notFound,
  invalidState,
  reasonRequired,
  confirmationRequired,
  paymentNotRefundable,
  windowClosed,
  idempotencyMismatch,

  /// BR-158: only a fully paid booking can drop some travellers.
  partialUnavailable,

  /// A selected traveller is no longer on the booking (or was already checked in).
  partialParticipantInvalid,

  /// Every remaining traveller was selected; a full cancellation is required instead.
  partialCoversAll,

  /// Children and infants would be left without an adult.
  partialLeavesNoAdult,
  system,
}

/// A UC-41 failure. The core `Failure` hierarchy is sealed, so the feature keeps its own type
/// (same reasoning as `ETicketFailure`).
final class BookingCancellationFailure extends Equatable implements Exception {
  const BookingCancellationFailure(this.kind);

  final BookingCancellationFailureKind kind;

  @override
  List<Object?> get props => [kind];
}
