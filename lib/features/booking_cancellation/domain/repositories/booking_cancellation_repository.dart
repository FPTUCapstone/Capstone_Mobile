import 'package:trip_mate_mobile/features/booking_cancellation/domain/entities/booking_cancellation_preview.dart';

/// UC-41 cancellation preview and submission. Failures are thrown as `BookingCancellationFailure`.
abstract interface class BookingCancellationRepository {
  /// [participantIds] previews cancelling only those travellers (BR-158).
  Future<BookingCancellationPreview> getPreview(
    int bookingId, {
    List<int>? participantIds,
  });

  /// [participantIds] cancels only those travellers; omit it to cancel the whole booking.
  Future<void> cancel(
    int bookingId, {
    String? reasonCategory,
    String? reasonDetail,
    required bool confirmed,
    required String idempotencyKey,
    List<int>? participantIds,
  });
}
