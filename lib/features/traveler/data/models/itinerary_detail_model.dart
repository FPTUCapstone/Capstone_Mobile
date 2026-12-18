import 'package:trip_mate_mobile/features/poi/data/models/cost_kind_json.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/json_readers.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/shared/formatters/address_format.dart';

final class ItineraryDetailModel {
  const ItineraryDetailModel(this._json);

  factory ItineraryDetailModel.fromJson(Map<String, dynamic> json) {
    if (json['itineraryId'] is! int ||
        json['schedulingRequestId'] is! int ||
        json['version'] is! int ||
        json['status'] is! String ||
        json['canManage'] is! bool ||
        json['totalDurationMinutes'] is! int ||
        json['items'] is! List) {
      throw const FormatException('Invalid itinerary detail response.');
    }
    return ItineraryDetailModel(json);
  }

  final Map<String, dynamic> _json;

  ItineraryDetail toEntity() => ItineraryDetail(
    itineraryId: _json['itineraryId'] as int,
    schedulingRequestId: _json['schedulingRequestId'] as int,
    title: _json['title'] as String?,
    version: _json['version'] as int,
    status: _json['status'] as String,
    validFrom: _date(_json['validFrom']),
    validTo: _date(_json['validTo']),
    canManage: _json['canManage'] as bool,
    totalEstimatedCost: (_json['totalEstimatedCost'] as num?)?.toDouble() ?? 0,
    totalDurationMinutes: _json['totalDurationMinutes'] as int,
    items: (_json['items'] as List)
        .map((item) => _item(item as Map<String, dynamic>))
        .toList(growable: false),
    bookedServices: (_json['bookedServices'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(
          (service) => (
            id: service['id'] as int,
            serviceName: service['serviceName'] as String,
            startsAt: DateTime.parse(service['startAtUtc'] as String),
            quantity: service['quantity'] as int,
            status: service['status'] as String,
          ),
        )
        .toList(growable: false),
    // Older Backends omit it; absent means nobody is navigating.
    isNavigationInProgress: _json['isNavigationInProgress'] == true,
    transportMode: parseTransportMode(_json['transportMode']),
    startLocation: _location(_json['startLocation']),
    endLocation: _location(_json['endLocation']),
    budgetVnd: readDouble(_json['budgetVnd']),
    provenance: _provenance(_json['provenance']),
    initialLeg: parseBoundaryLeg(_json['initialLeg']),
    returnLeg: parseBoundaryLeg(_json['returnLeg']),
    overflow: _overflow(_json['overflow']),
    tripId: readInt(_json['tripId']),
    dayNo: readInt(_json['dayNo']),
    dayCount: readInt(_json['dayCount']),
  );

  ItineraryDetailItem _item(Map<String, dynamic> json) {
    final arrival = _date(json['plannedArrival']);
    final departure = _date(json['plannedDeparture']);
    final kind = switch (json['kind']) {
      'Visit' => ItineraryItemKind.visit,
      'Rest' => ItineraryItemKind.rest,
      _ => throw const FormatException('Invalid itinerary detail item kind.'),
    };
    if (json['itemId'] is! int ||
        json['sequenceNo'] is! int ||
        json['stayDurationMinutes'] is! int ||
        json['isMandatory'] is! bool ||
        json['isUnavailable'] is! bool ||
        arrival == null ||
        departure == null) {
      throw const FormatException('Invalid itinerary detail item.');
    }
    return ItineraryDetailItem(
      itemId: json['itemId'] as int,
      sequenceNo: json['sequenceNo'] as int,
      poiId: json['poiId'] as int?,
      poiName: json['poiName'] as String?,
      category: json['category'] as String?,
      itemKind: kind,
      plannedArrival: arrival,
      plannedDeparture: departure,
      travelDurationFromPreviousMinutes:
          json['travelDurationFromPreviousMinutes'] as int?,
      stayDurationMinutes: json['stayDurationMinutes'] as int,
      estimatedCost: (json['estimatedCost'] as num?)?.toDouble(),
      isMandatory: json['isMandatory'] as bool,
      recommendationReason: json['recommendationReason'] as String?,
      friendlyExplanation: json['friendlyExplanation'] as String?,
      isUnavailable: json['isUnavailable'] as bool,
      travelDistanceFromPreviousMeters: readInt(
        json['travelDistanceFromPreviousMeters'],
      ),
      transportModeFromPrevious: parseTransportMode(
        json['transportModeFromPrevious'],
      ),
      costKind: parseCostKind(json['costKind']),
      address: switch (json['address']) {
        final String address => withoutPostcode(address),
        _ => null,
      },
      latitude: readDouble(json['latitude']),
      longitude: readDouble(json['longitude']),
      isStayCustom: json['isStayCustom'] == true,
      addedByFill: json['addedByFill'] == true,
      thumbnailUrl: json['thumbnailUrl'] as String?,
    );
  }

  ItineraryOverflow? _overflow(Object? value) {
    if (value is! Map) return null;
    final windowEndRaw = value['windowEndUtc'];
    final lateRaw = value['lateMinutes'];
    if (windowEndRaw is! String || lateRaw is! int || lateRaw < 0) return null;
    final windowEnd = DateTime.tryParse(windowEndRaw)?.toUtc();
    if (windowEnd == null) return null;
    final plannedRaw = value['plannedReturnUtc'];
    DateTime? plannedReturn;
    if (plannedRaw != null) {
      if (plannedRaw is! String) return null;
      plannedReturn = DateTime.tryParse(plannedRaw)?.toUtc();
      if (plannedReturn == null) return null;
    }
    final rawUnplaced = value['unplacedPoiIds'];
    if (rawUnplaced is! List) return null;
    final unplaced = <int>[];
    for (final entry in rawUnplaced) {
      if (entry is! int || entry <= 0) return null;
      unplaced.add(entry);
    }
    return ItineraryOverflow(
      windowEndUtc: windowEnd,
      plannedReturnUtc: plannedReturn,
      lateMinutes: lateRaw,
      unplacedPoiIds: List.unmodifiable(unplaced),
    );
  }

  /// Missing on older backends and older itineraries; a malformed value is
  /// ignored rather than failing the whole page.
  ScheduleProvenance? _provenance(Object? value) {
    if (value is! Map) return null;
    final outcome = value['solverOutcome'];
    if (outcome is! String) return null;
    final kind = value['solverKind'];
    final mode = value['objectiveMode'];
    final completed = value['searchCompleted'];
    return ScheduleProvenance(
      solverOutcome: outcome,
      solverKind: kind is String ? kind : null,
      objectiveMode: mode is String ? mode : null,
      searchCompleted: completed is bool ? completed : null,
      timeOfDayRefined: value['timeOfDayRefined'] == true,
    );
  }

  ItineraryLocation? _location(Object? value) {
    if (value is! Map) return null;
    final latitude = readDouble(value['latitude']);
    final longitude = readDouble(value['longitude']);
    if (latitude == null || longitude == null) return null;
    final address = value['address'];
    final name = value['name'];
    return ItineraryLocation(
      latitude: latitude,
      longitude: longitude,
      address: address is String ? withoutPostcode(address) : null,
      name: name is String ? withoutPostcode(name) : null,
    );
  }

  DateTime? _date(dynamic value) {
    if (value == null) return null;
    if (value is! String) {
      throw const FormatException('Invalid itinerary date.');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) throw const FormatException('Invalid itinerary date.');
    return parsed.toUtc();
  }
}
