import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';

/// Reads `GET /api/v1/itineraries/{id}/pre-trip-check` (Capstone_BE TM-234
/// spec §7.1). A body that is not complete and correctly typed gives `null`, so
/// a half-valid answer never shows a half banner.
abstract final class ItineraryPreTripCheckModel {
  static final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static ItineraryPreTripCheck? tryParse(Object? body) {
    if (body is! Map) return null;
    final itineraryId = body['itineraryId'];
    final date = body['date'];
    final weatherAvailable = body['weatherAvailable'];
    final stops = body['stops'];
    if (itineraryId is! int ||
        !(date == null || (date is String && _date.hasMatch(date))) ||
        weatherAvailable is! bool ||
        stops is! List) {
      return null;
    }

    final parsedStops = <PreTripStopRisk>[];
    for (final value in stops) {
      final stop = _stop(value);
      if (stop == null) return null;
      parsedStops.add(stop);
    }
    return ItineraryPreTripCheck(
      itineraryId: itineraryId,
      date: date as String?,
      weatherAvailable: weatherAvailable,
      stops: List.unmodifiable(parsedStops),
    );
  }

  static PreTripStopRisk? _stop(Object? value) {
    if (value is! Map) return null;
    final itemId = value['itineraryItemId'];
    final poiId = value['poiId'];
    final name = value['name'];
    final risks = value['risks'];
    if (itemId is! int || poiId is! int || name is! String || risks is! List) {
      return null;
    }
    final parsedRisks = <PreTripRisk>[];
    for (final risk in risks) {
      if (risk is! Map) return null;
      final code = risk['code'];
      final text = risk['text'];
      if (code is! String || text is! String) return null;
      parsedRisks.add(PreTripRisk(code: code, text: text));
    }
    return PreTripStopRisk(
      itineraryItemId: itemId,
      poiId: poiId,
      name: name,
      risks: List.unmodifiable(parsedRisks),
    );
  }
}
