import 'package:trip_mate_mobile/features/traveler/data/models/json_readers.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';

/// `GET /api/v1/trips/{tripId}` and the `201` of `POST /api/v1/trips`.
final class MultiDayTripModel {
  const MultiDayTripModel._(this._trip);

  factory MultiDayTripModel.fromJson(Map<String, dynamic> json) {
    final days = json['days'];
    final startDate = _date(json['startDate']);
    if (json['tripId'] is! int ||
        json['dayCount'] is! int ||
        json['timeZoneId'] is! String ||
        startDate == null ||
        days is! List) {
      throw const FormatException('Invalid trip response.');
    }
    return MultiDayTripModel._(
      MultiDayTrip(
        tripId: json['tripId'] as int,
        title: readString(json['title']),
        startDate: startDate,
        dayCount: json['dayCount'] as int,
        timeZoneId: json['timeZoneId'] as String,
        budgetVnd: readDouble(json['budgetVnd']),
        lodging: _place(json['lodging']),
        days: [for (final day in days) _day(day)],
        unplacedPlaces: [
          for (final place in json['unplacedPlaces'] as List? ?? const [])
            ?_place(place),
        ],
      ),
    );
  }

  final MultiDayTrip _trip;

  MultiDayTrip toEntity() => _trip;

  static TripDaySummary _day(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid trip day.');
    }
    final date = _date(value['date']);
    if (value['dayNo'] is! int ||
        value['itineraryId'] is! int ||
        value['status'] is! String ||
        date == null) {
      throw const FormatException('Invalid trip day.');
    }
    return TripDaySummary(
      dayNo: value['dayNo'] as int,
      date: date,
      itineraryId: value['itineraryId'] as int,
      schedulingRequestId: readInt(value['schedulingRequestId']) ?? 0,
      status: value['status'] as String,
      validFrom: _instant(value['validFrom']),
      validTo: _instant(value['validTo']),
      lateMinutes: readInt(value['lateMinutes']) ?? 0,
      totalEstimatedCost: readDouble(value['totalEstimatedCost']) ?? 0,
      stopCount: readInt(value['stopCount']) ?? 0,
    );
  }

  static TripPlace? _place(Object? value) {
    if (value is! Map) return null;
    final poiId = value['poiId'];
    final name = value['name'];
    if (poiId is! int || name is! String) return null;
    return TripPlace(poiId: poiId, name: name);
  }

  /// `yyyy-MM-dd` as a UTC midnight, so the calendar day never shifts.
  static DateTime? _date(Object? value) {
    if (value is! String) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

  static DateTime? _instant(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toUtc() : null;
}
