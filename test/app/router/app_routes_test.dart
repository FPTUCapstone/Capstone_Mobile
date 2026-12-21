import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/notification_destinations.dart';
import 'package:trip_mate_mobile/features/notifications/domain/entities/in_app_notification.dart';

void main() {
  test('the shared service hub retains the trip and selected tab', () {
    expect(AppRoutes.serviceCatalog(), '/traveler/services');
    expect(
      AppRoutes.serviceCatalog(tab: 'stays', itineraryId: 12),
      '/traveler/services?tab=stays&itineraryId=12',
    );
    expect(
      AppRoutes.serviceCatalog(tab: 'restaurant', itineraryId: 12),
      '/traveler/services?tab=restaurant&itineraryId=12',
    );
    expect(
      AppRoutes.commercialBooking(21, itineraryId: 12, serviceId: 23),
      '/traveler/commercial-services/21/book?itineraryId=12&serviceId=23',
    );
    final history = Uri.parse(AppRoutes.serviceRequests(itineraryId: 12));
    expect(history.path, AppRoutes.commercialBookingRequests);
    expect(history.queryParameters['itineraryId'], '12');
  });

  test('stay routes preserve trip and facility context', () {
    expect(AppRoutes.stayCatalog(), '/traveler/stays');
    expect(
      AppRoutes.stayDetail(21, itineraryId: 12),
      '/traveler/stays/21?itineraryId=12',
    );
    expect(
      AppRoutes.stayRequests(itineraryId: 12),
      '/traveler/stays/requests?itineraryId=12',
    );
    expect(
      AppRoutes.stayInquiry(42, itineraryId: 12),
      '/traveler/stays/requests/42?itineraryId=12',
    );
    expect(
      AppRoutes.planFromStay(21),
      '/traveler/itineraries/create?stayPoiId=21',
    );
  });

  test('a stay notification targets the inquiry rather than old bookings', () {
    String? destination(String entity, int? id) =>
        travelerNotificationDestination(
          InAppNotification(
            id: 1,
            type: 'Status',
            title: null,
            body: null,
            relatedEntityType: entity,
            relatedEntityId: id,
            createdAtUtc: DateTime.utc(2026),
            isRead: false,
          ),
        );

    expect(destination('StayInquiry', 42), AppRoutes.stayInquiry(42));
    expect(destination('StayInquiry', null), isNull);
    expect(
      destination('ServiceBooking', 42),
      '${AppRoutes.commercialBookingRequests}/42',
    );
    expect(
      destination('ServiceBooking', null),
      AppRoutes.commercialBookingRequests,
    );
    expect(
      destination('ServiceBooking', -2),
      AppRoutes.commercialBookingRequests,
    );
  });

  group('AppRoutes.bookTour', () {
    test('includes an optional adult prefill count', () {
      expect(
        AppRoutes.bookTour('tour-1', 'schedule-2', adults: 4),
        '/explore/tours/tour-1/book?scheduleId=schedule-2&adults=4',
      );
    });

    test('preserves the existing route when an adult prefill is absent', () {
      expect(
        AppRoutes.bookTour('tour-1', 'schedule-2'),
        '/explore/tours/tour-1/book?scheduleId=schedule-2',
      );
    });
  });
}
