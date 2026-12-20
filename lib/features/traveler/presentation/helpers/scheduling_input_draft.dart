import 'package:flutter/material.dart' show TimeOfDay;
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/scheduling_input.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';

/// The form draft that plans a saved input again (F07).
CreateItineraryDraft draftFromSchedulingInput(SchedulingInput input) {
  final startAt = planningWallClockNow(input.startAtUtc);
  final endAt = startAt.add(Duration(minutes: input.availableMinutes));

  // The form holds places, so a point that is not a catalog place gets one with
  // no id of its own.
  SelectablePoi asPoi(SchedulingInputLocation place, String fallback) =>
      input.mandatoryPois.where((poi) => poi.id == place.poiId).firstOrNull ??
      SelectablePoi(
        id: place.poiId ?? 0,
        name: place.name ?? fallback,
        latitude: place.latitude,
        longitude: place.longitude,
        averageVisitDurationMinutes: 60,
        openingHoursKnown: false,
        hasShelter: false,
      );

  final budget = input.budgetVnd;
  final lodging = input.lodging;
  return (
    startLocation: DeviceLocation(
      latitude: input.start.latitude,
      longitude: input.start.longitude,
    ),
    startLabel: input.start.name ?? 'Điểm xuất phát đã chọn',
    explorationPoi: asPoi(input.exploration, 'Khu vực đã chọn'),
    endPoi: switch (input.endPoi) {
      final end? => asPoi(end, 'Điểm kết thúc đã chọn'),
      null => null,
    },
    mandatoryPois: List.of(input.mandatoryPois),
    startAt: startAt,
    endTime: TimeOfDay(hour: endAt.hour, minute: endAt.minute),
    availableMinutes: input.availableMinutes,
    durationError: null,
    transportMode: input.transportMode,
    restPreference: input.restPreference,
    returnToStart: input.returnToStart,
    searchRadiusKm: input.searchRadiusKm,
    lunchBreak: input.lunchBreak,
    budgetText: budget == null ? '' : budget.toStringAsFixed(0),
    budgetVnd: budget,
    budgetError: null,
    dayCount: input.tripDays.isEmpty ? 1 : input.tripDays.length,
    tripTitle: input.tripTitle ?? '',
    dayHours: List.of(input.tripDays),
    lodgingPoi: lodging?.poiId == null
        ? null
        : TripPlace(
            poiId: lodging!.poiId!,
            name: lodging.name ?? 'Nơi ở đã chọn',
          ),
  );
}
