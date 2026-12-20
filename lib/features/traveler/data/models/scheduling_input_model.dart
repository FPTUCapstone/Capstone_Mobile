import 'package:trip_mate_mobile/features/traveler/data/models/selectable_poi_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/scheduling_input.dart';

final class SchedulingInputModel {
  const SchedulingInputModel._();

  /// Throws [FormatException] when the answer cannot fill the form.
  static SchedulingInput fromJson(Map<String, dynamic> json) {
    final startAt = DateTime.tryParse(json['startAtUtc'] as String? ?? '');
    final minutes = json['availableMinutes'];
    final radius = json['searchRadiusKm'];
    final places = json['mandatoryPois'];
    if (startAt == null ||
        minutes is! int ||
        radius is! num ||
        places is! List) {
      throw const FormatException('Invalid planning input response.');
    }
    final trip = json['trip'] as Map<String, dynamic>?;
    return SchedulingInput(
      startAtUtc: startAt.toUtc(),
      availableMinutes: minutes,
      start: _location(json['start']),
      exploration: _location(json['exploration']),
      endPoi: json['endPoi'] == null ? null : _location(json['endPoi']),
      returnToStart: json['returnToStart'] == true,
      transportMode: _byName(TransportMode.values, json['transportMode']),
      searchRadiusKm: radius.toDouble(),
      budgetVnd: (json['budgetVnd'] as num?)?.toDouble(),
      restPreference: _byName(RestPreference.values, json['restPreference']),
      lunchBreak: json['lunchBreak'] == true,
      mandatoryPois: [
        for (final item in places.whereType<Map<String, dynamic>>())
          SelectablePoiModel.fromJson(item).toEntity(),
      ],
      unavailablePlaceCount:
          (json['unavailablePlaceCount'] as num?)?.toInt() ?? 0,
      tripTitle: trip?['title'] as String?,
      tripDays: [
        for (final day in (trip?['days'] as List<dynamic>? ?? const []))
          if (day is Map<String, dynamic>)
            TripDayHours(
              startMinutes: _clockMinutes(day['startTime']),
              endMinutes: _clockMinutes(day['endTime']),
            ),
      ],
      lodging: trip?['lodging'] == null ? null : _location(trip!['lodging']),
    );
  }

  static SchedulingInputLocation _location(Object? raw) {
    if (raw is! Map<String, dynamic> ||
        raw['latitude'] is! num ||
        raw['longitude'] is! num) {
      throw const FormatException('Invalid planning input location.');
    }
    return SchedulingInputLocation(
      latitude: (raw['latitude'] as num).toDouble(),
      longitude: (raw['longitude'] as num).toDouble(),
      name: raw['name'] as String?,
      poiId: (raw['poiId'] as num?)?.toInt(),
    );
  }

  static T _byName<T extends Enum>(List<T> values, Object? raw) {
    final name = raw?.toString().toLowerCase();
    return values.firstWhere(
      (value) => value.name.toLowerCase() == name,
      orElse: () =>
          throw const FormatException('Invalid planning input value.'),
    );
  }

  /// "07:30:00" as minutes after midnight.
  static int _clockMinutes(Object? raw) {
    final parts = raw is String ? raw.split(':') : const <String>[];
    final hour = parts.isEmpty ? null : int.tryParse(parts.first);
    final minute = parts.length < 2 ? null : int.tryParse(parts[1]);
    if (hour == null || minute == null) {
      throw const FormatException('Invalid planning input time.');
    }
    return hour * 60 + minute;
  }
}
