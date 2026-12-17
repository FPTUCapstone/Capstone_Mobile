import 'package:equatable/equatable.dart';

/// One traveller on the booking, as listed by the cancellation preview (BR-158).
final class BookingCancellationParticipant extends Equatable {
  const BookingCancellationParticipant({
    required this.participantId,
    required this.fullName,
    required this.participantType,
    required this.isCancelled,
    required this.paidShare,
  });

  final int participantId;
  final String fullName;

  /// `Adult`, `Child` or `Infant`.
  final String participantType;
  final bool isCancelled;

  /// The part of the booking's paid amount that belongs to this traveller.
  final double paidShare;

  @override
  List<Object?> get props => [
    participantId,
    fullName,
    participantType,
    isCancelled,
    paidShare,
  ];
}

/// UC-41 preview shown before the Traveler confirms a cancellation
/// (`GET /api/v1/bookings/{bookingId}/cancellation-preview`).
final class BookingCancellationPreview extends Equatable {
  const BookingCancellationPreview({
    required this.bookingId,
    required this.tourTitle,
    required this.bookingStatus,
    required this.paymentStatus,
    required this.totalAmount,
    required this.canCancel,
    required this.estimatedRefundAmount,
    required this.refundStatus,
    this.blockingReasonCode,
    this.blockingReason,
    this.participants = const [],
    this.partialCancellationAvailable = false,
    this.partialUnavailableReason,
    this.scope = 'Full',
    this.refundBaseAmount,
    this.refundPercent,
  });

  final int bookingId;
  final String tourTitle;
  final String bookingStatus;
  final String paymentStatus;
  final double totalAmount;
  final bool canCancel;

  /// Present (even when [canCancel] is true) for `booking.cancellation.confirmation_required`:
  /// a 0% refund that still requires the Traveler to tick a confirmation before submitting.
  final String? blockingReasonCode;
  final String? blockingReason;
  final double estimatedRefundAmount;
  final String refundStatus;

  /// BR-158: every traveller ever on the booking (cancelled ones are flagged).
  final List<BookingCancellationParticipant> participants;
  final bool partialCancellationAvailable;
  final String? partialUnavailableReason;

  /// `Full` or `Partial`: what [estimatedRefundAmount] describes.
  final String scope;

  /// Paid amount the refund percentage is applied to.
  final double? refundBaseAmount;
  final double? refundPercent;

  List<BookingCancellationParticipant> get activeParticipants =>
      participants.where((participant) => !participant.isCancelled).toList();

  @override
  List<Object?> get props => [
    bookingId,
    tourTitle,
    bookingStatus,
    paymentStatus,
    totalAmount,
    canCancel,
    blockingReasonCode,
    blockingReason,
    estimatedRefundAmount,
    refundStatus,
    participants,
    partialCancellationAvailable,
    partialUnavailableReason,
    scope,
    refundBaseAmount,
    refundPercent,
  ];
}
