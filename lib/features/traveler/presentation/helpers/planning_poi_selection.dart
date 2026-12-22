import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';

/// Pure state & transitions for primary exploration POI and mandatory POIs.
final class PlanningPoiSelection {
  const PlanningPoiSelection({
    this.explorationPoi,
    this.mandatoryPois = const [],
    this.searchOriginIds = const {},
    this.maxCount = maxMandatoryPois,
  });

  static const int maxMandatoryPois = 6;

  final SelectablePoi? explorationPoi;
  final List<SelectablePoi> mandatoryPois;

  /// IDs added from the Search tab so reopening Favorites preserves them.
  final Set<int> searchOriginIds;

  /// Active cap on [mandatoryPois] (`6 * dayCount` for multi-day trips).
  final int maxCount;

  bool get isFull => mandatoryPois.length >= maxCount;

  List<SelectablePoi> get favoriteOriginPois => mandatoryPois
      .where((p) => !searchOriginIds.contains(p.id))
      .toList(growable: false);

  int get maxFavoritesForExploration =>
      (maxCount -
              mandatoryPois.where((p) => searchOriginIds.contains(p.id)).length)
          .clamp(0, maxCount);

  int get remainingSlots =>
      (maxCount - mandatoryPois.length).clamp(0, maxCount);

  /// Updates [maxCount] (e.g. when reducing trip days). When [mandatoryPois]
  /// exceeds [newMax], excess stops are dropped while prioritizing keeping
  /// [explorationPoi].
  ({PlanningPoiSelection selection, int droppedCount}) withMaxMandatoryPois(
    int newMax,
  ) {
    final limit = newMax < 1 ? 1 : newMax;
    if (mandatoryPois.length <= limit) {
      return (
        selection: PlanningPoiSelection(
          explorationPoi: explorationPoi,
          mandatoryPois: mandatoryPois,
          searchOriginIds: searchOriginIds,
          maxCount: limit,
        ),
        droppedCount: 0,
      );
    }
    final primary = explorationPoi;
    final primaryIndex = primary == null
        ? -1
        : mandatoryPois.indexWhere((item) => item.id == primary.id);
    final List<SelectablePoi> kept;
    if (primaryIndex >= limit) {
      kept = [...mandatoryPois.take(limit - 1), mandatoryPois[primaryIndex]];
    } else {
      kept = mandatoryPois.take(limit).toList(growable: false);
    }
    final keptIds = {for (final item in kept) item.id};
    final nextPrimary = primary != null && keptIds.contains(primary.id)
        ? primary
        : (kept.isNotEmpty ? kept.first : null);
    return (
      selection: PlanningPoiSelection(
        explorationPoi: nextPrimary,
        mandatoryPois: List.unmodifiable(kept),
        searchOriginIds: searchOriginIds.where(keptIds.contains).toSet(),
        maxCount: limit,
      ),
      droppedCount: mandatoryPois.length - kept.length,
    );
  }

  /// Removes a POI by its ID; if it was primary, promotes the next item.
  PlanningPoiSelection removeMandatoryById(int poiId) {
    final match = mandatoryPois.where((item) => item.id == poiId).firstOrNull;
    if (match == null) return this;
    return removeMandatory(match);
  }

  /// Adds one POI from Search (or quick suggestion) per spec section 3a.
  PlanningPoiSelection addSingle(
    SelectablePoi poi, {
    required bool fromSearch,
  }) {
    if (mandatoryPois.any((item) => item.id == poi.id) || isFull) {
      return this;
    }
    return PlanningPoiSelection(
      explorationPoi: explorationPoi ?? poi,
      mandatoryPois: [...mandatoryPois, poi],
      searchOriginIds: fromSearch
          ? {...searchOriginIds, poi.id}
          : searchOriginIds,
      maxCount: maxCount,
    );
  }

  /// "Đổi" on "Khu vực khám phá": the new place takes the main place's seat, so
  /// the count never changes and it also works when the list is full. A place
  /// already in the list only becomes the main one (BUG-05).
  PlanningPoiSelection replacePrimary(SelectablePoi poi) {
    if (mandatoryPois.any((item) => item.id == poi.id)) return setPrimary(poi);
    final oldId = explorationPoi?.id;
    if (!mandatoryPois.any((item) => item.id == oldId)) {
      return PlanningPoiSelection(
        mandatoryPois: mandatoryPois,
        searchOriginIds: searchOriginIds,
        maxCount: maxCount,
      ).addSingle(poi, fromSearch: true);
    }
    return PlanningPoiSelection(
      explorationPoi: poi,
      mandatoryPois: [
        for (final item in mandatoryPois) item.id == oldId ? poi : item,
      ],
      searchOriginIds: {...searchOriginIds.where((id) => id != oldId), poi.id},
      maxCount: maxCount,
    );
  }

  /// Applies multi-selected favorites from the "Khu vực khám phá" sheet.
  PlanningPoiSelection applyExplorationFavorites(
    List<SelectablePoi> pickedFavorites,
  ) {
    final pickedIds = {for (final p in pickedFavorites) p.id};
    final keptSearch = mandatoryPois
        .where(
          (p) => searchOriginIds.contains(p.id) && !pickedIds.contains(p.id),
        )
        .toList(growable: false);
    final combined = [
      ...pickedFavorites,
      ...keptSearch,
    ].take(maxCount).toList(growable: false);
    final keptPrimary =
        explorationPoi != null &&
        combined.any((p) => p.id == explorationPoi!.id);
    return PlanningPoiSelection(
      explorationPoi: keptPrimary
          ? explorationPoi
          : (combined.isNotEmpty ? combined.first : null),
      mandatoryPois: combined,
      searchOriginIds: {for (final p in keptSearch) p.id},
      maxCount: maxCount,
    );
  }

  /// Appends multi-selected favorites from the "Điểm nhất định ghé" sheet.
  PlanningPoiSelection appendMandatoryFavorites(
    List<SelectablePoi> pickedFavorites,
  ) {
    final next = List<SelectablePoi>.from(mandatoryPois);
    for (final poi in pickedFavorites) {
      if (next.length >= maxCount) break;
      if (next.any((item) => item.id == poi.id)) continue;
      next.add(poi);
    }
    return PlanningPoiSelection(
      explorationPoi: explorationPoi ?? (next.isNotEmpty ? next.first : null),
      mandatoryPois: List.unmodifiable(next),
      searchOriginIds: searchOriginIds,
      maxCount: maxCount,
    );
  }

  /// Promotes an existing mandatory POI to primary without dropping anything.
  PlanningPoiSelection setPrimary(SelectablePoi poi) {
    if (!mandatoryPois.any((item) => item.id == poi.id)) return this;
    return PlanningPoiSelection(
      explorationPoi: poi,
      mandatoryPois: mandatoryPois,
      searchOriginIds: searchOriginIds,
      maxCount: maxCount,
    );
  }

  /// Removes a POI; if it was primary, promotes the next item (or clears).
  PlanningPoiSelection removeMandatory(SelectablePoi poi) {
    final next = mandatoryPois
        .where((item) => item.id != poi.id)
        .toList(growable: false);
    final nextSearchIds = {...searchOriginIds}..remove(poi.id);
    final nextPrimary = explorationPoi?.id == poi.id
        ? (next.isNotEmpty ? next.first : null)
        : explorationPoi;
    return PlanningPoiSelection(
      explorationPoi: nextPrimary,
      mandatoryPois: next,
      searchOriginIds: nextSearchIds,
      maxCount: maxCount,
    );
  }

  /// Drops blocked/infeasible POIs. When none is left the exploration area is
  /// cleared too: planning around the place just dropped would fail the same
  /// way (BUG-07).
  PlanningPoiSelection dropMandatoryIds(Set<int> idsToDrop) {
    if (idsToDrop.isEmpty) return this;
    final next = mandatoryPois
        .where((item) => !idsToDrop.contains(item.id))
        .toList(growable: false);
    final nextSearchIds = {...searchOriginIds}..removeAll(idsToDrop);
    final nextPrimary =
        explorationPoi != null && idsToDrop.contains(explorationPoi!.id)
        ? next.firstOrNull
        : explorationPoi;
    return PlanningPoiSelection(
      explorationPoi: nextPrimary,
      mandatoryPois: next,
      searchOriginIds: nextSearchIds,
      maxCount: maxCount,
    );
  }
}

enum PoiHoursTone { open, amber, closed }

final class PoiHoursBadgeInfo {
  const PoiHoursBadgeInfo({required this.label, required this.tone});

  final String label;
  final PoiHoursTone tone;
}

int? _parseHmMinutes(String? hm) {
  if (hm == null) return null;
  final parts = hm.trim().split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return null;
  }
  return h * 60 + m;
}

String _formatHm(String hm, int minutes) {
  final trimmed = hm.trim();
  if (trimmed.length >= 5) return trimmed.substring(0, 5);
  final h = (minutes ~/ 60).toString().padLeft(2, '0');
  final m = (minutes % 60).toString().padLeft(2, '0');
  return '$h:$m';
}

/// Evaluates Option A opening-hours badge metadata for [poi].
///
/// When both [plannedStartMinutes] and [plannedEndMinutes] are supplied, compares
/// the POI hours against that trip window (`open` = overlaps, `amber` = opens
/// later after the trip ends, `closed` = closed on that day or before trip start).
/// Otherwise falls back to current Vietnam wall-clock time ([nowMinutes] override
/// for tests).
PoiHoursBadgeInfo? evaluatePoiHoursBadge(
  SelectablePoi poi, {
  int? plannedStartMinutes,
  int? plannedEndMinutes,
  int? nowMinutes,
}) {
  if (poi.isClosedToday == true) {
    return const PoiHoursBadgeInfo(
      label: 'Đóng cửa',
      tone: PoiHoursTone.closed,
    );
  }
  final closeMin = _parseHmMinutes(poi.todayCloseTime);
  if (closeMin == null) return null;

  final openMin = _parseHmMinutes(poi.todayOpenTime);
  final closeLabel = _formatHm(poi.todayCloseTime!, closeMin);
  final estimated = poi.hoursEstimated ? ' (ước tính)' : '';
  final rangeLabel =
      (openMin != null && poi.todayOpenTime != null
          ? '${_formatHm(poi.todayOpenTime!, openMin)}–$closeLabel'
          : 'Đóng $closeLabel') +
      estimated;

  if (plannedStartMinutes != null && plannedEndMinutes != null) {
    final effWEnd = plannedEndMinutes <= plannedStartMinutes
        ? plannedEndMinutes + 1440
        : plannedEndMinutes;
    if (openMin != null) {
      final effClose = closeMin <= openMin ? closeMin + 1440 : closeMin;
      if (effClose <= plannedStartMinutes) {
        return PoiHoursBadgeInfo(
          label: '$rangeLabel · Đóng',
          tone: PoiHoursTone.closed,
        );
      }
      if (openMin >= effWEnd) {
        return PoiHoursBadgeInfo(label: rangeLabel, tone: PoiHoursTone.amber);
      }
      return PoiHoursBadgeInfo(label: rangeLabel, tone: PoiHoursTone.open);
    }
    return closeMin <= plannedStartMinutes
        ? PoiHoursBadgeInfo(
            label: '$rangeLabel · Đóng',
            tone: PoiHoursTone.closed,
          )
        : PoiHoursBadgeInfo(label: rangeLabel, tone: PoiHoursTone.open);
  }

  final vnNow = DateTime.now().toUtc().add(const Duration(hours: 7));
  final currentMin = nowMinutes ?? (vnNow.hour * 60 + vnNow.minute);
  if (openMin != null) {
    final isOpenNow = closeMin <= openMin
        ? (currentMin >= openMin || currentMin < closeMin)
        : (currentMin >= openMin && currentMin < closeMin);
    if (isOpenNow) {
      return PoiHoursBadgeInfo(label: rangeLabel, tone: PoiHoursTone.open);
    }
    if (closeMin > openMin && currentMin < openMin) {
      return PoiHoursBadgeInfo(label: rangeLabel, tone: PoiHoursTone.amber);
    }
    return PoiHoursBadgeInfo(
      label: '$rangeLabel · Đóng',
      tone: PoiHoursTone.closed,
    );
  }
  return currentMin >= closeMin
      ? PoiHoursBadgeInfo(
          label: '$rangeLabel · Đóng',
          tone: PoiHoursTone.closed,
        )
      : PoiHoursBadgeInfo(label: rangeLabel, tone: PoiHoursTone.open);
}

/// Judges a place against every day of the trip: it suits the trip when it
/// suits one day (BUG-09).
PoiHoursBadgeInfo? evaluateTripHoursBadge(
  SelectablePoi poi,
  List<TripDayHours> days,
) {
  if (days.isEmpty) return evaluatePoiHoursBadge(poi);
  final badges = [
    for (final day in days)
      evaluatePoiHoursBadge(
        poi,
        plannedStartMinutes: day.startMinutes,
        plannedEndMinutes: day.endMinutes,
      ),
  ];
  return badges.where((b) => b?.tone == PoiHoursTone.open).firstOrNull ??
      badges.where((b) => b?.tone == PoiHoursTone.amber).firstOrNull ??
      badges.first;
}

/// "08:00–17:00" when every day has the same hours.
String? plannedHoursLabel(List<TripDayHours> days) {
  if (days.isEmpty) return null;
  final first = days.first;
  if (days.any((day) => day != first)) return 'theo từng ngày';
  String clock(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
  return '${clock(first.startMinutes)}–${clock(first.endMinutes)}';
}
