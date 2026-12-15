import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/pending_explanation.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_detail_route_extra.dart';

void main() {
  final pending = PendingExplanation(
    itineraryId: 101,
    createdAt: DateTime.utc(2026, 12, 21, 1),
    template: const {1: 'Template'},
  );
  final trip = MultiDayTrip(
    tripId: 7,
    startDate: DateTime.utc(2026, 12, 21),
    dayCount: 2,
    timeZoneId: 'Asia/Ho_Chi_Minh',
    days: [
      TripDaySummary(
        dayNo: 1,
        date: DateTime.utc(2026, 12, 21),
        itineraryId: 101,
        schedulingRequestId: 201,
        status: 'Draft',
        lateMinutes: 0,
        totalEstimatedCost: 0,
        stopCount: 3,
      ),
      TripDaySummary(
        dayNo: 2,
        date: DateTime.utc(2026, 12, 22),
        itineraryId: 102,
        schedulingRequestId: 202,
        status: 'Draft',
        lateMinutes: 0,
        totalEstimatedCost: 0,
        stopCount: 2,
      ),
    ],
  );

  test('supports raw PendingExplanation for matching itineraryId only', () {
    expect(
      ItineraryDetailRouteExtra.pendingExplanationFrom(pending, 101),
      pending,
    );
    expect(
      ItineraryDetailRouteExtra.pendingExplanationFrom(pending, 102),
      isNull,
    );
    expect(ItineraryDetailRouteExtra.initialTripFrom(pending, 101), isNull);
  });

  test('supports raw MultiDayTrip when itineraryId belongs to its days', () {
    expect(ItineraryDetailRouteExtra.initialTripFrom(trip, 101), trip);
    expect(ItineraryDetailRouteExtra.initialTripFrom(trip, 102), trip);
    expect(ItineraryDetailRouteExtra.initialTripFrom(trip, 999), isNull);
    expect(ItineraryDetailRouteExtra.pendingExplanationFrom(trip, 101), isNull);
  });

  test('extracts both pendingExplanation and initialTrip from wrapper', () {
    final extra = ItineraryDetailRouteExtra(
      pendingExplanation: pending,
      initialTrip: trip,
    );

    expect(
      ItineraryDetailRouteExtra.pendingExplanationFrom(extra, 101),
      pending,
    );
    expect(
      ItineraryDetailRouteExtra.pendingExplanationFrom(extra, 102),
      isNull,
    );
    expect(ItineraryDetailRouteExtra.initialTripFrom(extra, 101), trip);
    expect(ItineraryDetailRouteExtra.initialTripFrom(extra, 102), trip);
    expect(ItineraryDetailRouteExtra.initialTripFrom(extra, 999), isNull);
  });

  test('ignores unrelated extra objects and null', () {
    expect(ItineraryDetailRouteExtra.pendingExplanationFrom(null, 101), isNull);
    expect(ItineraryDetailRouteExtra.initialTripFrom('other', 101), isNull);
  });
}
