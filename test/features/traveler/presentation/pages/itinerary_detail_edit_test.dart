import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_detail_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/itinerary_detail_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/itinerary_cost_summary.dart';

/// Review 2 behaviour of the itinerary detail page: prices, legs, transport
/// changes, change badges and undo.
void main() {
  Future<EditRepository> pump(
    WidgetTester tester,
    ItineraryDetail detail, {
    List<ItineraryDetail> updates = const [],
    Failure? updateFailure,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = EditRepository(detail)
      ..updatedDetails.addAll(updates)
      ..updateFailure = updateFailure;
    final cubit = ItineraryDetailCubit(repository: repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ItineraryDetailPage(itineraryId: 10),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets('shows honest per-stop prices and the cost split', (
    tester,
  ) async {
    await pump(tester, editablePlan());

    expect(find.text('Giá vé dự kiến: 60.000 VNĐ/người'), findsOneWidget);
    expect(find.text('Mức chi tiêu dự kiến: 85.000 VNĐ/người'), findsOneWidget);
    expect(find.text('Chưa có thông tin'), findsOneWidget);
    final summary = find.byKey(const Key('cost_summary'));
    expect(
      find.descendant(of: summary, matching: find.text('60.000 VNĐ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('85.000 VNĐ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('145.000 VNĐ')),
      findsOneWidget,
    );
    // The beach has no known price: the total says so instead of treating it
    // as free.
    expect(
      find.descendant(
        of: summary,
        matching: find.text('Chưa tính 1 điểm chưa có giá'),
      ),
      findsOneWidget,
    );
    // UC-10: a place the traveler chose is a quiet grey tag, not a red badge.
    expect(find.text('Bạn chọn'), findsOneWidget);
    expect(find.text('Điểm bắt buộc'), findsNothing);
    expect(find.text('60 phút'), findsWidgets);
    expect(
      find.descendant(of: summary, matching: find.text('Tổng thời lượng')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('Số điểm tham quan')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('Nguồn lịch trình')),
      findsOneWidget,
    );
    expect(find.text('Chi tiết địa điểm →'), findsNWidgets(3));
  });

  testWidgets('the total is compared with the budget when there is one', (
    tester,
  ) async {
    await pump(tester, editablePlan(budgetVnd: 800000));

    final summary = find.byKey(const Key('cost_summary'));
    expect(
      find.descendant(of: summary, matching: find.text('Tổng / ngân sách')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: summary,
        matching: find.text('145.000 VNĐ / 800.000 VNĐ'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('BUG-15: a day of a trip is not compared with a budget', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ItineraryCostSummary(
            detail: editablePlan(budgetVnd: 800000, tripId: 7),
          ),
        ),
      ),
    );

    expect(find.text('Tổng của ngày này / người'), findsOneWidget);
    expect(find.text('145.000 VNĐ'), findsOneWidget);
    expect(find.textContaining('ngân sách'), findsNothing);
  });

  testWidgets('without a budget only the total is shown', (tester) async {
    await pump(tester, editablePlan());

    expect(find.textContaining('ngân sách'), findsNothing);
  });

  testWidgets('legs show distance, time and transport', (tester) async {
    await pump(tester, editablePlan());

    expect(find.text('9,4 km · khoảng 22 phút · Xe máy'), findsOneWidget);
    expect(find.text('600 m · khoảng 3 phút · Xe máy'), findsOneWidget);
    expect(find.text('Gần, có thể đi bộ ~8 phút'), findsOneWidget);
    // Shown once, not per leg.
    expect(find.byKey(const Key('motorbike_note')), findsOneWidget);
    expect(find.text('Đổi'), findsNWidgets(2));
  });

  testWidgets('controls are labelled for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      editablePlan(),
      updates: [editablePlan(version: 2, beachDelayMinutes: 25)],
    );

    expect(
      find.bySemanticsLabel('Đổi phương tiện đến My Khe Beach'),
      findsOneWidget,
    );
    expect(find.byTooltip('Tùy chọn cho Cham Museum'), findsOneWidget);

    await tester.tap(find.text('Đổi').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đi bộ'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Giờ đến lùi 25 phút'), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('⟲')), findsNothing);
    semantics.dispose();
  });

  testWidgets('a leg without a known distance hides the km', (tester) async {
    await pump(tester, editablePlan(firstLegMeters: null));

    expect(find.text('khoảng 22 phút · Xe máy'), findsOneWidget);
  });

  testWidgets('changing a leg to walking saves every stop', (tester) async {
    final repository = await pump(
      tester,
      editablePlan(),
      updates: [editablePlan(version: 2, beachDelayMinutes: 25)],
    );

    await tester.tap(find.text('Đổi').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đi bộ'));
    await tester.pumpAndSettle();

    expect(repository.sentStops.single, const [
      ItineraryStop(poiId: 1, transportModeToNext: TransportMode.walking),
      ItineraryStop(poiId: 2, transportModeToNext: TransportMode.motorbike),
      ItineraryStop(poiId: 3),
    ]);
    expect(find.text('⟲ lùi 25 phút'), findsWidgets);
    expect(find.text('Hoàn tác'), findsOneWidget);

    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();

    expect(repository.sentStops, hasLength(2));
    expect(repository.sentStops.last, const [
      ItineraryStop(poiId: 1, transportModeToNext: TransportMode.motorbike),
      ItineraryStop(poiId: 2, transportModeToNext: TransportMode.motorbike),
      ItineraryStop(poiId: 3),
    ]);
  });

  testWidgets('editing an accepted trip warns first and offers to accept', (
    tester,
  ) async {
    const warning =
        'Lịch trình này đã được chấp nhận. Lưu thay đổi thì lịch trở về bản '
        'nháp và bạn cần chấp nhận lại.';
    const reopened = 'Đã lưu. Lịch đang là bản nháp, hãy chấp nhận lại.';
    final repository = await pump(
      tester,
      editablePlan(status: 'Active'),
      updates: [editablePlan(version: 2)],
    );

    Future<void> switchToWalking() async {
      await tester.tap(find.text('Đổi').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đi bộ'));
      await tester.pumpAndSettle();
    }

    await switchToWalking();
    expect(find.text(warning), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(repository.sentStops, isEmpty);
    expect(find.text(reopened), findsNothing);

    await switchToWalking();
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(repository.sentStops, hasLength(1));
    expect(find.text(reopened), findsOneWidget);
    expect(find.text('Chấp nhận lịch trình'), findsOneWidget);
  });

  testWidgets('editing a draft saves without asking', (tester) async {
    final repository = await pump(
      tester,
      editablePlan(),
      updates: [editablePlan(version: 2)],
    );

    await tester.tap(find.text('Đổi').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đi bộ'));
    await tester.pumpAndSettle();

    expect(repository.sentStops, hasLength(1));
    expect(
      find.text('Đã lưu. Lịch đang là bản nháp, hãy chấp nhận lại.'),
      findsNothing,
    );
  });

  testWidgets('a stop that does not fit is explained', (tester) async {
    await pump(
      tester,
      editablePlan(),
      updateFailure: const StopInfeasibleFailure(
        poiId: 3,
        reason: 'ClosedAtArrival',
        closesAt: '16:30',
      ),
    );

    await tester.tap(find.text('Đổi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đi bộ'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Không thể lưu: Noodle house đã đóng cửa khi đến nơi '
        '(đóng cửa lúc 16:30).',
      ),
      findsOneWidget,
    );
  });

  testWidgets('no transport change while the trip is being navigated', (
    tester,
  ) async {
    await pump(tester, editablePlan(navigating: true));

    expect(find.text('9,4 km · khoảng 22 phút · Xe máy'), findsOneWidget);
    expect(find.text('Đổi'), findsNothing);
  });

  testWidgets(
    'legs leading to or from a Rest stop hide the change button and walk hint',
    (tester) async {
      DateTime vn(int hour, int minute) =>
          DateTime.utc(2026, 10, 18, hour - 7, minute);

      await pump(
        tester,
        editablePlan(
          items: [
            planItem(1, 'Visit 1', vn(8, 0)),
            planItem(
              2,
              'Rest Stop',
              vn(9, 0),
              travelMinutes: 10,
              meters: 500,
              mode: TransportMode.motorbike,
              kind: ItineraryItemKind.rest,
            ),
            planItem(
              3,
              'Visit 2',
              vn(10, 0),
              travelMinutes: 15,
              meters: 600,
              mode: TransportMode.motorbike,
            ),
          ],
        ),
      );

      expect(find.text('Đổi'), findsNothing);
      expect(find.textContaining('Gần, có thể đi bộ'), findsNothing);
    },
  );

  group('the reorder or remove editor', () {
    Future<void> openEditor(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('reorder_stops_button')));
      await tester.pumpAndSettle();
    }

    testWidgets('marks a place the traveler chose with a grey tag', (
      tester,
    ) async {
      await pump(tester, editablePlan());
      await openEditor(tester);

      final editor = find.byType(BottomSheet);
      expect(
        find.descendant(of: editor, matching: find.text('Bạn chọn')),
        findsOneWidget,
      );
      expect(find.text('Điểm bắt buộc'), findsNothing);
    });

    testWidgets('asks why before dropping a row and saves the reasons', (
      tester,
    ) async {
      final repository = await pump(tester, editablePlan());
      await openEditor(tester);

      await tester.tap(find.byTooltip('Bỏ My Khe Beach'));
      await tester.pumpAndSettle();

      expect(find.text('Vì sao bạn bỏ điểm này?'), findsOneWidget);
      expect(find.text('Không thích'), findsOneWidget);
      expect(find.text('Không đủ thời gian'), findsOneWidget);
      expect(find.text('Đã đi rồi'), findsOneWidget);
      // The row stays until a reason is picked.
      expect(find.byTooltip('Bỏ My Khe Beach'), findsOneWidget);

      await tester.tap(find.text('Đã đi rồi'));
      await tester.pumpAndSettle();

      expect(find.text('Vì sao bạn bỏ điểm này?'), findsNothing);
      expect(find.byTooltip('Bỏ My Khe Beach'), findsNothing);
      // Nothing is saved before "Lưu thay đổi".
      expect(repository.sentStops, isEmpty);

      await tester.tap(find.byTooltip('Bỏ Noodle house'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Không thích'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      expect(repository.sentStops.single, const [ItineraryStop(poiId: 1)]);
      expect(repository.sentRemovalReasons.single, {
        2: StopRemovalReason.alreadyVisited,
        3: StopRemovalReason.notInterested,
      });
    });

    testWidgets('closing the reason picker keeps the row', (tester) async {
      final repository = await pump(tester, editablePlan());
      await openEditor(tester);

      await tester.tap(find.byTooltip('Bỏ My Khe Beach'));
      await tester.pumpAndSettle();
      // Tap the scrim above the picker: only the picker closes.
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(find.text('Vì sao bạn bỏ điểm này?'), findsNothing);
      expect(find.byTooltip('Bỏ My Khe Beach'), findsOneWidget);

      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();

      expect(repository.sentStops.single, hasLength(3));
      expect(repository.sentRemovalReasons.single, isEmpty);
    });

    testWidgets(
      'moves stops up and down with arrow buttons and saves new order',
      (tester) async {
        final repository = await pump(tester, editablePlan());
        await openEditor(tester);

        expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(3));
        // Move Cham Museum (index 0) down below My Khe Beach (index 1).
        await tester.tap(find.byTooltip('Đưa Cham Museum xuống dưới'));
        await tester.pumpAndSettle();

        // Move Noodle house (index 2) up above Cham Museum.
        await tester.tap(find.byTooltip('Đưa Noodle house lên trên'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Lưu thay đổi'));
        await tester.pumpAndSettle();

        expect(repository.sentStops.single, const [
          ItineraryStop(poiId: 2, transportModeToNext: TransportMode.motorbike),
          ItineraryStop(poiId: 3),
          ItineraryStop(poiId: 1),
        ]);
      },
    );
  });
}

/// Three stops (Vietnam time 08:00, 09:22, 10:25): museum, beach, noodle house.
ItineraryDetail editablePlan({
  int version = 1,
  bool navigating = false,
  int? firstLegMeters = 9400,
  int beachDelayMinutes = 0,
  bool canManage = true,
  List<ItineraryDetailItem>? items,
  DateTime? validTo,
  double? budgetVnd,
  int? tripId,
  String status = 'Draft',
}) {
  DateTime vn(int hour, int minute) =>
      DateTime.utc(2026, 10, 18, hour - 7, minute);
  final beach = vn(9, 22).add(Duration(minutes: beachDelayMinutes));
  return ItineraryDetail(
    itineraryId: 10,
    schedulingRequestId: 20,
    title: 'Day plan',
    version: version,
    status: status,
    validFrom: vn(8, 0),
    validTo: validTo ?? vn(11, 0),
    canManage: canManage,
    totalEstimatedCost: 145000,
    totalDurationMinutes: 180,
    isNavigationInProgress: navigating,
    transportMode: TransportMode.motorbike,
    budgetVnd: budgetVnd,
    tripId: tripId,
    items:
        items ??
        [
          planItem(
            1,
            'Cham Museum',
            vn(8, 0),
            cost: 60000,
            costKind: CostKind.admissionTicket,
            isMandatory: true,
          ),
          planItem(
            2,
            'My Khe Beach',
            beach,
            travelMinutes: 22,
            meters: firstLegMeters,
            mode: TransportMode.motorbike,
            costKind: CostKind.admissionTicket,
          ),
          planItem(
            3,
            'Noodle house',
            beach.add(const Duration(minutes: 63)),
            travelMinutes: 3,
            meters: 600,
            mode: TransportMode.motorbike,
            cost: 85000,
            costKind: CostKind.averageSpend,
          ),
        ],
  );
}

ItineraryDetailItem planItem(
  int poiId,
  String name,
  DateTime arrival, {
  int? travelMinutes,
  int? meters,
  TransportMode? mode,
  double? cost,
  CostKind? costKind,
  bool isMandatory = false,
  int stay = 60,
  ItineraryItemKind kind = ItineraryItemKind.visit,
}) => ItineraryDetailItem(
  itemId: poiId * 10,
  sequenceNo: poiId,
  poiId: poiId,
  poiName: name,
  category: costKind == CostKind.averageSpend ? 'Food & Drink' : 'Museum',
  itemKind: kind,
  plannedArrival: arrival,
  plannedDeparture: arrival.add(Duration(minutes: stay)),
  travelDurationFromPreviousMinutes: travelMinutes,
  stayDurationMinutes: stay,
  estimatedCost: cost,
  isMandatory: isMandatory,
  recommendationReason: null,
  isUnavailable: false,
  travelDistanceFromPreviousMeters: meters,
  transportModeFromPrevious: mode,
  costKind: costKind,
  latitude: 16.0 + poiId / 100,
  longitude: 108.2 + poiId / 100,
);

final class EditRepository implements ItineraryRepository {
  EditRepository(this.detail);

  final ItineraryDetail detail;
  final sentStops = <List<ItineraryStop>>[];
  final sentRemovalReasons = <Map<int, StopRemovalReason>>[];
  final updatedDetails = <ItineraryDetail>[];
  Failure? updateFailure;
  int regenerateCalls = 0;

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> getById(int itineraryId) async => detail;

  @override
  Future<ItineraryDetail> accept(int itineraryId) async => detail;

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) async {
    regenerateCalls++;
    return detail;
  }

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
    if (updateFailure case final failure?) throw failure;
    return updatedDetails.isEmpty ? detail : updatedDetails.removeAt(0);
  }
}
