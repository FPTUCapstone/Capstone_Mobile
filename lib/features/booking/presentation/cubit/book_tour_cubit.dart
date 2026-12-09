import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_contact.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_quote.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/participant_type.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/create_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contact_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contract_pdf_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/quote_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/presentation/cubit/book_tour_state.dart';
import 'package:uuid/uuid.dart';

/// UC-27 Book Tour. BR-63: this Cubit never computes price itself — every amount in
/// [BookTourState.quote] and [BookTourState.createdBooking] is read verbatim from the
/// Backend response. UC-27 ends at a created PendingPayment booking; payment (UC-28) is a
/// separate, user-initiated step this Cubit never starts.
final class BookTourCubit extends Cubit<BookTourState> {
  BookTourCubit({
    required String tourScheduleId,
    int? initialAdultCount,
    ParticipantCounts? initialParticipantCounts,
    required QuoteBookingUseCase quoteBooking,
    required CreateBookingUseCase createBooking,
    required GetBookingContactUseCase getBookingContact,
    required GetBookingContractPdfUseCase getBookingContractPdf,
  }) : _tourScheduleId = tourScheduleId,
       _quoteBooking = quoteBooking,
       _createBooking = createBooking,
       _getBookingContact = getBookingContact,
       _getBookingContractPdf = getBookingContractPdf,
       super(
         BookTourState(
           participantCounts: _initialCounts(
             initialAdultCount,
             initialParticipantCounts,
           ),
         ),
       ) {
    _requestQuote();
    _loadBookingContact();
  }

  final String _tourScheduleId;
  final QuoteBookingUseCase _quoteBooking;
  final CreateBookingUseCase _createBooking;
  final GetBookingContactUseCase _getBookingContact;
  final GetBookingContractPdfUseCase _getBookingContractPdf;

  Timer? _debounce;
  int _quoteGeneration = 0;
  String? _pendingIdempotencyKey;
  String? _pendingPayload;

  static int _initialAdultCount(int? value) =>
      value != null && value >= 1 && value <= 50 ? value : 1;

  static ParticipantCounts _initialCounts(
    int? adults,
    ParticipantCounts? counts,
  ) {
    if (counts != null &&
        counts.adult >= 1 &&
        counts.child >= 0 &&
        counts.infant >= 0 &&
        counts.total <= 50) {
      return counts;
    }
    return ParticipantCounts(adult: _initialAdultCount(adults));
  }

  void updateParticipantCounts(ParticipantCounts counts) {
    emit(state.copyWith(participantCounts: counts));
    _scheduleQuote();
  }

  void updateLeadFullName(String value) =>
      emit(state.copyWith(leadFullName: value));

  void updateLeadPhone(String value) => emit(state.copyWith(leadPhone: value));

  void updateLeadEmail(String value) => emit(state.copyWith(leadEmail: value));

  void updateParticipantField(
    String slotKey, {
    String? fullName,
    String? phoneNumber,
    String? dateOfBirth,
  }) {
    final current =
        state.participantInfoMap[slotKey] ?? const ParticipantInfo();
    final updated = current.copyWith(
      fullName: fullName,
      phoneNumber: phoneNumber,
      dateOfBirth: dateOfBirth,
    );
    final newMap = Map<String, ParticipantInfo>.of(state.participantInfoMap);
    newMap[slotKey] = updated;

    final newErrors = Map<String, String>.of(state.participantErrors);
    if (fullName != null) newErrors.remove('$slotKey:fullName');
    if (phoneNumber != null) newErrors.remove('$slotKey:phoneNumber');
    if (dateOfBirth != null) newErrors.remove('$slotKey:dateOfBirth');

    emit(
      state.copyWith(participantInfoMap: newMap, participantErrors: newErrors),
    );
  }

  Map<String, String> validateParticipants() {
    final errors = <String, String>{};
    final slots = buildParticipantSlots(state.participantCounts);
    for (final slot in slots) {
      final info = state.participantInfoMap[slot.key];
      if (info == null || info.fullName.trim().isEmpty) {
        errors['${slot.key}:fullName'] = 'Vui lòng nhập họ và tên.';
      } else if (info.fullName.trim().length > 150) {
        errors['${slot.key}:fullName'] = 'Tối đa 150 ký tự.';
      }
      if (info == null || info.phoneNumber.trim().isEmpty) {
        errors['${slot.key}:phoneNumber'] = 'Vui lòng nhập số điện thoại.';
      } else if (!RegExp(r'^0\d{9}$').hasMatch(info.phoneNumber.trim())) {
        errors['${slot.key}:phoneNumber'] =
            'Số điện thoại phải gồm 10 chữ số và bắt đầu bằng số 0.';
      }
      if (info == null || info.dateOfBirth.trim().isEmpty) {
        errors['${slot.key}:dateOfBirth'] = 'Vui lòng chọn ngày sinh.';
      }
    }
    emit(state.copyWith(participantErrors: errors));
    return errors;
  }

  void setAgreedToTerms(bool value) =>
      emit(state.copyWith(agreedToTerms: value));

  Future<Uint8List> loadContractPdf(BookingContract contract) =>
      _getBookingContractPdf(_tourScheduleId, versionId: contract.versionId);

  Future<Uint8List> loadAcceptedContractPdf(String bookingId) =>
      _getBookingContractPdf(bookingId);

  void setContractAccepted(String token, bool accepted) {
    if (!state.hasValidQuote ||
        state.quote?.contract?.acceptanceToken != token) {
      return;
    }
    emit(
      state.copyWith(
        acceptedContractToken: accepted ? token : null,
        clearContractAcceptance: !accepted,
      ),
    );
  }

  void selectPaymentPlan(BookingPaymentPlan plan) {
    if (state.paymentPlan == plan) return;
    emit(state.copyWith(paymentPlan: plan));
    _scheduleQuote();
  }

  /// A profile lookup is only a convenience. Its failure must never prevent a
  /// Traveler from completing the form manually, and it must not overwrite a
  /// field they have already edited while the request was in flight.
  Future<void> _loadBookingContact() async {
    try {
      final contact = await _getBookingContact();
      if (isClosed) return;
      _prefillBlankContactFields(contact);
    } on Failure {
      // Leave the form empty and usable when a profile is unavailable.
    }
  }

  void _prefillBlankContactFields(BookingContact contact) {
    final fullName = state.leadFullName.trim().isEmpty
        ? contact.fullName
        : state.leadFullName;
    final phone = state.leadPhone.trim().isEmpty
        ? (contact.phoneNumber ?? '')
        : state.leadPhone;
    final email = state.leadEmail.trim().isEmpty
        ? (contact.email ?? '')
        : state.leadEmail;
    emit(
      state.copyWith(
        leadFullName: fullName,
        leadPhone: phone,
        leadEmail: email,
      ),
    );
  }

  /// Stages a voucher code; the next quote tells the user whether it was accepted (BR-63 —
  /// this Cubit never decides eligibility itself).
  void applyVoucherCode(String? code) {
    final normalized = code?.trim().toUpperCase();
    emit(
      normalized == null || normalized.isEmpty
          ? state.copyWith(clearVoucherCode: true)
          : state.copyWith(voucherCode: normalized),
    );
    _scheduleQuote();
  }

  void _scheduleQuote() {
    _debounce?.cancel();
    _quoteGeneration++;
    if (state.participantCounts.total == 0) {
      emit(state.copyWith(clearQuote: true, quoteStatus: QuoteStatus.idle));
      return;
    }
    emit(state.copyWith(quoteStatus: QuoteStatus.loading));
    _debounce = Timer(const Duration(milliseconds: 300), _requestQuote);
  }

  Future<void> _requestQuote() async {
    final generation = ++_quoteGeneration;
    emit(
      state.copyWith(quoteStatus: QuoteStatus.loading, clearQuoteFailure: true),
    );
    try {
      final quote = await _quoteBooking(
        tourScheduleId: _tourScheduleId,
        participantCounts: state.participantCounts,
        voucherCode: state.voucherCode,
        paymentPlan: state.paymentPlan,
      );
      if (isClosed || generation != _quoteGeneration) return;
      final nextPlan = quote.depositEligible
          ? state.paymentPlan
          : BookingPaymentPlan.full;
      emit(
        state.copyWith(
          quoteStatus: QuoteStatus.ready,
          quote: quote,
          clearContractAcceptance:
              quote.contract?.acceptanceToken != state.acceptedContractToken,
          paymentPlan: nextPlan,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || generation != _quoteGeneration) return;
      emit(
        state.copyWith(
          quoteStatus: QuoteStatus.failure,
          quoteFailure: failure,
          clearQuote: true,
        ),
      );
    }
  }

  List<BookingParticipant> _buildParticipants() {
    final lead = BookingParticipant(
      fullName: state.leadFullName.trim(),
      participantType: ParticipantType.adult,
      phoneNumber: state.leadPhone.trim(),
      email: state.leadEmail.trim().isEmpty ? null : state.leadEmail.trim(),
    );
    final slots = buildParticipantSlots(state.participantCounts);
    return [
      lead,
      for (final slot in slots)
        () {
          final info = state.participantInfoMap[slot.key];
          return BookingParticipant(
            fullName: info?.fullName.trim() ?? slot.label,
            participantType: slot.participantType,
            phoneNumber: info?.phoneNumber.trim(),
          );
        }(),
    ];
  }

  Future<void> submit() async {
    if (!state.canSubmit) return;
    emit(
      state.copyWith(
        submitStatus: SubmitStatus.submitting,
        clearSubmitFailure: true,
      ),
    );

    final participants = _buildParticipants();
    // Same payload retried after a lost response reuses its key, so the server replays the
    // original booking; any edited intent (different counts, lead info, or voucher) starts
    // a new one.
    final effectivePlan = state.effectivePaymentPlan;
    final contractToken = state.quote?.contract?.acceptanceToken;
    final payload = jsonEncode({
      'tourScheduleId': _tourScheduleId,
      'participants': [for (final p in participants) p.toJson()],
      'voucherCode': state.voucherCode,
      'paymentPlan': effectivePlan.wireValue,
      'contractAcceptanceToken': contractToken,
    });
    if (_pendingPayload != payload) {
      _pendingPayload = payload;
      _pendingIdempotencyKey = const Uuid().v4();
    }

    try {
      final booking = await _createBooking(
        tourScheduleId: _tourScheduleId,
        participants: participants,
        idempotencyKey: _pendingIdempotencyKey!,
        voucherCode: state.voucherCode,
        paymentPlan: effectivePlan,
        contractAcceptanceToken: contractToken,
      );
      _pendingIdempotencyKey = null;
      _pendingPayload = null;
      if (!isClosed) {
        emit(
          state.copyWith(
            submitStatus: SubmitStatus.success,
            createdBooking: booking,
          ),
        );
      }
    } on Failure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            submitStatus: SubmitStatus.failure,
            submitFailure: failure,
            clearContractAcceptance:
                failure is BookingContractAcceptanceFailure,
          ),
        );
        if (failure is BookingContractAcceptanceFailure) _scheduleQuote();
      }
    }
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
