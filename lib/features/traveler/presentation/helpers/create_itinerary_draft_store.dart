import 'package:flutter/material.dart' show TimeOfDay;
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';

/// What the Traveler entered on the planning page.
typedef CreateItineraryDraft = ({
  DeviceLocation? startLocation,
  String? startLabel,
  SelectablePoi? explorationPoi,
  SelectablePoi? endPoi,
  List<SelectablePoi> mandatoryPois,
  DateTime startAt,
  TimeOfDay endTime,
  int? availableMinutes,
  String? durationError,
  TransportMode transportMode,
  RestPreference restPreference,
  bool returnToStart,
  double searchRadiusKm,
  bool lunchBreak,
  String budgetText,
  double? budgetVnd,
  String? budgetError,
});

/// Keeps the planning draft in memory while the app runs; cleared on sign out.
final class CreateItineraryDraftStore {
  CreateItineraryDraft? draft;

  void clear() => draft = null;
}
