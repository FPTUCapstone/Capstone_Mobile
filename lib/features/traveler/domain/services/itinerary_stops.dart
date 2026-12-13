import 'package:trip_mate_mobile/core/utils/trip_time_format.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';

/// Builds the `stops` list for an itinerary edit from the current version, so
/// every edit (leg transport, add, replace, remove, reorder) keeps the other
/// legs as they are.
abstract final class ItineraryStops {
  static const lunchBreakLabel = 'Nghỉ ăn trưa';

  static bool isLunchBreak(ItineraryDetailItem item) =>
      item.itemKind == ItineraryItemKind.rest &&
      item.poiId == null &&
      item.recommendationReason?.trim() == lunchBreakLabel;

  /// The visit stops in order, each with its own outgoing transport: the mode
  /// of the leg that leaves it, i.e. the next item's (visit or break)
  /// `transportModeFromPrevious`, as stored per visit by the backend.
  static List<ItineraryStop> current(ItineraryDetail detail) {
    final items = detail.items;
    final visits = detail.visitItems;
    return [
      for (var i = 0; i < visits.length; i++)
        ItineraryStop(
          poiId: visits[i].poiId!,
          transportModeToNext: i + 1 < visits.length
              ? _outgoingMode(items, visits[i])
              : null,
          stayMinutes: visits[i].isStayCustom
              ? visits[i].stayDurationMinutes
              : null,
        ),
    ];
  }

  static TransportMode? _outgoingMode(
    List<ItineraryDetailItem> items,
    ItineraryDetailItem visit,
  ) {
    final index = items.indexOf(visit);
    return index >= 0 && index + 1 < items.length
        ? items[index + 1].transportModeFromPrevious
        : null;
  }

  /// Sets the transport of the leg that reaches [toPoiId].
  static List<ItineraryStop> withLegMode(
    List<ItineraryStop> stops, {
    required int toPoiId,
    required TransportMode mode,
  }) {
    final target = stops.indexWhere((stop) => stop.poiId == toPoiId);
    if (target <= 0) return List.unmodifiable(stops);
    return List.unmodifiable([
      for (var i = 0; i < stops.length; i++)
        i == target - 1 ? stops[i].withMode(mode) : stops[i],
    ]);
  }

  static List<ItineraryStop> withStayMinutes(
    List<ItineraryStop> stops,
    Map<int, int> stayOverrides,
  ) => List.unmodifiable([
    for (final stop in stops)
      stop.withStayMinutes(stayOverrides[stop.poiId] ?? stop.stayMinutes),
  ]);

  /// Adds [poiId] right after [afterPoiId] (at the end when not found). The
  /// new stop leaves with the trip default transport.
  static List<ItineraryStop> insertAfter(
    List<ItineraryStop> stops, {
    required int afterPoiId,
    required int poiId,
  }) {
    final index = stops.indexWhere((stop) => stop.poiId == afterPoiId);
    final position = index < 0 ? stops.length : index + 1;
    return List.unmodifiable([
      ...stops.take(position),
      ItineraryStop(poiId: poiId),
      ...stops.skip(position),
    ]);
  }

  /// Inserts opt-in corridor fill suggestions at their recommended indices,
  /// processing highest index first so earlier insertions stay aligned.
  static List<ItineraryStop> insertFillSuggestions(
    List<ItineraryStop> stops,
    List<({int poiId, int? insertIndex})> additions,
  ) {
    final existingIds = {for (final stop in stops) stop.poiId};
    final seen = <int>{};
    final pending = <({int poiId, int index, int order})>[];
    for (var i = 0; i < additions.length; i++) {
      final entry = additions[i];
      if (existingIds.contains(entry.poiId) || !seen.add(entry.poiId)) {
        continue;
      }
      final clamped = (entry.insertIndex ?? stops.length).clamp(
        0,
        stops.length,
      );
      pending.add((poiId: entry.poiId, index: clamped, order: i));
    }

    pending.sort((a, b) {
      final byIndex = b.index.compareTo(a.index);
      return byIndex != 0 ? byIndex : b.order.compareTo(a.order);
    });

    final next = List<ItineraryStop>.from(stops);
    for (final item in pending) {
      final legMode = item.index > 0
          ? next[item.index - 1].transportModeToNext
          : null;
      next.insert(
        item.index,
        ItineraryStop(poiId: item.poiId, transportModeToNext: legMode),
      );
    }

    return List.unmodifiable([
      for (var i = 0; i < next.length; i++)
        i == next.length - 1 ? next[i].withMode(null) : next[i],
    ]);
  }

  /// Swaps [oldPoiId] for [newPoiId] at the same position and leg transport.
  static List<ItineraryStop> replace(
    List<ItineraryStop> stops, {
    required int oldPoiId,
    required int newPoiId,
  }) => List.unmodifiable([
    for (final stop in stops)
      stop.poiId == oldPoiId
          ? ItineraryStop(
              poiId: newPoiId,
              transportModeToNext: stop.transportModeToNext,
            )
          : stop,
  ]);

  static List<ItineraryStop> remove(List<ItineraryStop> stops, int poiId) {
    final remaining = stops.where((stop) => stop.poiId != poiId).toList();
    return List.unmodifiable([
      for (var i = 0; i < remaining.length; i++)
        i == remaining.length - 1 ? remaining[i].withMode(null) : remaining[i],
    ]);
  }

  /// Puts the stops in [orderedPoiIds] order (dropping the others). A stop
  /// keeps its leg transport only when it still leads to the same next stop.
  static List<ItineraryStop> reorder(
    List<ItineraryStop> stops,
    List<int> orderedPoiIds,
  ) {
    final nextOf = <int, int?>{
      for (var i = 0; i < stops.length; i++)
        stops[i].poiId: i + 1 < stops.length ? stops[i + 1].poiId : null,
    };
    final modeOf = {
      for (final stop in stops) stop.poiId: stop.transportModeToNext,
    };
    final stayOf = {for (final stop in stops) stop.poiId: stop.stayMinutes};
    return List.unmodifiable([
      for (var i = 0; i < orderedPoiIds.length; i++)
        ItineraryStop(
          poiId: orderedPoiIds[i],
          transportModeToNext:
              i + 1 < orderedPoiIds.length &&
                  nextOf[orderedPoiIds[i]] == orderedPoiIds[i + 1]
              ? modeOf[orderedPoiIds[i]]
              : null,
          stayMinutes: stayOf[orderedPoiIds[i]],
        ),
    ]);
  }

  /// Minutes each stop present in both versions moved (positive = later).
  /// Stops whose arrival did not change are left out.
  static Map<int, int> arrivalShifts(
    ItineraryDetail before,
    ItineraryDetail after,
  ) {
    final previous = {
      for (final item in before.visitItems) item.poiId!: item.plannedArrival,
    };
    final shifts = <int, int>{};
    for (final item in after.visitItems) {
      final old = previous[item.poiId];
      if (old == null) continue;
      final minutes = item.plannedArrival.difference(old).inMinutes;
      if (minutes != 0) shifts[item.poiId!] = minutes;
    }
    return shifts;
  }

  /// The visit after which a "lunch?" card belongs: the trip covers
  /// 11:00–13:30 (Vietnam time), no restaurant or planned lunch break is
  /// present, and this stop's departure is the closest to 12:00.
  static int? lunchSlotAfterItemId(ItineraryDetail detail) {
    final visits = detail.visitItems;
    if (visits.isEmpty ||
        visits.any((item) => item.isFood) ||
        detail.items.any(isLunchBreak)) {
      return null;
    }
    final start = detail.validFrom ?? detail.items.first.plannedArrival;
    final end = detail.validTo ?? detail.items.last.plannedDeparture;
    final noon = _coveredNoon(start, end);
    if (noon == null) return null;
    var best = visits.first;
    for (final item in visits.skip(1)) {
      if (item.plannedDeparture.difference(noon).abs() <
          best.plannedDeparture.difference(noon).abs()) {
        best = item;
      }
    }
    return best.itemId;
  }

  /// 12:00 (as a UTC instant) of the first trip day whose 11:00–13:30 lies
  /// inside [start]–[end].
  static DateTime? _coveredNoon(DateTime start, DateTime end) {
    final local = tripLocalTime(start);
    var dayStart = DateTime.utc(local.year, local.month, local.day);
    while (true) {
      final lunchFrom = dayStart
          .add(const Duration(hours: 11))
          .subtract(vietnamOffset);
      final lunchTo = dayStart
          .add(const Duration(hours: 13, minutes: 30))
          .subtract(vietnamOffset);
      if (lunchFrom.isAfter(end)) return null;
      if (!lunchFrom.isBefore(start) && !lunchTo.isAfter(end)) {
        return dayStart.add(const Duration(hours: 12)).subtract(vietnamOffset);
      }
      dayStart = dayStart.add(const Duration(days: 1));
    }
  }
}
