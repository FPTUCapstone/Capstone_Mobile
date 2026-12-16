import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';

void main() {
  const standard = TripDayHours.standard; // 08:00 - 20:00

  test('keeps today while the day 1 start is still ahead', () {
    final result = firstTripStartDate(
      selected: DateTime.utc(2026, 12, 16, 7, 0),
      day1: standard,
      now: DateTime.utc(2026, 12, 16, 7, 30),
    );
    expect(result, DateTime.utc(2026, 12, 16, 7, 0));
  });

  test('moves to tomorrow once the day 1 start has passed', () {
    final result = firstTripStartDate(
      selected: DateTime.utc(2026, 12, 16, 11, 15),
      day1: standard,
      now: DateTime.utc(2026, 12, 16, 10, 45),
    );
    expect(result, DateTime.utc(2026, 12, 17, 11, 15));
  });

  test('keeps a later date', () {
    final result = firstTripStartDate(
      selected: DateTime.utc(2026, 12, 20, 6, 0),
      day1: standard,
      now: DateTime.utc(2026, 12, 16, 22, 0),
    );
    expect(result, DateTime.utc(2026, 12, 20, 6, 0));
  });

  test('moves a past date to the first day whose start is ahead', () {
    final result = firstTripStartDate(
      selected: DateTime.utc(2026, 12, 10, 9, 0),
      day1: standard,
      now: DateTime.utc(2026, 12, 16, 7, 0),
    );
    expect(result, DateTime.utc(2026, 12, 16, 9, 0));
  });
}
