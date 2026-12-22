import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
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

  group('UC-10 multi-day dynamic POI cap and trimming', () {
    List<SelectablePoi> makePois(int count) => [
      for (var i = 1; i <= count; i++) _poi(i, 'POI $i'),
    ];

    test('supports dynamic cap 6 * dayCount (12 / 18 / 24)', () {
      var sel = const PlanningPoiSelection(maxCount: 12);
      for (final p in makePois(13)) {
        sel = sel.addSingle(p, fromSearch: true);
      }
      expect(sel.mandatoryPois, hasLength(12));
      expect(sel.isFull, isTrue);
      expect(sel.remainingSlots, 0);
    });

    test(
      'withMaxMandatoryPois trims excess stops and prioritizes keeping explorationPoi',
      () {
        final pois = makePois(10);
        // Primary explorationPoi is at index 8 (9th item, beyond new limit 6).
        final initial = PlanningPoiSelection(
          explorationPoi: pois[8],
          mandatoryPois: pois,
          searchOriginIds: {pois[0].id, pois[8].id, pois[9].id},
          maxCount: 12,
        );

        final result = initial.withMaxMandatoryPois(6);

        expect(result.droppedCount, 4);
        expect(result.selection.maxCount, 6);
        expect(result.selection.mandatoryPois, hasLength(6));
        expect(result.selection.explorationPoi, pois[8]);
        expect(result.selection.mandatoryPois, contains(pois[8]));
        expect(result.selection.mandatoryPois, [
          pois[0],
          pois[1],
          pois[2],
          pois[3],
          pois[4],
          pois[8],
        ]);
        expect(result.selection.searchOriginIds, {pois[0].id, pois[8].id});
      },
    );

    test(
      'withMaxMandatoryPois keeps all stops when count is within new limit',
      () {
        final pois = makePois(5);
        final initial = PlanningPoiSelection(
          explorationPoi: pois[2],
          mandatoryPois: pois,
          maxCount: 18,
        );

        final result = initial.withMaxMandatoryPois(12);

        expect(result.droppedCount, 0);
        expect(result.selection.maxCount, 12);
        expect(result.selection.mandatoryPois, pois);
        expect(result.selection.explorationPoi, pois[2]);
      },
    );

    test(
      'removeMandatoryById drops matching POI and promotes next if primary',
      () {
        final sel = const PlanningPoiSelection(maxCount: 12)
            .addSingle(baNa, fromSearch: true)
            .addSingle(cauRong, fromSearch: false);

        final removed = sel.removeMandatoryById(baNa.id);

        expect(removed.explorationPoi, cauRong);
        expect(removed.mandatoryPois, [cauRong]);
        expect(removed.maxCount, 12);
      },
    );
  });

  group('replacePrimary (BUG-05)', () {
    const four = PlanningPoiSelection();

    test('the new place takes the seat of the main one, also when full', () {
      final full = four.applyExplorationFavorites([
        baNa,
        cauRong,
        hoiAn,
        apec,
        choHan,
        myKhe,
      ]);

      final changed = full.replacePrimary(linhUng);

      expect(changed.explorationPoi, linhUng);
      expect(changed.mandatoryPois, [
        linhUng,
        cauRong,
        hoiAn,
        apec,
        choHan,
        myKhe,
      ]);
      expect(changed.searchOriginIds, {linhUng.id});
    });

    test('a place already in the list only becomes the main one', () {
      final changed = four
          .applyExplorationFavorites([baNa, cauRong])
          .replacePrimary(cauRong);

      expect(changed.explorationPoi, cauRong);
      expect(changed.mandatoryPois, [baNa, cauRong]);
    });

    test('adds the place when there is no main one yet', () {
      final changed = four.replacePrimary(baNa);

      expect(changed.explorationPoi, baNa);
      expect(changed.mandatoryPois, [baNa]);
      expect(changed.searchOriginIds, {baNa.id});
    });
  });

  test('BUG-07: dropping every place also clears the main one', () {
    final sel = const PlanningPoiSelection().applyExplorationFavorites([
      baNa,
      cauRong,
    ]);

    expect(sel.dropMandatoryIds({baNa.id}).explorationPoi, cauRong);
    final none = sel.dropMandatoryIds({baNa.id, cauRong.id});
    expect(none.explorationPoi, isNull);
    expect(none.mandatoryPois, isEmpty);
  });

  group('trip hours (BUG-09)', () {
    const day1 = TripDayHours(startMinutes: 9 * 60, endMinutes: 18 * 60);
    const evening = TripDayHours(startMinutes: 19 * 60, endMinutes: 22 * 60);
    const museum = SelectablePoi(
      id: 99,
      name: 'Bảo tàng',
      latitude: 16,
      longitude: 108.2,
      averageVisitDurationMinutes: 60,
      openingHoursKnown: true,
      hasShelter: false,
      todayOpenTime: '07:00:00',
      todayCloseTime: '17:00:00',
    );

    test('a place suits the trip when it suits one day', () {
      expect(
        evaluateTripHoursBadge(museum, const [evening])?.tone,
        PoiHoursTone.closed,
      );
      expect(
        evaluateTripHoursBadge(museum, const [evening, day1])?.tone,
        PoiHoursTone.open,
      );
    });

    test('names the hours only when every day has the same ones', () {
      expect(plannedHoursLabel(const [day1, day1]), '09:00–18:00');
      expect(plannedHoursLabel(const [day1, evening]), 'theo từng ngày');
      expect(plannedHoursLabel(const []), isNull);
    });
  });

  group('evaluatePoiHoursBadge', () {
    SelectablePoi withHours({
      String? open,
      String? close,
      bool? isClosedToday,
      bool hoursEstimated = false,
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
      hoursEstimated: hoursEstimated,
    );

    test('marks estimated hours (UC-52 batch C)', () {
      final badge = evaluatePoiHoursBadge(
        withHours(open: '05:00:00', close: '23:00:00', hoursEstimated: true),
        plannedStartMinutes: 8 * 60,
        plannedEndMinutes: 16 * 60,
      );
      expect(badge?.label, '05:00–23:00 (ước tính)');
      expect(badge?.tone, PoiHoursTone.open);
    });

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
