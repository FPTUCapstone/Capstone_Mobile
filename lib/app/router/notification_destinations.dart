import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/features/notifications/domain/entities/in_app_notification.dart';

String? travelerNotificationDestination(InAppNotification item) {
  final id = item.relatedEntityId;
  if (item.type == 'EmergencyDepartureCancelled' ||
      item.type == 'EmergencyDepartureStopped' ||
      item.type == 'BookingCancelledByOperator') {
    return AppRoutes.tripHistory;
  }
  return switch (item.relatedEntityType) {
    'Booking' => AppRoutes.tripHistory,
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
