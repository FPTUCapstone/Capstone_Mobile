import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

/// Longest title / start location name the Backend accepts.
const tripTextMaxLength = 200;

/// A place named by a trip: the lodging or a chosen place left unplaced.
final class TripPlace extends Equatable {
  const TripPlace({required this.poiId, required this.name});

  final int poiId;
  final String name;

  @override
  List<Object?> get props => [poiId, name];
}

/// One day of a trip with its current itinerary version (`GET /trips/{id}`).
final class TripDaySummary extends Equatable {
  const TripDaySummary({
    required this.dayNo,
    required this.date,
    required this.itineraryId,
    required this.schedulingRequestId,
    required this.status,
    required this.lateMinutes,
    required this.totalEstimatedCost,
    required this.stopCount,
    this.validFrom,
    this.validTo,
  });

  final int dayNo;
  final DateTime date;
  final int itineraryId;
  final int schedulingRequestId;
  final String status;
  final DateTime? validFrom;
  final DateTime? validTo;

  /// Above zero the day is an over-time draft: its chosen places need more
  /// time than its hours.
  final int lateMinutes;
  final double totalEstimatedCost;
  final int stopCount;

  bool get isDraft => status == 'Draft';
  bool get isOverTime => lateMinutes > 0;

  @override
  List<Object?> get props => [
    dayNo,
    date,
    itineraryId,
    schedulingRequestId,
    status,
    validFrom,
    validTo,
    lateMinutes,
    totalEstimatedCost,
    stopCount,
  ];
}

/// A trip of two to four days; every day is a normal itinerary.
final class MultiDayTrip extends Equatable {
  const MultiDayTrip({
    required this.tripId,
    required this.startDate,
    required this.dayCount,
    required this.timeZoneId,
    required this.days,
    this.title,
    this.budgetVnd,
    this.lodging,
    this.unplacedPlaces = const [],
  });

  final int tripId;
  final String? title;
  final DateTime startDate;
  final int dayCount;
  final String timeZoneId;
  final double? budgetVnd;
  final TripPlace? lodging;
  final List<TripDaySummary> days;

  /// Chosen places that are on no day.
  final List<TripPlace> unplacedPlaces;

  TripDaySummary? dayOf(int itineraryId) {
    for (final day in days) {
      if (day.itineraryId == itineraryId) return day;
    }
    return null;
  }

  @override
  List<Object?> get props => [
    tripId,
    title,
    startDate,
    dayCount,
    timeZoneId,
    budgetVnd,
    lodging,
    days,
    unplacedPlaces,
  ];
}

/// Start and end of one day, in minutes after midnight (kept free of Flutter's
/// `TimeOfDay` so the domain stays independent).
final class TripDayHours extends Equatable {
  const TripDayHours({required this.startMinutes, required this.endMinutes});

  /// The Backend default for a day without hours: 08:00 to 20:00.
  static const standard = TripDayHours(startMinutes: 480, endMinutes: 1200);

  final int startMinutes;
  final int endMinutes;

  int get durationMinutes => endMinutes - startMinutes;

  /// 1 to 16 hours, ending the same day.
  bool get isValid =>
      startMinutes >= 0 &&
      endMinutes <= 24 * 60 &&
      durationMinutes >= minAvailableMinutes &&
      durationMinutes <= maxAvailableMinutes;

  static String _clock(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'startTime': _clock(startMinutes),
    'endTime': _clock(endMinutes),
  };

  @override
  List<Object?> get props => [startMinutes, endMinutes];
}

/// The start date of a multi-day trip: [selected] while day 1 has not begun at
/// [now], otherwise the first later day whose day 1 start is still ahead. The
/// time of day of [selected] is kept; day 1 starts at [day1].
DateTime firstTripStartDate({
  required DateTime selected,
  required TripDayHours day1,
  required DateTime now,
}) {
  DateTime startOf(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day, 0, day1.startMinutes);
  var date = selected;
  if (startOf(date).isBefore(now)) {
    date = DateTime.utc(now.year, now.month, now.day, date.hour, date.minute);
    if (startOf(date).isBefore(now)) {
      date = date.add(const Duration(days: 1));
    }
  }
  return date;
}

/// Immutable contract for one `POST /api/v1/trips` attempt.
final class CreateTripRequest extends Equatable {
  const CreateTripRequest({
    required this.startDate,
    required this.days,
    required this.timeZoneId,
    required this.startLatitude,
    required this.startLongitude,
    required this.explorationLatitude,
    required this.explorationLongitude,
    required this.searchRadiusKm,
    required this.transportMode,
    required this.restPreference,
    required this.mandatoryPoiIds,
    this.title,
    this.startLocationName,
    this.endPoiId,
    this.lodgingPoiId,
    this.budgetVnd,
    this.allowShorterVisits = false,
    this.lunchBreak = false,
  });

  final String? title;

  /// Only the year, month and day are used.
  final DateTime startDate;
  final List<TripDayHours> days;
  final String timeZoneId;
  final double startLatitude;
  final double startLongitude;
  final String? startLocationName;
  final double explorationLatitude;
  final double explorationLongitude;
  final double searchRadiusKm;
  final int? endPoiId;
  final int? lodgingPoiId;
  final TransportMode transportMode;
  final double? budgetVnd;
  final List<int> mandatoryPoiIds;
  final RestPreference restPreference;
  final bool allowShorterVisits;
  final bool lunchBreak;

  static String? _text(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.length <= tripTextMaxLength
        ? trimmed
        : trimmed.substring(0, tripTextMaxLength);
  }

  String? get normalizedTitle => _text(title);
  String? get normalizedStartLocationName => _text(startLocationName);

  List<int> get normalizedMandatoryPoiIds =>
      List.unmodifiable({...mandatoryPoiIds}.toList()..sort());

  String get startDateText =>
      '${startDate.year.toString().padLeft(4, '0')}-'
      '${startDate.month.toString().padLeft(2, '0')}-'
      '${startDate.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'title': normalizedTitle,
    'startDate': startDateText,
    'days': [for (final day in days) day.toJson()],
    'timeZoneId': timeZoneId,
    'startLatitude': startLatitude,
    'startLongitude': startLongitude,
    'startLocationName': normalizedStartLocationName,
    'explorationLatitude': explorationLatitude,
    'explorationLongitude': explorationLongitude,
    'searchRadiusKm': searchRadiusKm,
    'endPoiId': endPoiId,
    'lodgingPoiId': lodgingPoiId,
    'transportMode': transportModeApiName(transportMode),
    'budgetVnd': budgetVnd,
    'mandatoryPoiIds': normalizedMandatoryPoiIds,
    'restPreference': restPreferenceApiName(restPreference),
    'allowShorterVisits': allowShorterVisits,
    'lunchBreak': lunchBreak,
  };

  @override
  List<Object?> get props => [
    normalizedTitle,
    startDateText,
    days,
    timeZoneId,
    startLatitude,
    startLongitude,
    normalizedStartLocationName,
    explorationLatitude,
    explorationLongitude,
    searchRadiusKm,
    endPoiId,
    lodgingPoiId,
    transportMode,
    budgetVnd,
    normalizedMandatoryPoiIds,
    restPreference,
    allowShorterVisits,
    lunchBreak,
  ];
}
