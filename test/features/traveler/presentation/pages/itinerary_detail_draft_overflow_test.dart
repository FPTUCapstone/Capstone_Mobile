import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_repository.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_detail_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_suggestion_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_detail_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/itinerary_detail_page.dart';

void main() {
  Future<void> pumpDetailPage(
    WidgetTester tester, {
    required _FakeItineraryRepository itineraryRepository,
    PoiRepository? poiRepository,
    ItinerarySuggestionRepository? suggestionRepository,
  }) async {
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cubit = ItineraryDetailCubit(repository: itineraryRepository);
    addTearDown(cubit.close);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: ItineraryDetailPage(
            itineraryId: 10,
            poiRepository: poiRepository,
            suggestionRepository: suggestionRepository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ItineraryDetail makeDraftDetail({
    String status = 'Draft',
    ItineraryOverflow? overflow,
    List<ItineraryDetailItem>? items,
    int itineraryId = 10,
    int version = 1,
  }) => ItineraryDetail(
    itineraryId: itineraryId,
    schedulingRequestId: 20,
    title: 'Ngày ở Đà Nẵng',
    version: version,
    status: status,
    validFrom: DateTime.utc(2026, 12, 12, 1, 0), // 08:00 ICT
    validTo: DateTime.utc(2026, 12, 12, 5, 0), // 12:00 ICT
    canManage: true,
    totalEstimatedCost: 0,
    totalDurationMinutes: 275,
    overflow: overflow,
    items:
        items ??
        [
          ItineraryDetailItem(
            itemId: 1,
            sequenceNo: 1,
            poiId: 101,
            poiName: 'Ngũ Hành Sơn',
            category: 'Sightseeing',
            itemKind: ItineraryItemKind.visit,
            plannedArrival: DateTime.utc(2026, 12, 12, 1, 15),
            plannedDeparture: DateTime.utc(2026, 12, 12, 2, 15),
            travelDurationFromPreviousMinutes: 15,
            stayDurationMinutes: 60,
            estimatedCost: 0,
            isMandatory: true,
            recommendationReason: null,
            isUnavailable: false,
            isStayCustom: true,
          ),
          ItineraryDetailItem(
            itemId: 2,
            sequenceNo: 2,
            poiId: 102,
            poiName: 'Bãi biển Mỹ Khê',
            category: 'Beach',
            itemKind: ItineraryItemKind.visit,
            plannedArrival: DateTime.utc(2026, 12, 12, 2, 30),
            plannedDeparture: DateTime.utc(2026, 12, 12, 3, 30),
            travelDurationFromPreviousMinutes: 15,
            stayDurationMinutes: 60,
            estimatedCost: 0,
            isMandatory: false,
            recommendationReason: null,
            isUnavailable: false,
            addedByFill: true,
          ),
        ],
  );

  testWidgets(
    'shows draft overflow banner, unplaced POI names, and late accept button label',
    (tester) async {
      final repo = _FakeItineraryRepository(
        makeDraftDetail(
          overflow: ItineraryOverflow(
            lateMinutes: 35,
            plannedReturnUtc: DateTime.utc(2026, 12, 12, 5, 35), // 12:35 ICT
            windowEndUtc: DateTime.utc(2026, 12, 12, 5, 0), // 12:00 ICT
            unplacedPoiIds: const [501, 502],
          ),
        ),
      );

      await pumpDetailPage(
        tester,
        itineraryRepository: repo,
        poiRepository: _FakePoiRepository({501: 'Chùa Linh Ứng'}),
      );

      expect(find.byKey(const Key('draft_overflow_banner')), findsOneWidget);
      expect(find.textContaining('35 phút'), findsAtLeastNWidgets(2));
      expect(find.textContaining('12:35'), findsOneWidget);
      expect(find.textContaining('12:00'), findsOneWidget);
      expect(find.textContaining('Không xếp được'), findsOneWidget);
      expect(find.textContaining('Chùa Linh Ứng'), findsOneWidget);
      // 502 has no name: it is counted, never shown by its id.
      expect(find.textContaining('1 điểm đã chọn khác'), findsOneWidget);
      expect(find.textContaining('#502'), findsNothing);
      expect(find.text('Chấp nhận (về trễ 35 phút)'), findsOneWidget);
    },
  );

  test('unplacedSummary names known places and counts the rest', () {
    expect(unplacedSummary(const [1, 2], const {1: 'A', 2: 'B'}), 'A, B');
    expect(
      unplacedSummary(const [1, 2], const {1: 'A'}),
      'A, 1 điểm đã chọn khác',
    );
    expect(unplacedSummary(const [1, 2], const {}), '2 điểm đã chọn');
  });

  testWidgets(
    'edits per-stop stay minutes, validates 15..600, and reschedules',
    (tester) async {
      final repo = _FakeItineraryRepository(makeDraftDetail());

      await pumpDetailPage(tester, itineraryRepository: repo);

      final stop1Field = find.byKey(const Key('stay_minutes_input_1'));
      expect(stop1Field, findsOneWidget);
      await tester.enterText(stop1Field, '10');
      await tester.tap(find.byKey(const Key('reschedule_stays_button')));
      await tester.pumpAndSettle();

      expect(repo.sentStops, isEmpty);
      expect(find.textContaining('15'), findsAtLeastNWidgets(1));

      await tester.enterText(stop1Field, '120');
      await tester.tap(find.byKey(const Key('reschedule_stays_button')));
      await tester.pumpAndSettle();

      expect(repo.sentStops.length, 1);
      expect(repo.sentStops.single[0].poiId, 101);
      expect(repo.sentStops.single[0].stayMinutes, 120);
      expect(repo.sentStops.single[1].stayMinutes, isNull);
    },
  );

  testWidgets(
    'shows Mới badge with dismiss button in Draft only and dismisses without removalReasons',
    (tester) async {
      final repo = _FakeItineraryRepository(makeDraftDetail());
      await pumpDetailPage(tester, itineraryRepository: repo);

      final dismissButton = find.byKey(const Key('dismiss_fill_2'));
      expect(find.text('Mới'), findsOneWidget);
      expect(dismissButton, findsOneWidget);

      await tester.tap(dismissButton);
      await tester.pumpAndSettle();

      expect(repo.sentStops.single.map((s) => s.poiId), [101]);
      expect(repo.sentRemovalReasons.single, isEmpty);

      final activeRepo = _FakeItineraryRepository(
        makeDraftDetail(status: 'Active'),
      );
      await pumpDetailPage(tester, itineraryRepository: activeRepo);
      expect(find.text('Mới'), findsNothing);
      expect(find.byKey(const Key('dismiss_fill_2')), findsNothing);
    },
  );

  testWidgets(
    'renders planned lunch break rest item with Chọn quán and hides duplicate lunch card',
    (tester) async {
      final repo = _FakeItineraryRepository(
        makeDraftDetail(
          items: [
            ItineraryDetailItem(
              itemId: 1,
              sequenceNo: 1,
              poiId: 101,
              poiName: 'Ngũ Hành Sơn',
              category: 'Sightseeing',
              itemKind: ItineraryItemKind.visit,
              plannedArrival: DateTime.utc(2026, 12, 12, 3, 30), // 10:30 ICT
              plannedDeparture: DateTime.utc(2026, 12, 12, 4, 30), // 11:30 ICT
              travelDurationFromPreviousMinutes: 15,
              stayDurationMinutes: 60,
              estimatedCost: 0,
              isMandatory: true,
              recommendationReason: null,
              isUnavailable: false,
            ),
            ItineraryDetailItem(
              itemId: 90,
              sequenceNo: 2,
              poiId: null,
              poiName: null,
              category: null,
              itemKind: ItineraryItemKind.rest,
              plannedArrival: DateTime.utc(2026, 12, 12, 4, 30), // 11:30 ICT
              plannedDeparture: DateTime.utc(2026, 12, 12, 5, 15), // 12:15 ICT
              travelDurationFromPreviousMinutes: null,
              stayDurationMinutes: 45,
              estimatedCost: 0,
              isMandatory: false,
              recommendationReason: 'Nghỉ ăn trưa',
              isUnavailable: false,
            ),
          ],
        ),
      );

      await pumpDetailPage(
        tester,
        itineraryRepository: repo,
        suggestionRepository: _FakeSuggestionRepository(),
      );

      expect(find.text('Nghỉ ăn trưa'), findsOneWidget);
      expect(find.text('Nghỉ trưa — chưa chọn quán'), findsOneWidget);
      expect(find.text('Chọn quán'), findsOneWidget);
      expect(find.byKey(const Key('lunch_card')), findsNothing);
    },
  );

  testWidgets(
    'shows spare-time fill banner on Draft with >= 60m spare and adds selected POIs on confirmation',
    (tester) async {
      final repo = _FakeItineraryRepository(
        makeDraftDetail(
          overflow: ItineraryOverflow(
            lateMinutes: 0,
            plannedReturnUtc: DateTime.utc(2026, 12, 12, 3, 30), // 10:30 ICT
            windowEndUtc: DateTime.utc(
              2026,
              12,
              12,
              5,
              0,
            ), // 12:00 ICT (90m spare)
            unplacedPoiIds: const [],
          ),
          items: [makeDraftDetail().items.first],
        ),
      );
      final suggestionsRepo = _FakeSuggestionRepository(
        fillResult: const ItinerarySuggestions(
          itineraryId: 10,
          kind: SuggestionKind.fill,
          searchRadiusKm: 10,
          spareMinutes: 90,
          items: [
            ItinerarySuggestion(
              poiId: 301,
              name: 'Bãi Tắm Tân Trà',
              category: 'Beach',
              insertIndex: 1,
              stayDurationMinutes: 45,
              estimatedCost: 0,
            ),
            ItinerarySuggestion(
              poiId: 302,
              name: 'Công viên Biển Đông',
              category: 'Thiên nhiên',
              insertIndex: 0,
              stayDurationMinutes: 30,
              estimatedCost: 0,
            ),
          ],
        ),
      );

      await pumpDetailPage(
        tester,
        itineraryRepository: repo,
        suggestionRepository: suggestionsRepo,
      );

      expect(find.byKey(const Key('spare_time_fill_banner')), findsOneWidget);
      expect(find.textContaining('Thời gian còn nhiều'), findsOneWidget);
      expect(find.textContaining('Gợi ý thêm điểm tiện đường'), findsOneWidget);
      expect(find.text('Bãi Tắm Tân Trà'), findsOneWidget);
      expect(find.textContaining('Bãi biển'), findsAtLeastNWidgets(1));
      expect(find.text('Công viên Biển Đông'), findsOneWidget);
      expect(find.text('Thêm 2 điểm'), findsOneWidget);

      // Uncheck the second POI, then accept.
      await tester.tap(find.byKey(const Key('fill_suggestion_checkbox_302')));
      await tester.pumpAndSettle();
      expect(find.text('Thêm 1 điểm'), findsOneWidget);
      await tester.tap(find.byKey(const Key('accept_fill_suggestions_button')));
      await tester.pumpAndSettle();

      expect(repo.sentStops, hasLength(1));
      expect(repo.sentStops.single, const [
        ItineraryStop(poiId: 101, stayMinutes: 60),
        ItineraryStop(poiId: 301),
      ]);
    },
  );

  testWidgets(
    'dismisses spare-time fill banner without updating stops when user declines',
    (tester) async {
      final repo = _FakeItineraryRepository(
        makeDraftDetail(
          overflow: ItineraryOverflow(
            lateMinutes: 0,
            plannedReturnUtc: DateTime.utc(2026, 12, 12, 3, 30),
            windowEndUtc: DateTime.utc(2026, 12, 12, 5, 0),
            unplacedPoiIds: const [],
          ),
          items: [makeDraftDetail().items.first],
        ),
      );
      final suggestionsRepo = _FakeSuggestionRepository(
        fillResult: const ItinerarySuggestions(
          itineraryId: 10,
          kind: SuggestionKind.fill,
          searchRadiusKm: 10,
          spareMinutes: 90,
          items: [
            ItinerarySuggestion(
              poiId: 301,
              name: 'Bãi Tắm Tân Trà',
              category: 'Bãi biển',
              insertIndex: 1,
              stayDurationMinutes: 45,
            ),
          ],
        ),
      );

      await pumpDetailPage(
        tester,
        itineraryRepository: repo,
        suggestionRepository: suggestionsRepo,
      );

      expect(find.byKey(const Key('spare_time_fill_banner')), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('dismiss_fill_suggestions_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('spare_time_fill_banner')), findsNothing);
      expect(repo.sentStops, isEmpty);
      // Kept on the server, so the web or a later visit does not ask again.
      expect(suggestionsRepo.closedPrompts, [10]);
    },
  );

  group('asks once per draft', () {
    ItineraryOverflow spare(DateTime plannedReturnUtc) => ItineraryOverflow(
      lateMinutes: 0,
      plannedReturnUtc: plannedReturnUtc,
      windowEndUtc: DateTime.utc(2026, 12, 12, 5, 0), // 12:00 ICT
      unplacedPoiIds: const [],
    );
    const fill = ItinerarySuggestions(
      itineraryId: 10,
      kind: SuggestionKind.fill,
      searchRadiusKm: 10,
      spareMinutes: 90,
      items: [
        ItinerarySuggestion(
          poiId: 301,
          name: 'Bãi Tắm Tân Trà',
          category: 'Bãi biển',
          insertIndex: 1,
          stayDurationMinutes: 45,
        ),
      ],
    );
    ItineraryDetail draft() => makeDraftDetail(
      overflow: spare(DateTime.utc(2026, 12, 12, 3, 30)), // 90 min spare
      items: [makeDraftDetail().items.first],
    );
    // Saving is a new itinerary row of the same request, still 70 min spare.
    ItineraryDetail afterAdd() => makeDraftDetail(
      itineraryId: 11,
      version: 2,
      overflow: spare(DateTime.utc(2026, 12, 12, 3, 50)),
      items: [makeDraftDetail().items.first],
    );

    testWidgets('does not ask again after the traveler adds places', (
      tester,
    ) async {
      final repo = _FakeItineraryRepository(draft(), saved: [afterAdd()]);
      final suggestions = _FakeSuggestionRepository(fillResult: fill);
      await pumpDetailPage(
        tester,
        itineraryRepository: repo,
        suggestionRepository: suggestions,
      );

      await tester.tap(find.byKey(const Key('accept_fill_suggestions_button')));
      await tester.pumpAndSettle();

      expect(repo.sentStops, hasLength(1));
      expect(suggestions.fillCalls, 1);
      expect(suggestions.closedPrompts, [10]);
      expect(find.byKey(const Key('spare_time_fill_banner')), findsNothing);
    });

    testWidgets('asks again after the traveler shortens a stay', (
      tester,
    ) async {
      final shorter = makeDraftDetail(
        itineraryId: 12,
        version: 3,
        overflow: spare(DateTime.utc(2026, 12, 12, 3, 30)),
        items: [
          ItineraryDetailItem(
            itemId: 1,
            sequenceNo: 1,
            poiId: 101,
            poiName: 'Ngũ Hành Sơn',
            category: 'Sightseeing',
            itemKind: ItineraryItemKind.visit,
            plannedArrival: DateTime.utc(2026, 12, 12, 1, 15),
            plannedDeparture: DateTime.utc(2026, 12, 12, 1, 55),
            travelDurationFromPreviousMinutes: 15,
            stayDurationMinutes: 40,
            estimatedCost: 0,
            isMandatory: true,
            recommendationReason: null,
            isUnavailable: false,
            isStayCustom: true,
          ),
        ],
      );
      final repo = _FakeItineraryRepository(
        draft(),
        saved: [afterAdd(), shorter],
      );
      final suggestions = _FakeSuggestionRepository(fillResult: fill);
      await pumpDetailPage(
        tester,
        itineraryRepository: repo,
        suggestionRepository: suggestions,
      );
      await tester.tap(find.byKey(const Key('accept_fill_suggestions_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('stay_minutes_input_1')),
        '40',
      );
      await tester.tap(find.byKey(const Key('reschedule_stays_button')));
      await tester.pumpAndSettle();

      expect(suggestions.fillCalls, 2);
      expect(find.byKey(const Key('spare_time_fill_banner')), findsOneWidget);
    });

    testWidgets('says the day is already full for the pace', (tester) async {
      final repo = _FakeItineraryRepository(draft());
      await pumpDetailPage(
        tester,
        itineraryRepository: repo,
        suggestionRepository: _FakeSuggestionRepository(
          fillResult: const ItinerarySuggestions(
            itineraryId: 10,
            kind: SuggestionKind.fill,
            searchRadiusKm: 10,
            spareMinutes: 90,
            items: [
              ItinerarySuggestion(
                poiId: 301,
                name: 'Bãi Tắm Tân Trà',
                insertIndex: 1,
              ),
            ],
            travelPace: 'Moderate',
            paceStopCount: 5,
            paceStopLimit: 5,
          ),
        ),
      );

      expect(
        find.textContaining(
          'Bạn đã có 5 điểm tham quan, đủ cho nhịp Vừa phải.',
        ),
        findsOneWidget,
      );
    });
  });

  test('ItineraryDetailModel parses item thumbnailUrl and handles null', () {
    final model = ItineraryDetailModel.fromJson({
      'itineraryId': 10,
      'schedulingRequestId': 20,
      'title': 'Test',
      'version': 1,
      'status': 'Draft',
      'canManage': true,
      'totalEstimatedCost': 0,
      'totalDurationMinutes': 60,
      'items': [
        {
          'itemId': 1,
          'sequenceNo': 1,
          'poiId': 101,
          'poiName': 'Cầu Rồng',
          'category': 'Landmark',
          'kind': 'Visit',
          'plannedArrival': '2026-12-12T01:00:00Z',
          'plannedDeparture': '2026-12-12T02:00:00Z',
          'stayDurationMinutes': 60,
          'isMandatory': false,
          'isUnavailable': false,
          'thumbnailUrl': 'https://cdn.example.com/dragon.jpg',
        },
        {
          'itemId': 2,
          'sequenceNo': 2,
          'poiId': 102,
          'poiName': 'Chợ Hàn',
          'category': 'Shopping',
          'kind': 'Visit',
          'plannedArrival': '2026-12-12T02:15:00Z',
          'plannedDeparture': '2026-12-12T03:00:00Z',
          'stayDurationMinutes': 45,
          'isMandatory': false,
          'isUnavailable': false,
        },
      ],
    });

    final entity = model.toEntity();
    expect(entity.items[0].thumbnailUrl, 'https://cdn.example.com/dragon.jpg');
    expect(entity.items[1].thumbnailUrl, isNull);
  });

  testWidgets(
    'renders compact thumbnail on timeline stop only when thumbnailUrl is present',
    (tester) async {
      final base = makeDraftDetail();
      final withPhoto = ItineraryDetailItem(
        itemId: base.items[0].itemId,
        sequenceNo: base.items[0].sequenceNo,
        poiId: base.items[0].poiId,
        poiName: base.items[0].poiName,
        category: base.items[0].category,
        itemKind: base.items[0].itemKind,
        plannedArrival: base.items[0].plannedArrival,
        plannedDeparture: base.items[0].plannedDeparture,
        travelDurationFromPreviousMinutes:
            base.items[0].travelDurationFromPreviousMinutes,
        stayDurationMinutes: base.items[0].stayDurationMinutes,
        estimatedCost: base.items[0].estimatedCost,
        isMandatory: base.items[0].isMandatory,
        recommendationReason: base.items[0].recommendationReason,
        isUnavailable: base.items[0].isUnavailable,
        thumbnailUrl: 'https://cdn.example.com/nhs.jpg',
      );
      final repo = _FakeItineraryRepository(
        makeDraftDetail(items: [withPhoto, base.items[1]]),
      );

      await pumpDetailPage(tester, itineraryRepository: repo);

      expect(find.byKey(const Key('stop_thumbnail_1')), findsOneWidget);
      expect(find.byKey(const Key('stop_thumbnail_2')), findsNothing);
    },
  );
}

final class _FakeItineraryRepository implements ItineraryRepository {
  _FakeItineraryRepository(this._detail, {List<ItineraryDetail>? saved})
    : _saved = [...?saved];

  final ItineraryDetail _detail;

  /// Versions returned by successive saves; the original once they run out.
  final List<ItineraryDetail> _saved;
  final sentStops = <List<ItineraryStop>>[];
  final sentRemovalReasons = <Map<int, StopRemovalReason>>[];

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> getById(int itineraryId) async => _detail;

  @override
  Future<ItineraryDetail> accept(int itineraryId) async => _detail;

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> updateStops({
    required int itineraryId,
    required List<ItineraryStop> stops,
    required String idempotencyKey,
    Map<int, StopRemovalReason> removalReasons = const {},
    bool requireCurrentVersion = false,
  }) async {
    sentStops.add(stops);
    sentRemovalReasons.add(removalReasons);
    return _saved.isEmpty ? _detail : _saved.removeAt(0);
  }
}

final class _FakePoiRepository implements PoiRepository {
  _FakePoiRepository(this._names);

  final Map<int, String> _names;

  @override
  Future<PagedPoiResult> getPois(PoiQuery query) => throw UnimplementedError();

  @override
  Future<PoiDetail> getPoiDetail(int id) async {
    final name = _names[id];
    if (name == null) throw const NotFoundFailure();
    return PoiDetail(
      id: id,
      name: name,
      description: null,
      status: 'Published',
      categoryId: 1,
      categoryName: 'Sightseeing',
      latitude: 16.0,
      longitude: 108.2,
      indoorOutdoor: 'Outdoor',
      averageVisitDurationMinutes: 60,
      hasShelter: false,
      reviewCount: 0,
      isOpenNow: true,
      openingHours: const [],
      photos: const [],
      tags: const [],
      createdAtUtc: DateTime.utc(2026, 1, 1),
      updatedAtUtc: DateTime.utc(2026, 1, 1),
    );
  }
}

final class _FakeSuggestionRepository implements ItinerarySuggestionRepository {
  _FakeSuggestionRepository({this.fillResult});

  final ItinerarySuggestions? fillResult;
  int fillCalls = 0;
  final closedPrompts = <int>[];

  @override
  Future<void> closeFillPrompt(int itineraryId) async {
    closedPrompts.add(itineraryId);
  }

  @override
  Future<ItinerarySuggestions> getSuggestions({
    required int itineraryId,
    required SuggestionKind kind,
    required int itemId,
    bool indoorOnly = false,
  }) async {
    if (kind == SuggestionKind.fill) fillCalls++;
    if (kind == SuggestionKind.fill && fillResult != null) {
      return fillResult!;
    }
    return ItinerarySuggestions(
      itineraryId: itineraryId,
      kind: kind,
      searchRadiusKm: 5,
      items: const [],
    );
  }
}
