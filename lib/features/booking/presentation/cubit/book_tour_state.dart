import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_quote.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/participant_type.dart';
import 'package:trip_mate_mobile/features/booking/presentation/booking_contact_validation.dart';

enum QuoteStatus { idle, loading, ready, failure }

enum SubmitStatus { idle, submitting, success, failure }

final class ParticipantSlot extends Equatable {
  const ParticipantSlot({
    required this.key,
    required this.label,
    required this.participantType,
  });

  final String key;
  final String label;
  final ParticipantType participantType;

  bool get isPhoneRequired => participantType == ParticipantType.adult;

  @override
  List<Object?> get props => [key, label, participantType];
}

/// Validates a companion participant's phone number; returns an error message or null.
String? validateParticipantPhone(ParticipantSlot slot, ParticipantInfo? info) {
  final trimmed = info?.phoneNumber.trim() ?? '';
  if (trimmed.isEmpty) {
    return slot.isPhoneRequired ? 'Vui lòng nhập số điện thoại.' : null;
  }
  if (!RegExp(r'^0\d{9}$').hasMatch(trimmed)) {
    return 'Số điện thoại phải gồm 10 chữ số và bắt đầu bằng số 0.';
  }
  return null;
}

final class ParticipantInfo extends Equatable {
  const ParticipantInfo({
    this.fullName = '',
    this.phoneNumber = '',
    this.dateOfBirth = '',
  });

  final String fullName;
  final String phoneNumber;
  final String dateOfBirth;

  ParticipantInfo copyWith({
    String? fullName,
    String? phoneNumber,
    String? dateOfBirth,
  }) => ParticipantInfo(
    fullName: fullName ?? this.fullName,
    phoneNumber: phoneNumber ?? this.phoneNumber,
    dateOfBirth: dateOfBirth ?? this.dateOfBirth,
  );

  @override
  List<Object?> get props => [fullName, phoneNumber, dateOfBirth];
}

List<ParticipantSlot> buildParticipantSlots(ParticipantCounts counts) {
  final slots = <ParticipantSlot>[];
  for (var i = 2; i <= counts.adult; i++) {
    slots.add(
      ParticipantSlot(
        key: 'adult-$i',
        label: 'Người lớn $i',
        participantType: ParticipantType.adult,
      ),
    );
  }
  for (var i = 1; i <= counts.child; i++) {
    slots.add(
      ParticipantSlot(
        key: 'child-$i',
        label: 'Trẻ em $i',
        participantType: ParticipantType.child,
      ),
    );
  }
  for (var i = 1; i <= counts.infant; i++) {
    slots.add(
      ParticipantSlot(
        key: 'infant-$i',
        label: 'Em bé $i',
        participantType: ParticipantType.infant,
      ),
    );
  }
  return slots;
}

final class BookTourState extends Equatable {
  const BookTourState({
    this.participantCounts = const ParticipantCounts(),
    this.voucherCode,
    this.paymentPlan = BookingPaymentPlan.full,
    this.leadFullName = '',
    this.leadPhone = '',
    this.leadEmail = '',
    this.participantInfoMap = const {},
    this.participantErrors = const {},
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
  final Map<String, ParticipantInfo> participantInfoMap;
  final Map<String, String> participantErrors;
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

  bool get canSubmit {
    if (!canAttemptSubmit) return false;
    if (BookingContactValidation.fullName(leadFullName) != null) return false;
    if (BookingContactValidation.phone(leadPhone) != null) return false;
    if (BookingContactValidation.email(leadEmail) != null) return false;
    final slots = buildParticipantSlots(participantCounts);
    for (final slot in slots) {
      final info = participantInfoMap[slot.key];
      if (info == null) return false;
      if (info.fullName.trim().isEmpty) return false;
      if (validateParticipantPhone(slot, info) != null) return false;
      if (info.dateOfBirth.trim().isEmpty) return false;
    }
    return true;
  }

  BookTourState copyWith({
    ParticipantCounts? participantCounts,
    String? voucherCode,
    bool clearVoucherCode = false,
    BookingPaymentPlan? paymentPlan,
    String? leadFullName,
    String? leadPhone,
    String? leadEmail,
    Map<String, ParticipantInfo>? participantInfoMap,
    Map<String, String>? participantErrors,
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
    participantInfoMap: participantInfoMap ?? this.participantInfoMap,
    participantErrors: participantErrors ?? this.participantErrors,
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
    participantInfoMap,
    participantErrors,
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
