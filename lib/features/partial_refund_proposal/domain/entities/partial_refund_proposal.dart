import 'package:equatable/equatable.dart';

/// Matches Backend `PostTripComplaint.RejectionReasonMaxLength`.
const int partialRefundReasonMaxLength = 1000;

/// The complaint statuses of SRS entity #34 the Backend can return.
enum PartialRefundProposalStatus {
  awaitingOperatorResponse('AwaitingOperatorResponse'),
  awaitingTravelerResponse('AwaitingTravelerResponse'),
  awaitingOperatorReconsideration('AwaitingOperatorReconsideration'),
  approved('Approved'),
  rejected('Rejected'),
  declined('Declined'),
  expired('Expired'),
  awaitingStaffReview('AwaitingStaffReview'),
  awaitingStaffEvidence('AwaitingStaffEvidence');

  const PartialRefundProposalStatus(this.wireValue);
  final String wireValue;

  static PartialRefundProposalStatus? tryFromWire(String? value) {
    for (final status in values) {
      if (status.wireValue == value) return status;
    }
    return null;
  }
}

/// UC-75 Traveler decisions supported by the Backend:
/// - Round 1: `accept` or `counterOffer` (requires `reason` + `requestedAmount`).
/// - Round 2: `accept` or `decline` (requires `reason`; escalates to Staff).
enum PartialRefundDecision {
  accept('Accept'),
  counterOffer('CounterOffer'),
  decline('Decline');

  const PartialRefundDecision(this.wireValue);
  final String wireValue;
}

final class PartialRefundProposal extends Equatable {
  const PartialRefundProposal({
    required this.complaintId,
    required this.bookingId,
    required this.bookingCode,
    required this.proposedAmount,
    required this.responseDeadlineUtc,
    required this.status,
    required this.canRespond,
    this.proposalReason,
    this.round = 1,
    this.canCounterOffer = false,
    this.canDeclineFinally = false,
    this.refundableAmount = 0,
  });

  final int complaintId;
  final int bookingId;
  final String bookingCode;

  /// Whole VND.
  final int proposedAmount;
  final DateTime responseDeadlineUtc;
  final PartialRefundProposalStatus status;

  /// False once answered or past the 72-hour deadline (BR-153), even before the hourly job runs.
  final bool canRespond;
  final String? proposalReason;
  final int round;
  final bool canCounterOffer;
  final bool canDeclineFinally;

  /// Whole VND cap for Round 1 counter-offers.
  final int refundableAmount;

  PartialRefundProposal closedAs(PartialRefundProposalStatus newStatus) =>
      PartialRefundProposal(
        complaintId: complaintId,
        bookingId: bookingId,
        bookingCode: bookingCode,
        proposedAmount: proposedAmount,
        responseDeadlineUtc: responseDeadlineUtc,
        status: newStatus,
        canRespond: false,
        proposalReason: proposalReason,
        round: round,
        canCounterOffer: false,
        canDeclineFinally: false,
        refundableAmount: refundableAmount,
      );

  @override
  List<Object?> get props => [
    complaintId,
    bookingId,
    bookingCode,
    proposedAmount,
    responseDeadlineUtc,
    status,
    canRespond,
    proposalReason,
    round,
    canCounterOffer,
    canDeclineFinally,
    refundableAmount,
  ];
}

final class PartialRefundResponseResult extends Equatable {
  const PartialRefundResponseResult({
    required this.complaintId,
    required this.status,
    required this.respondedAtUtc,
    this.approvedAmount,
    this.counterOfferAmount,
  });

  final int complaintId;
  final PartialRefundProposalStatus status;

  /// Set only when the proposal was accepted.
  final int? approvedAmount;

  /// Set only when the traveler submitted a Round 1 counter-offer.
  final int? counterOfferAmount;
  final DateTime respondedAtUtc;

  @override
  List<Object?> get props => [
    complaintId,
    status,
    approvedAmount,
    counterOfferAmount,
    respondedAtUtc,
  ];
}
