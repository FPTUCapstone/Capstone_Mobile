import 'package:trip_mate_mobile/features/booking_participants/domain/entities/booking_participants.dart';

/// Reads and corrects the travellers of a tour booking. Failures are thrown as
/// [BookingParticipantsFailure].
abstract interface class BookingParticipantsRepository {
  Future<BookingParticipants> getParticipants(int bookingId);

  Future<BookingParticipant> updateParticipant(
    int bookingId,
    int participantId,
    BookingParticipantUpdate update,
  );
}
