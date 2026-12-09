import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_quote.dart';
import 'package:trip_mate_mobile/features/booking/domain/repositories/booking_repository.dart';

final class CreateBookingUseCase {
  const CreateBookingUseCase(this._repository);
  final BookingRepository _repository;

  Future<TourBooking> call({
    required String tourScheduleId,
    required List<BookingParticipant> participants,
    required String idempotencyKey,
    String? contractAcceptanceToken,
    String? voucherCode,
    BookingPaymentPlan paymentPlan = BookingPaymentPlan.full,
  }) => _repository.createBooking(
    tourScheduleId: tourScheduleId,
    participants: participants,
    idempotencyKey: idempotencyKey,
    contractAcceptanceToken: contractAcceptanceToken,
    voucherCode: voucherCode,
    paymentPlan: paymentPlan,
  );
}
