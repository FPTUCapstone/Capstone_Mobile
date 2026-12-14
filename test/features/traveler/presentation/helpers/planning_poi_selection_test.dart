import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/planning_poi_selection.dart';

SelectablePoi _poi(int id, String name) => SelectablePoi(
  id: id,
  name: name,
  latitude: 16.0 + id * 0.01,
  longitude: 108.2 + id * 0.01,
  averageVisitDurationMinutes: 60,
  openingHoursKnown: true,
  hasShelter: false,
);

void main() {
  final baNa = _poi(1, 'Bà Nà');
  final cauRong = _poi(2, 'Cầu Rồng');
  final hoiAn = _poi(3, 'Hội An');
  final apec = _poi(4, 'Công viên APEC');
  final choHan = _poi(5, 'Chợ Hàn');
  final myKhe = _poi(6, 'Mỹ Khê');
  final linhUng = _poi(7, 'Chùa Linh Ứng');

  test('first selected POI becomes primary explorationPoi', () {
    const empty = PlanningPoiSelection();

    final next = empty.addSingle(baNa, fromSearch: true);

    expect(next.explorationPoi, baNa);
    expect(next.mandatoryPois, [baNa]);
    expect(next.searchOriginIds, {baNa.id});
  });

  test('adding single POI when primary exists appends without changing ★', () {
    final initial = const PlanningPoiSelection().addSingle(
      baNa,
      fromSearch: true,
    );

    final added = initial.addSingle(apec, fromSearch: true);

    expect(added.explorationPoi, baNa);
    expect(added.mandatoryPois, [baNa, apec]);

    // Duplicate is ignored.
    final dup = added.addSingle(baNa, fromSearch: true);
    expect(dup.mandatoryPois, [baNa, apec]);
  });

  test('refuses adding a 7th POI when already at max (6)', () {
    var sel = const PlanningPoiSelection();
    for (final p in [baNa, cauRong, hoiAn, apec, choHan, myKhe]) {
      sel = sel.addSingle(p, fromSearch: false);
    }
    expect(sel.mandatoryPois, hasLength(6));

    final over = sel.addSingle(linhUng, fromSearch: true);

    expect(over.explorationPoi, baNa);
    expect(over.mandatoryPois, hasLength(6));
    expect(over.mandatoryPois.contains(linhUng), isFalse);
  });

  test(
    'applyExplorationFavorites fills primary + mandatory and supports uncheck',
    () {
      const empty = PlanningPoiSelection();

      final picked = empty.applyExplorationFavorites([baNa, cauRong, hoiAn]);
      expect(picked.explorationPoi, baNa);
      expect(picked.mandatoryPois, [baNa, cauRong, hoiAn]);

      // Reopen exploration and uncheck Bà Nà -> Cầu Rồng becomes primary.
      final unchecked = picked.applyExplorationFavorites([cauRong, hoiAn]);
      expect(unchecked.explorationPoi, cauRong);
      expect(unchecked.mandatoryPois, [cauRong, hoiAn]);
    },
  );

  test(
    'applyExplorationFavorites preserves search-selected POIs and existing primary',
    () {
      final withSearch = const PlanningPoiSelection().addSingle(
        apec,
        fromSearch: true,
      );

      final updated = withSearch.applyExplorationFavorites([cauRong, hoiAn]);

      // Existing primary (apec) stays ★, search item is kept, favorites added.
      expect(updated.explorationPoi, apec);
      expect(updated.mandatoryPois, containsAll([apec, cauRong, hoiAn]));
      expect(updated.searchOriginIds, {apec.id});
    },
  );

  test('setPrimary promotes chosen POI without removing old primary', () {
    final sel = const PlanningPoiSelection().applyExplorationFavorites([
      baNa,
      cauRong,
      hoiAn,
    ]);

    final promoted = sel.setPrimary(cauRong);

    expect(promoted.explorationPoi, cauRong);
    expect(promoted.mandatoryPois, [baNa, cauRong, hoiAn]);
  });

  test(
    'removeMandatory promotes next item when ★ removed, clears when empty',
    () {
      final sel = const PlanningPoiSelection().applyExplorationFavorites([
        baNa,
        cauRong,
      ]);

      final afterFirst = sel.removeMandatory(baNa);
      expect(afterFirst.explorationPoi, cauRong);
      expect(afterFirst.mandatoryPois, [cauRong]);

      final afterAll = afterFirst.removeMandatory(cauRong);
      expect(afterAll.explorationPoi, isNull);
      expect(afterAll.mandatoryPois, isEmpty);
    },
  );

  test('appendMandatoryFavorites skips duplicates and respects max 6', () {
    final sel = const PlanningPoiSelection().applyExplorationFavorites([
      baNa,
      cauRong,
      hoiAn,
      apec,
    ]);

    final appended = sel.appendMandatoryFavorites([
      cauRong,
      choHan,
      myKhe,
      linhUng,
    ]);

    expect(appended.explorationPoi, baNa);
    expect(appended.mandatoryPois, [baNa, cauRong, hoiAn, apec, choHan, myKhe]);
  });

  group('evaluatePoiHoursBadge', () {
    SelectablePoi withHours({
      String? open,
      String? close,
      bool? isClosedToday,
    }) => SelectablePoi(
      id: 99,
      name: 'Test POI',
      latitude: 16.0,
      longitude: 108.2,
      averageVisitDurationMinutes: 60,
      openingHoursKnown: true,
      hasShelter: false,
      todayOpenTime: open,
      todayCloseTime: close,
      isClosedToday: isClosedToday,
    );

    test('returns closed badge when closed all day', () {
      final badge = evaluatePoiHoursBadge(
        withHours(isClosedToday: true),
        plannedStartMinutes: 8 * 60,
        plannedEndMinutes: 16 * 60,
      );
      expect(badge?.label, 'Đóng cửa');
      expect(badge?.tone, PoiHoursTone.closed);
    });

    test(
      'evaluates open, amber (after trip end), and closed against trip window',
      () {
        final museum = withHours(open: '07:00:00', close: '17:00:00');
        final nightMarket = withHours(open: '18:00:00', close: '23:30:00');

        final dayMuseum = evaluatePoiHoursBadge(
          museum,
          plannedStartMinutes: 8 * 60,
          plannedEndMinutes: 16 * 60,
        );
        expect(dayMuseum?.label, '07:00–17:00');
        expect(dayMuseum?.tone, PoiHoursTone.open);

        final dayNightMarket = evaluatePoiHoursBadge(
          nightMarket,
          plannedStartMinutes: 8 * 60,
          plannedEndMinutes: 16 * 60,
        );
        expect(dayNightMarket?.label, '18:00–23:30');
        expect(dayNightMarket?.tone, PoiHoursTone.amber);

        final eveningMuseum = evaluatePoiHoursBadge(
          museum,
          plannedStartMinutes: 18 * 60 + 30,
          plannedEndMinutes: 22 * 60,
        );
        expect(eveningMuseum?.label, '07:00–17:00 · Đóng');
        expect(eveningMuseum?.tone, PoiHoursTone.closed);
      },
    );

    test('falls back to nowMinutes when trip window is absent', () {
      final museum = withHours(open: '08:00:00', close: '17:00:00');
      expect(
        evaluatePoiHoursBadge(museum, nowMinutes: 7 * 60)?.tone,
        PoiHoursTone.amber,
      );
      expect(
        evaluatePoiHoursBadge(museum, nowMinutes: 10 * 60)?.tone,
        PoiHoursTone.open,
      );
      final late = evaluatePoiHoursBadge(museum, nowMinutes: 19 * 60);
      expect(late?.tone, PoiHoursTone.closed);
      expect(late?.label, '08:00–17:00 · Đóng');
    });
  });
}
