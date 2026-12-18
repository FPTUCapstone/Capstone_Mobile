import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

void main() {
  test('builds planning wall time from the actual instant in UTC+7', () {
    final planning = planningWallClockNow(DateTime.utc(2026, 10, 20, 1, 30));

    expect(planning, DateTime.utc(2026, 10, 20, 8, 30));
    expect(formatPlanningDateTime(planning), '2026-10-20T08:30:00.000+07:00');
  });

  test(
    'defaultItineraryStartAt avoids overnight window for evening planners',
    () {
      // 10:00 VN (03:00 UTC) -> 10:30 VN same day
      expect(
        defaultItineraryStartAt(DateTime.utc(2026, 12, 18, 3, 0)),
        DateTime.utc(2026, 12, 18, 10, 30),
      );
      // 20:59 VN (13:59 UTC) -> 08:00 VN next morning
      expect(
        defaultItineraryStartAt(DateTime.utc(2026, 12, 18, 13, 59)),
        DateTime.utc(2026, 12, 19, 8, 0),
      );
      // 02:00 VN (19:00 UTC prev day) -> 08:00 VN same morning
      expect(
        defaultItineraryStartAt(DateTime.utc(2026, 12, 17, 19, 0)),
        DateTime.utc(2026, 12, 18, 8, 0),
      );
    },
  );

  test('formats a Vietnam planning time with its explicit UTC offset', () {
    final formatted = formatPlanningDateTime(DateTime(2026, 10, 20, 8, 0));

    expect(formatted, '2026-10-20T08:00:00.000+07:00');
  });

  test('normalizes mandatory POIs for a stable idempotency payload', () {
    const request = ItineraryGenerationRequest(
      startAt: '2026-10-20T08:00:00+07:00',
      timeZoneId: 'Asia/Ho_Chi_Minh',
      startLatitude: 16.0544,
      startLongitude: 108.2022,
      explorationLatitude: 16.0471,
      explorationLongitude: 108.2068,
      returnToStart: true,
      availableMinutes: 480,
      transportMode: TransportMode.motorbike,
      searchRadiusKm: 10,
      mandatoryPoiIds: [28, 12],
      restPreference: RestPreference.auto,
    );

    expect(request.normalizedMandatoryPoiIds, [12, 28]);
    expect(request.toJson()['transportMode'], 'Motorbike');
    expect(request.toJson()['restPreference'], 'Auto');
    expect(request.toJson()['startLocationName'], isNull);
  });

  test('normalizes startLocationName by trimming and capping at 200 chars', () {
    final request = ItineraryGenerationRequest(
      startAt: '2026-10-20T08:00:00+07:00',
      timeZoneId: 'Asia/Ho_Chi_Minh',
      startLatitude: 16.0544,
      startLongitude: 108.2022,
      explorationLatitude: 16.0471,
      explorationLongitude: 108.2068,
      returnToStart: true,
      availableMinutes: 480,
      transportMode: TransportMode.motorbike,
      searchRadiusKm: 10,
      mandatoryPoiIds: const [],
      restPreference: RestPreference.auto,
      startLocationName: '  ${'A' * 220}  ',
    );
    expect(request.toJson()['startLocationName'], 'A' * 200);

    const blank = ItineraryGenerationRequest(
      startAt: '2026-10-20T08:00:00+07:00',
      timeZoneId: 'Asia/Ho_Chi_Minh',
      startLatitude: 16.0544,
      startLongitude: 108.2022,
      explorationLatitude: 16.0471,
      explorationLongitude: 108.2068,
      returnToStart: true,
      availableMinutes: 480,
      transportMode: TransportMode.motorbike,
      searchRadiusKm: 10,
      mandatoryPoiIds: [],
      restPreference: RestPreference.auto,
      startLocationName: '   ',
    );
    expect(blank.toJson()['startLocationName'], isNull);
  });
}
