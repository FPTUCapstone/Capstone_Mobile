import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/participant_type.dart';

final class BookingContract extends Equatable {
  const BookingContract({
    required this.versionId,
    required this.acceptanceToken,
  });

  final String versionId;
  final String acceptanceToken;

  @override
  List<Object?> get props => [versionId, acceptanceToken];
}

enum BookingPaymentPlan {
  full('Full'),
  deposit('Deposit');

  const BookingPaymentPlan(this.wireValue);
  final String wireValue;

  static BookingPaymentPlan parse(String? value) {
    if (value?.toLowerCase() == 'deposit') return BookingPaymentPlan.deposit;
    return BookingPaymentPlan.full;
  }
}

/// One line of POST .../tour-bookings/quote's priceBreakdown. BR-63: the app never computes
/// unitPrice or lineAmount itself — every value here is read verbatim from the response.
final class QuotePriceLine extends Equatable {
  const QuotePriceLine({
    required this.participantType,
    required this.quantity,
    required this.unitPrice,
    required this.lineAmount,
  });

  final ParticipantType participantType;
  final int quantity;
  final int unitPrice;
  final int lineAmount;

  @override
  List<Object?> get props => [participantType, quantity, unitPrice, lineAmount];
}

/// Read-only response from POST /api/v1/traveler/tour-bookings/quote (UC-27 spec §3). Creates
/// nothing and reserves no capacity; price and availability are re-checked again on create.
final class BookingQuote extends Equatable {
  const BookingQuote({
    required this.tourId,
    required this.tourScheduleId,
    required this.currency,
    required this.participantCounts,
    required this.priceBreakdown,
    required this.subtotalAmount,
    required this.discountAmount,
    required this.totalAmount,
    required this.remainingSlots,
    this.appliedVoucherCode,
    this.contract,
    this.allowDeposit = false,
    this.depositEligible = false,
    this.depositIneligibleReason,
    this.depositPercent,
    this.balanceDueDaysBeforeDeparture,
    this.balanceDueAtUtc,
    this.selectedPaymentPlan = BookingPaymentPlan.full,
    int? amountDueNow,
    this.depositAmount,
    this.balanceAmount = 0,
  }) : amountDueNow = amountDueNow ?? totalAmount;

  final String tourId;
  final String tourScheduleId;
  final String currency;
  final ParticipantCounts participantCounts;
  final List<QuotePriceLine> priceBreakdown;
  final int subtotalAmount;
  final int discountAmount;
  final int totalAmount;
  final int remainingSlots;
  final String? appliedVoucherCode;
  final BookingContract? contract;
  final bool allowDeposit;
  final bool depositEligible;
  final String? depositIneligibleReason;
  final double? depositPercent;
  final int? balanceDueDaysBeforeDeparture;
  final DateTime? balanceDueAtUtc;
  final BookingPaymentPlan selectedPaymentPlan;
  final int amountDueNow;
  final int? depositAmount;
  final int balanceAmount;

  QuotePriceLine? lineFor(ParticipantType type) {
    for (final line in priceBreakdown) {
      if (line.participantType == type) return line;
    }
    return null;
  }

  @override
  List<Object?> get props => [
    tourId,
    tourScheduleId,
    currency,
    participantCounts,
    priceBreakdown,
    subtotalAmount,
    discountAmount,
    totalAmount,
    remainingSlots,
    appliedVoucherCode,
    contract,
    allowDeposit,
    depositEligible,
    depositIneligibleReason,
    depositPercent,
    balanceDueDaysBeforeDeparture,
    balanceDueAtUtc,
    selectedPaymentPlan,
    amountDueNow,
    depositAmount,
    balanceAmount,
  ];
}

/// Created-booking response from POST /api/v1/traveler/tour-bookings (UC-27 spec §4). UC-27
/// ends here; payment (UC-28) is a separate, user-initiated step this entity never triggers.
final class TourBooking extends Equatable {
  const TourBooking({
    required this.bookingId,
    required this.bookingCode,
    required this.status,
    required this.tourScheduleId,
    required this.currency,
    required this.subtotalAmount,
    required this.discountAmount,
    required this.totalAmount,
    required this.paymentExpiresAt,
    required this.createdAt,
    this.paymentPlan = BookingPaymentPlan.full,
    int? amountDueNow,
    this.depositAmount,
    this.balanceAmount = 0,
    this.paidAmount = 0,
    this.balanceDueAtUtc,
  }) : amountDueNow = amountDueNow ?? totalAmount;

  final String bookingId;
  final String bookingCode;
  final String status;
  final String tourScheduleId;
  final String currency;
  final int subtotalAmount;
  final int discountAmount;
  final int totalAmount;
  final DateTime paymentExpiresAt;
  final DateTime createdAt;
  final BookingPaymentPlan paymentPlan;
  final int amountDueNow;
  final int? depositAmount;
  final int balanceAmount;
  final int paidAmount;
  final DateTime? balanceDueAtUtc;

  @override
  List<Object?> get props => [
    bookingId,
    bookingCode,
    status,
    tourScheduleId,
    currency,
    subtotalAmount,
    discountAmount,
    totalAmount,
    paymentExpiresAt,
    createdAt,
    paymentPlan,
    amountDueNow,
    depositAmount,
    balanceAmount,
    paidAmount,
    balanceDueAtUtc,
  ];
}
