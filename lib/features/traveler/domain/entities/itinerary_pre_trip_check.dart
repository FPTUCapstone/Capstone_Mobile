import 'package:equatable/equatable.dart';

/// One risk on one stop, worded by the backend. [text] is shown as given.
final class PreTripRisk extends Equatable {
  const PreTripRisk({required this.code, required this.text});

  static const stormCode = 'pre_trip.storm';

  /// `pre_trip.storm`, `pre_trip.poi_inactive` or `pre_trip.poi_closed`.
  final String code;
  final String text;

  @override
  List<Object?> get props => [code, text];
}

final class PreTripStopRisk extends Equatable {
  const PreTripStopRisk({
    required this.itineraryItemId,
    required this.poiId,
    required this.name,
    required this.risks,
  });

  final int itineraryItemId;
  final int poiId;
  final String name;
  final List<PreTripRisk> risks;

  /// A storm at an outdoor stop: an indoor place is the alternative.
  bool get hasStorm => risks.any((risk) => risk.code == PreTripRisk.stormCode);

  /// The place is closed at the planned time or no longer active.
  bool get hasClosure =>
      risks.any((risk) => risk.code != PreTripRisk.stormCode);

  @override
  List<Object?> get props => [itineraryItemId, poiId, name, risks];
}

/// TM-234: weather and closure risks of the itinerary version on screen, as the
/// backend computed them. Mobile never judges weather or opening hours itself.
final class ItineraryPreTripCheck extends Equatable {
  const ItineraryPreTripCheck({
    required this.itineraryId,
    required this.date,
    required this.weatherAvailable,
    required this.stops,
  });

  final int itineraryId;

  /// Local trip date `yyyy-MM-dd`; `null` when nothing was checked.
  final String? date;

  /// `false`: the forecast could not be used, only closures were checked.
  final bool weatherAvailable;

  /// Only the stops with at least one risk.
  final List<PreTripStopRisk> stops;

  @override
  List<Object?> get props => [itineraryId, date, weatherAvailable, stops];
}
