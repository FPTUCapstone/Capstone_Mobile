import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';

/// Pure state & transitions for primary exploration POI and mandatory POIs.
final class PlanningPoiSelection {
  const PlanningPoiSelection({
    this.explorationPoi,
    this.mandatoryPois = const [],
    this.searchOriginIds = const {},
  });

  static const int maxMandatoryPois = 6;

  final SelectablePoi? explorationPoi;
  final List<SelectablePoi> mandatoryPois;

  /// IDs added from the Search tab so reopening Favorites preserves them.
  final Set<int> searchOriginIds;

  bool get isFull => mandatoryPois.length >= maxMandatoryPois;

  List<SelectablePoi> get favoriteOriginPois => mandatoryPois
      .where((p) => !searchOriginIds.contains(p.id))
      .toList(growable: false);

  int get maxFavoritesForExploration =>
      (maxMandatoryPois -
              mandatoryPois.where((p) => searchOriginIds.contains(p.id)).length)
          .clamp(0, maxMandatoryPois);

  int get remainingSlots =>
      (maxMandatoryPois - mandatoryPois.length).clamp(0, maxMandatoryPois);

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
    ].take(maxMandatoryPois).toList(growable: false);
    final keptPrimary =
        explorationPoi != null &&
        combined.any((p) => p.id == explorationPoi!.id);
    return PlanningPoiSelection(
      explorationPoi: keptPrimary
          ? explorationPoi
          : (combined.isNotEmpty ? combined.first : null),
      mandatoryPois: combined,
      searchOriginIds: {for (final p in keptSearch) p.id},
    );
  }

  /// Appends multi-selected favorites from the "Điểm nhất định ghé" sheet.
  PlanningPoiSelection appendMandatoryFavorites(
    List<SelectablePoi> pickedFavorites,
  ) {
    final next = List<SelectablePoi>.from(mandatoryPois);
    for (final poi in pickedFavorites) {
      if (next.length >= maxMandatoryPois) break;
      if (next.any((item) => item.id == poi.id)) continue;
      next.add(poi);
    }
    return PlanningPoiSelection(
      explorationPoi: explorationPoi ?? (next.isNotEmpty ? next.first : null),
      mandatoryPois: List.unmodifiable(next),
      searchOriginIds: searchOriginIds,
    );
  }

  /// Promotes an existing mandatory POI to primary without dropping anything.
  PlanningPoiSelection setPrimary(SelectablePoi poi) {
    if (!mandatoryPois.any((item) => item.id == poi.id)) return this;
    return PlanningPoiSelection(
      explorationPoi: poi,
      mandatoryPois: mandatoryPois,
      searchOriginIds: searchOriginIds,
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
    );
  }

  /// Drops blocked/infeasible POIs while preserving an anchor exploration area
  /// if every mandatory stop was removed.
  PlanningPoiSelection dropMandatoryIds(Set<int> idsToDrop) {
    if (idsToDrop.isEmpty) return this;
    final next = mandatoryPois
        .where((item) => !idsToDrop.contains(item.id))
        .toList(growable: false);
    final nextSearchIds = {...searchOriginIds}..removeAll(idsToDrop);
    final nextPrimary =
        explorationPoi != null && idsToDrop.contains(explorationPoi!.id)
        ? (next.isNotEmpty ? next.first : explorationPoi)
        : explorationPoi;
    return PlanningPoiSelection(
      explorationPoi: nextPrimary,
      mandatoryPois: next,
      searchOriginIds: nextSearchIds,
    );
  }
}
