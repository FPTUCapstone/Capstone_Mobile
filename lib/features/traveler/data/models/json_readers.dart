/// Lenient readers for optional JSON fields: a missing or wrongly typed value
/// is null.
library;

import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

int? readInt(Object? value) => value is num ? value.toInt() : null;

double? readDouble(Object? value) => value is num ? value.toDouble() : null;

bool? readBool(Object? value) => value is bool ? value : null;

String? readString(Object? value) => value is String ? value : null;

/// Reads an optional boundary leg DTO; missing or malformed values return null.
ItineraryBoundaryLeg? parseBoundaryLeg(Object? value) {
  if (value is! Map) return null;
  final rawDuration = value['durationMinutes'];
  if (rawDuration is! int || rawDuration < 0) return null;
  final rawDistance = value['distanceMeters'];
  if (rawDistance != null && (rawDistance is! int || rawDistance < 0)) {
    return null;
  }
  final mode = parseTransportMode(value['transportMode']);
  if (mode == null) return null;
  return ItineraryBoundaryLeg(
    durationMinutes: rawDuration,
    distanceMeters: rawDistance as int?,
    transportMode: mode,
  );
}
