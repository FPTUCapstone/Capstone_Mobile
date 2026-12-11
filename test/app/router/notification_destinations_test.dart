import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/notification_destinations.dart';
import 'package:trip_mate_mobile/features/notifications/domain/entities/in_app_notification.dart';

InAppNotification _notice({
  required String type,
  String? relatedEntityType,
  int? relatedEntityId,
}) => InAppNotification(
  id: 1,
  type: type,
  title: 'Title',
  body: 'Body',
  relatedEntityType: relatedEntityType,
  relatedEntityId: relatedEntityId,
  createdAtUtc: DateTime.utc(2026, 12, 7, 10),
  isRead: false,
);

void main() {
  group('travelerNotificationDestination', () {
    test('routes cancellation notification types to tripHistory', () {
      for (final type in const [
        'EmergencyDepartureCancelled',
        'EmergencyDepartureStopped',
        'BookingCancelledByOperator',
      ]) {
        expect(
          travelerNotificationDestination(_notice(type: type)),
          AppRoutes.tripHistory,
        );
      }
    });

    test('routes Booking and service inquiry related entities', () {
      expect(
        travelerNotificationDestination(
          _notice(
            type: 'BookingConfirmed',
            relatedEntityType: 'Booking',
            relatedEntityId: 12,
          ),
        ),
        AppRoutes.tripHistory,
      );
      expect(
        travelerNotificationDestination(
          _notice(
            type: 'StayInquiryReplied',
            relatedEntityType: 'StayInquiry',
            relatedEntityId: 88,
          ),
        ),
        AppRoutes.stayInquiry(88),
      );
      expect(travelerNotificationDestination(_notice(type: 'General')), isNull);
    });

    test('opens the review form from a review reminder (TM-247)', () {
      expect(
        travelerNotificationDestination(
          _notice(
            type: 'TripReviewReminder',
            relatedEntityType: 'Booking',
            relatedEntityId: 12,
          ),
        ),
        AppRoutes.canonicalTripReview('commerceBooking', 12),
      );
      expect(
        travelerNotificationDestination(
          _notice(type: 'TripReviewReminder', relatedEntityType: 'Booking'),
        ),
        AppRoutes.tripHistory,
      );
      expect(
        travelerNotificationDestination(
          _notice(
            type: 'TripDepartureReminder',
            relatedEntityType: 'Booking',
            relatedEntityId: 12,
          ),
        ),
        AppRoutes.tripHistory,
      );
    });
  });

  group('operatorNotificationDestination', () {
    test(
      'routes BookingCancelledByTraveler and Booking entity to booking detail',
      () {
        expect(
          operatorNotificationDestination(
            _notice(
              type: 'BookingCancelledByTraveler',
              relatedEntityType: 'Booking',
              relatedEntityId: 42,
            ),
          ),
          AppRoutes.operatorBookingPath('42'),
        );
        expect(
          operatorNotificationDestination(
            _notice(type: 'BookingCancelledByTraveler', relatedEntityId: null),
          ),
          isNull,
        );
      },
    );

    test('routes TourApproved to tour editor and ignores invalid ids', () {
      expect(
        operatorNotificationDestination(
          _notice(
            type: 'TourApproved',
            relatedEntityType: 'Tour',
            relatedEntityId: 15,
          ),
        ),
        AppRoutes.editTourPackagePath(15),
      );
      expect(
        operatorNotificationDestination(
          _notice(
            type: 'TourApproved',
            relatedEntityType: 'Tour',
            relatedEntityId: 0,
          ),
        ),
        isNull,
      );
    });
  });
}
