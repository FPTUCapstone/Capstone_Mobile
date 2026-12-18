import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_detail_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/itinerary_detail_page.dart';

import '../cubit/suggestions_and_reviews_cubit_test.dart';
import 'itinerary_detail_edit_test.dart';

/// Review 2: item menu, lunch card, add / replace / remove, reviews.
void main() {
  DateTime vn(int hour, int minute) =>
      DateTime.utc(2026, 10, 18, hour - 7, minute);

  const noodle = ItinerarySuggestion(
    poiId: 501,
    name: 'Bún chả cá Bà Lữ',
    costKind: CostKind.averageSpend,
    estimatedCost: 45000,
    fitsItinerary: true,
    openAtArrival: true,
  );

  Future<(EditRepository, FakeSuggestionRepository)> pump(
    WidgetTester tester,
    ItineraryDetail detail, {
    ItinerarySuggestions? suggestions,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = EditRepository(detail);
    final suggestionRepository = FakeSuggestionRepository(
      suggestions ??
          const ItinerarySuggestions(
            itineraryId: 10,
            kind: SuggestionKind.food,
            searchRadiusKm: 15,
            items: [noodle],
          ),
    );
    final cubit = ItineraryDetailCubit(repository: repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: ItineraryDetailPage(
            itineraryId: 10,
            suggestionRepository: suggestionRepository,
            reviewRepository: FakeReviewRepository(reviewsFixture()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (repository, suggestionRepository);
  }

  /// Museum 08:00–10:00, beach 10:30–11:45, park 13:00–14:00; the trip runs
  /// until 15:00 and has no restaurant.
  ItineraryDetail lunchPlan() => editablePlan(
    validTo: vn(15, 0),
    items: [
      planItem(1, 'Cham Museum', vn(8, 0), stay: 120, isMandatory: true),
      planItem(2, 'My Khe Beach', vn(10, 30), travelMinutes: 20, stay: 75),
      planItem(3, 'Asia Park', vn(13, 0), travelMinutes: 15),
    ],
  );

  testWidgets('lunch card adds a restaurant after the stop nearest noon', (
    tester,
  ) async {
    final (repository, suggestions) = await pump(tester, lunchPlan());

    expect(find.text('🍜 Bữa trưa?'), findsOneWidget);
    await tester.tap(find.text('Chọn quán'));
    await tester.pumpAndSettle();

    expect(suggestions.requests.single, (10, SuggestionKind.food, 20));
    await tester.tap(find.text('Bún chả cá Bà Lữ'));
    await tester.pumpAndSettle();

    expect(repository.sentStops.single, const [
      ItineraryStop(poiId: 1),
      ItineraryStop(poiId: 2),
      ItineraryStop(poiId: 501),
      ItineraryStop(poiId: 3),
    ]);
  });

  testWidgets(
    'selecting an overtime restaurant asks confirmation with extended end time '
    'and preserves the sheet on cancel',
    (tester) async {
      const overtimeFood = ItinerarySuggestion(
        poiId: 509,
        name: 'Cơm gà Bà Buội',
        costKind: CostKind.averageSpend,
        estimatedCost: 55000,
        closesAt: '14:00',
        fitsItinerary: false,
        openAtArrival: true,
        unfitReason: 'ExceedsEndTime',
        unfitPoiId: 509,
        overflowMinutes: 51,
      );
      final (repository, suggestions) = await pump(
        tester,
        lunchPlan(),
        suggestions: const ItinerarySuggestions(
          itineraryId: 10,
          kind: SuggestionKind.food,
          searchRadiusKm: 15,
          items: [overtimeFood],
        ),
      );

      await tester.tap(find.text('Chọn quán'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cơm gà Bà Buội'));
      await tester.pumpAndSettle();

      expect(find.text('Kéo dài lịch trình thêm 51 phút?'), findsOneWidget);
      expect(find.textContaining('15:00', findRichText: true), findsOneWidget);
      expect(find.textContaining('15:51', findRichText: true), findsOneWidget);
      expect(repository.sentStops, isEmpty);

      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();
      expect(suggestions.requests, hasLength(1));
      expect(repository.sentStops, isEmpty);

      await tester.tap(find.text('Cơm gà Bà Buội'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục thêm quán'));
      await tester.pumpAndSettle();

      expect(repository.sentStops.single, const [
        ItineraryStop(poiId: 1),
        ItineraryStop(poiId: 2),
        ItineraryStop(poiId: 509),
        ItineraryStop(poiId: 3),
      ]);
    },
  );

  /// Museum 08:00–10:00, free rest 10:00–10:30, beach 10:40–11:55, then a
  /// restaurant (so no separate lunch card).
  ItineraryDetail freeRestPlan() => editablePlan(
    validTo: vn(15, 0),
    items: [
      planItem(1, 'Cham Museum', vn(8, 0), stay: 120),
      ItineraryDetailItem(
        itemId: 99,
        sequenceNo: 2,
        poiId: null,
        poiName: null,
        category: null,
        itemKind: ItineraryItemKind.rest,
        plannedArrival: vn(10, 0),
        plannedDeparture: vn(10, 30),
        travelDurationFromPreviousMinutes: 0,
        stayDurationMinutes: 30,
        estimatedCost: null,
        isMandatory: false,
        recommendationReason: 'Nghỉ tự do',
        isUnavailable: false,
      ),
      planItem(3, 'My Khe Beach', vn(10, 40), travelMinutes: 10, stay: 75),
      planItem(
        4,
        'Bún chả cá',
        vn(12, 10),
        travelMinutes: 15,
        costKind: CostKind.averageSpend,
      ),
    ],
  );

  testWidgets('a free rest offers a place that takes the rest\'s place', (
    tester,
  ) async {
    final (repository, suggestions) = await pump(tester, freeRestPlan());

    await tester.tap(find.text('Chọn quán'));
    await tester.pumpAndSettle();

    // Suggested after the stop before the rest, so the place replaces it.
    expect(suggestions.requests.single, (10, SuggestionKind.food, 10));
    await tester.tap(find.text('Bún chả cá Bà Lữ'));
    await tester.pumpAndSettle();

    expect(repository.sentStops.single.map((stop) => stop.poiId), [
      1,
      501,
      3,
      4,
    ]);
  });

  testWidgets('no lunch card when a restaurant is planned', (tester) async {
    await pump(tester, editablePlan(validTo: vn(15, 0)));

    expect(find.text('🍜 Bữa trưa?'), findsNothing);
  });

  testWidgets('a restaurant can be added after the last stop', (tester) async {
    final (_, suggestions) = await pump(tester, lunchPlan());

    await tester.tap(find.text('Thêm quán ăn'));
    await tester.pumpAndSettle();

    expect(suggestions.requests.single, (10, SuggestionKind.food, 30));
  });

  testWidgets('removing a must-see stop asks first', (tester) async {
    final (repository, _) = await pump(tester, lunchPlan());

    await tester.tap(find.byTooltip('Tùy chọn cho Cham Museum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ khỏi lịch'));
    await tester.pumpAndSettle();

    expect(find.text('Bỏ điểm bạn đã chọn?'), findsOneWidget);
    await tester.tap(find.text('Giữ lại'));
    await tester.pumpAndSettle();
    expect(repository.sentStops, isEmpty);

    await tester.tap(find.byTooltip('Tùy chọn cho Cham Museum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ khỏi lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Bỏ khỏi lịch'));
    await tester.pumpAndSettle();

    // The confirmation is followed by the reason; nothing is removed before it.
    expect(find.text('Vì sao bạn bỏ điểm này?'), findsOneWidget);
    expect(repository.sentStops, isEmpty);
    await tester.tap(find.text('Không thích'));
    await tester.pumpAndSettle();

    expect(repository.sentStops.single, const [
      ItineraryStop(poiId: 2),
      ItineraryStop(poiId: 3),
    ]);
    expect(repository.sentRemovalReasons.single, {
      1: StopRemovalReason.notInterested,
    });
  });

  for (final (label, reason) in const [
    ('Không thích', StopRemovalReason.notInterested),
    ('Không đủ thời gian', StopRemovalReason.noTime),
    ('Đã đi rồi', StopRemovalReason.alreadyVisited),
  ]) {
    testWidgets('removing a stop asks why and sends "$label"', (tester) async {
      final (repository, _) = await pump(tester, lunchPlan());

      await tester.tap(find.byTooltip('Tùy chọn cho My Khe Beach'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ khỏi lịch'));
      await tester.pumpAndSettle();

      expect(find.text('Vì sao bạn bỏ điểm này?'), findsOneWidget);
      expect(find.text('Không thích'), findsOneWidget);
      expect(find.text('Không đủ thời gian'), findsOneWidget);
      expect(find.text('Đã đi rồi'), findsOneWidget);
      expect(repository.sentStops, isEmpty);

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(repository.sentStops.single, const [
        ItineraryStop(poiId: 1),
        ItineraryStop(poiId: 3),
      ]);
      expect(repository.sentRemovalReasons.single, {2: reason});
    });
  }

  testWidgets('closing the reason picker removes nothing', (tester) async {
    final (repository, _) = await pump(tester, lunchPlan());

    await tester.tap(find.byTooltip('Tùy chọn cho My Khe Beach'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ khỏi lịch'));
    await tester.pumpAndSettle();
    expect(find.text('Vì sao bạn bỏ điểm này?'), findsOneWidget);
    // Tap the scrim above the picker.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(find.text('Vì sao bạn bỏ điểm này?'), findsNothing);
    expect(repository.sentStops, isEmpty);
  });

  testWidgets('replacing a stop uses same-category suggestions', (
    tester,
  ) async {
    final (repository, suggestions) = await pump(
      tester,
      lunchPlan(),
      suggestions: const ItinerarySuggestions(
        itineraryId: 10,
        kind: SuggestionKind.replace,
        searchRadiusKm: 15,
        items: [
          ItinerarySuggestion(
            poiId: 601,
            name: 'Son Tra Peninsula',
            fitsItinerary: true,
            openAtArrival: true,
          ),
        ],
      ),
    );

    await tester.tap(find.byTooltip('Tùy chọn cho My Khe Beach'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thay địa điểm'));
    await tester.pumpAndSettle();

    expect(suggestions.requests.single, (10, SuggestionKind.replace, 20));
    await tester.tap(find.text('Son Tra Peninsula'));
    await tester.pumpAndSettle();

    expect(repository.sentStops.single, const [
      ItineraryStop(poiId: 1),
      ItineraryStop(poiId: 601),
      ItineraryStop(poiId: 3),
    ]);
  });

  testWidgets('replacing a must-see stop asks first', (tester) async {
    final (_, suggestions) = await pump(tester, lunchPlan());

    await tester.tap(find.byTooltip('Tùy chọn cho Cham Museum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thay địa điểm'));
    await tester.pumpAndSettle();

    expect(find.text('Thay điểm bạn đã chọn?'), findsOneWidget);
    await tester.tap(find.text('Giữ lại'));
    await tester.pumpAndSettle();
    expect(suggestions.requests, isEmpty);

    await tester.tap(find.byTooltip('Tùy chọn cho Cham Museum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thay địa điểm'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Thay địa điểm'));
    await tester.pumpAndSettle();

    expect(suggestions.requests.single, (10, SuggestionKind.replace, 10));
  });

  testWidgets('reviews open from the stop menu', (tester) async {
    await pump(tester, lunchPlan());

    await tester.tap(find.byTooltip('Tùy chọn cho Cham Museum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem đánh giá'));
    await tester.pumpAndSettle();

    expect(find.text('Đánh giá · Cham Museum'), findsOneWidget);
    expect(find.text('Loved it'), findsOneWidget);
  });

  testWidgets('a group member can only read reviews', (tester) async {
    await pump(tester, editablePlan(canManage: false, validTo: vn(15, 0)));

    expect(find.text('Thêm quán ăn'), findsNothing);
    await tester.tap(find.byTooltip('Tùy chọn cho Cham Museum'));
    await tester.pumpAndSettle();

    expect(find.text('Xem đánh giá'), findsOneWidget);
    expect(find.text('Thay địa điểm'), findsNothing);
    expect(find.text('Bỏ khỏi lịch'), findsNothing);
  });

  /// TM-58 P1-TM58-1: a finished itinerary must not offer add/replace/remove
  /// even for its owner (`canManage: true`), matching the parallel Backend
  /// fix in `AdjustItineraryItemsCommandHandler` for Completed/Cancelled.
  for (final finishedStatus in ['Completed', 'Cancelled']) {
    testWidgets(
      'a $finishedStatus itinerary hides add/replace/remove for its owner',
      (tester) async {
        await pump(
          tester,
          editablePlan(status: finishedStatus, validTo: vn(15, 0)),
        );

        expect(find.text('Thêm quán ăn'), findsNothing);
        expect(find.text('🍜 Bữa trưa?'), findsNothing);
        await tester.tap(find.byTooltip('Tùy chọn cho Cham Museum'));
        await tester.pumpAndSettle();

        expect(find.text('Thay địa điểm'), findsNothing);
        expect(find.text('Bỏ khỏi lịch'), findsNothing);
      },
    );
  }

  testWidgets('Mới 1: regenerating an accepted plan asks first', (
    tester,
  ) async {
    final (repository, _) = await pump(tester, editablePlan(status: 'Active'));

    await tester.tap(find.byTooltip('Tạo lại lịch trình'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Lịch trình này đã được chấp nhận. Tạo lại thì lịch trở về bản nháp '
        'và bạn cần chấp nhận lại.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Giữ lịch hiện tại'));
    await tester.pumpAndSettle();
    expect(repository.regenerateCalls, 0);
  });

  testWidgets('regenerating warns that added restaurants are dropped', (
    tester,
  ) async {
    final (repository, _) = await pump(tester, editablePlan());

    await tester.tap(find.byTooltip('Tạo lại lịch trình'));
    await tester.pumpAndSettle();
    expect(find.text('Tạo lại lịch trình?'), findsOneWidget);
    expect(find.textContaining('đã được chấp nhận'), findsNothing);
    await tester.tap(find.text('Giữ lịch hiện tại'));
    await tester.pumpAndSettle();
    expect(repository.regenerateCalls, 0);

    await tester.tap(find.byTooltip('Tạo lại lịch trình'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo lại'));
    await tester.pumpAndSettle();
    expect(repository.regenerateCalls, 1);
  });
}
