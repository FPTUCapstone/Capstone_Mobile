import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/push/trip_push_messaging.dart';

/// Verifies that the signed-in Traveler still owns the service booking before
/// navigating from a background or cold-start push tap.
final class ServicePushTapHandler {
  const ServicePushTapHandler({
    required this.isTravelerSession,
    required this.sessionGeneration,
    required this.verifyBookingOwner,
    required this.open,
  });

  final bool Function() isTravelerSession;
  final int Function() sessionGeneration;
  final Future<bool> Function(int bookingId) verifyBookingOwner;
  final void Function(String location) open;

  Future<void> handle(TripPushHint hint) async {
    final bookingId = hint.bookingId;
    if (!hint.opened || !hint.isServiceBooking || bookingId == null) return;
    if (!isTravelerSession()) return;
    final generation = sessionGeneration();
    try {
      final allowed = await verifyBookingOwner(bookingId);
      if (!allowed ||
          !isTravelerSession() ||
          sessionGeneration() != generation) {
        return;
      }
      open(AppRoutes.serviceRequest(bookingId));
    } on Object {
      // Push is only a hint; stale, unauthorized or offline taps fail closed
      // and the in-app notification inbox remains authoritative.
    }
  }
}
