import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_quote.dart';
import 'package:trip_mate_mobile/features/booking/presentation/booking_contact_validation.dart';

enum QuoteStatus { idle, loading, ready, failure }

enum SubmitStatus { idle, submitting, success, failure }

final class BookTourState extends Equatable {
  const BookTourState({
    this.participantCounts = const ParticipantCounts(),
    this.voucherCode,
    this.paymentPlan = BookingPaymentPlan.full,
    this.leadFullName = '',
    this.leadPhone = '',
    this.leadEmail = '',
    this.agreedToTerms = false,
    this.acceptedContractToken,
    this.quoteStatus = QuoteStatus.idle,
    this.quote,
    this.quoteFailure,
    this.submitStatus = SubmitStatus.idle,
    this.createdBooking,
    this.submitFailure,
  });

  final ParticipantCounts participantCounts;
  final String? voucherCode;
  final BookingPaymentPlan paymentPlan;
  final String leadFullName;
  final String leadPhone;
  final String leadEmail;
  final bool agreedToTerms;
  final String? acceptedContractToken;

  bool get hasAcceptedContract =>
      quote?.contract == null ||
      acceptedContractToken == quote!.contract!.acceptanceToken;

  BookingPaymentPlan get effectivePaymentPlan =>
      quote?.depositEligible == true &&
          paymentPlan == BookingPaymentPlan.deposit
      ? BookingPaymentPlan.deposit
      : BookingPaymentPlan.full;

  final QuoteStatus quoteStatus;
  final BookingQuote? quote;
  final Failure? quoteFailure;

  final SubmitStatus submitStatus;
  final TourBooking? createdBooking;
  final Failure? submitFailure;

  bool get hasValidQuote =>
      quoteStatus == QuoteStatus.ready &&
      quote != null &&
      quote!.participantCounts == participantCounts;

  bool get canAttemptSubmit =>
      hasValidQuote &&
      agreedToTerms &&
      hasAcceptedContract &&
      submitStatus != SubmitStatus.submitting;

  bool get canSubmit =>
      canAttemptSubmit &&
      BookingContactValidation.fullName(leadFullName) == null &&
      BookingContactValidation.phone(leadPhone) == null &&
      BookingContactValidation.email(leadEmail) == null;

  BookTourState copyWith({
    ParticipantCounts? participantCounts,
    String? voucherCode,
    bool clearVoucherCode = false,
    BookingPaymentPlan? paymentPlan,
    String? leadFullName,
    String? leadPhone,
    String? leadEmail,
    bool? agreedToTerms,
    String? acceptedContractToken,
    bool clearContractAcceptance = false,
    QuoteStatus? quoteStatus,
    BookingQuote? quote,
    bool clearQuote = false,
    Failure? quoteFailure,
    bool clearQuoteFailure = false,
    SubmitStatus? submitStatus,
    TourBooking? createdBooking,
    Failure? submitFailure,
    bool clearSubmitFailure = false,
  }) => BookTourState(
    participantCounts: participantCounts ?? this.participantCounts,
    voucherCode: clearVoucherCode ? null : (voucherCode ?? this.voucherCode),
    paymentPlan: paymentPlan ?? this.paymentPlan,
    leadFullName: leadFullName ?? this.leadFullName,
    leadPhone: leadPhone ?? this.leadPhone,
    leadEmail: leadEmail ?? this.leadEmail,
    agreedToTerms: agreedToTerms ?? this.agreedToTerms,
    acceptedContractToken: clearContractAcceptance
        ? null
        : (acceptedContractToken ?? this.acceptedContractToken),
    quoteStatus: quoteStatus ?? this.quoteStatus,
    quote: clearQuote ? null : (quote ?? this.quote),
    quoteFailure: clearQuoteFailure
        ? null
        : (quoteFailure ?? this.quoteFailure),
    submitStatus: submitStatus ?? this.submitStatus,
    createdBooking: createdBooking ?? this.createdBooking,
    submitFailure: clearSubmitFailure
        ? null
        : (submitFailure ?? this.submitFailure),
  );

  @override
  List<Object?> get props => [
    participantCounts,
    voucherCode,
    paymentPlan,
    leadFullName,
    leadPhone,
    leadEmail,
    agreedToTerms,
    acceptedContractToken,
    quoteStatus,
    quote,
    quoteFailure,
    submitStatus,
    createdBooking,
    submitFailure,
  ];
}
