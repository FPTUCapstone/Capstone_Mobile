import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/features/notifications/domain/entities/in_app_notification.dart';

String? travelerNotificationDestination(InAppNotification item) {
  final id = item.relatedEntityId;
  if (item.type == 'EmergencyDepartureCancelled' ||
      item.type == 'EmergencyDepartureStopped' ||
      item.type == 'BookingCancelledByOperator') {
    return AppRoutes.tripHistory;
  }
  // TM-247: the reminder asks for a review, so open the form for that booking.
  if (item.type == 'TripReviewReminder' &&
      item.relatedEntityType == 'Booking' &&
      id != null &&
      id > 0) {
    return AppRoutes.canonicalTripReview('commerceBooking', id);
  }
  return switch (item.relatedEntityType) {
    'Booking' => AppRoutes.tripHistory,
    'ServiceBooking' when id != null && id > 0 => AppRoutes.serviceRequest(id),
    'ServiceBooking' => AppRoutes.commercialBookingRequests,
    'StayInquiry' when id != null && id > 0 => AppRoutes.stayInquiry(id),
    _ => null,
  };
}

String? operatorNotificationDestination(InAppNotification item) {
  final id = item.relatedEntityId;
  if (item.type == 'TourApproved' &&
      item.relatedEntityType == 'Tour' &&
      id != null &&
      id > 0) {
    return AppRoutes.editTourPackagePath(id);
  }
  if ((item.type == 'BookingCancelledByTraveler' ||
          item.relatedEntityType == 'Booking') &&
      id != null &&
      id > 0) {
    return AppRoutes.operatorBookingPath('$id');
  }
  return null;
}
