import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_retry_store.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/itinerary_share_sheet.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/add_poi_to_itinerary_dialog.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/add_poi_to_itinerary_use_case.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';

ItinerarySummary _summary({
  required int id,
  String? title,
  int? tripId,
  int? dayNo,
  int? dayCount,
  DateTime? validFrom,
  DateTime? validTo,
}) => ItinerarySummary(
  itineraryId: id,
  schedulingRequestId: 100 + id,
  title: title,
  version: 1,
  status: 'Active',
  validFrom: validFrom,
  validTo: validTo,
  canManage: true,
  stopCount: 6,
  openNavigationSessionId: null,
  tripId: tripId,
  dayNo: dayNo,
  dayCount: dayCount,
);

void main() {
  group('UC-10 multi-day list badge & picker helpers', () {
    test('multi-day grouped row shows N ngày and date range', () {
      final grouped = _summary(
        id: 101,
        title: 'Đà Nẵng 3 ngày',
        tripId: 7,
        dayNo: 1,
        dayCount: 3,
        validFrom: DateTime.utc(2026, 12, 21, 1, 0),
        validTo: DateTime.utc(2026, 12, 23, 13, 0),
      );

      expect(isMultiDayGroupedSpan(grouped), isTrue);
      expect(isSingleDayTripSlice(grouped), isFalse);
      expect(tripDurationBadgeLabel(grouped), '3 ngày');
      expect(
        formatTripDateRange(grouped.validFrom!, grouped.validTo!),
        '21/12 – 23/12',
      );
    });

    test(
      'same-day validFrom/validTo with dayCount > 1 shows Ngày k/N and NOT N ngày',
      () {
        final singleSlice = _summary(
          id: 102,
          title: 'Đà Nẵng 4 ngày',
          tripId: 7,
          dayNo: 2,
          dayCount: 4,
          validFrom: DateTime.utc(2026, 12, 22, 1, 0),
          validTo: DateTime.utc(2026, 12, 22, 11, 0),
        );

        expect(isMultiDayGroupedSpan(singleSlice), isFalse);
        expect(isSingleDayTripSlice(singleSlice), isTrue);
        expect(tripDurationBadgeLabel(singleSlice), 'Ngày 2/4');
      },
    );

    test(
      'formatItineraryPickerTitle appends (Ngày k/N) only for trip days',
      () {
        final tripDay = _summary(
          id: 102,
          title: 'Đà Nẵng 3 ngày',
          tripId: 7,
          dayNo: 2,
          dayCount: 3,
        );
        final singleDay = _summary(id: 50, title: 'Sơn Trà 1 ngày');

        expect(
          formatItineraryPickerTitle(tripDay),
          'Đà Nẵng 3 ngày (Ngày 2/3)',
        );
        expect(formatItineraryPickerTitle(singleDay), 'Sơn Trà 1 ngày');
      },
    );
  });

  testWidgets(
    'AddPoiToItineraryDialog appends (Ngày k/N) and keeps groupTrips=false',
    (tester) async {
      final listRepo = _FakeListRepo([
        _summary(
          id: 102,
          title: 'Đà Nẵng 3 ngày',
          tripId: 7,
          dayNo: 2,
          dayCount: 3,
        ),
        _summary(id: 50, title: 'Sơn Trà 1 ngày'),
      ]);
      final useCase = AddPoiToItineraryUseCase(listRepo, _StubItineraryRepo());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPoiToItineraryDialog(poiId: 99, addPoi: useCase),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đà Nẵng 3 ngày (Ngày 2/3)'), findsOneWidget);
      expect(find.text('Sơn Trà 1 ngày'), findsOneWidget);
      expect(listRepo.groupTripsArgs, [false]);
    },
  );

  testWidgets(
    'AddPoiToItineraryDialog replaces boilerplate titles, groups by date, filters by search, and supports create CTA',
    (tester) async {
      final listRepo = _FakeListRepo([
        ItinerarySummary(
          itineraryId: 201,
          schedulingRequestId: 11,
          title: 'Generated itinerary - 19 Dec 2026',
          version: 1,
          status: 'draft',
          validFrom: DateTime.utc(2026, 12, 19, 1, 0),
          validTo: DateTime.utc(2026, 12, 19, 10, 0),
          canManage: true,
          stopCount: 4,
          openNavigationSessionId: null,
          previewStopNames: const ['Chùa Cầu', 'Chợ Hàn', 'Cầu Rồng'],
        ),
        ItinerarySummary(
          itineraryId: 202,
          schedulingRequestId: 12,
          title: 'Generated itinerary - 18 Dec 2026',
          version: 1,
          status: 'active',
          validFrom: DateTime.utc(2026, 12, 18, 2, 0),
          validTo: DateTime.utc(2026, 12, 18, 9, 0),
          canManage: true,
          stopCount: 2,
          openNavigationSessionId: null,
          previewStopNames: const ['Bãi Mỹ Khê'],
        ),
      ]);
      final useCase = AddPoiToItineraryUseCase(listRepo, _StubItineraryRepo());
      var created = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPoiToItineraryDialog(
              poiId: 99,
              poiName: 'Chợ Hàn',
              addPoi: useCase,
              onCreateItinerary: () => created = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Boilerplate titles replaced with scannable stop-based titles
      expect(find.text('Chùa Cầu – Chợ Hàn'), findsOneWidget);
      expect(find.text('Hành trình Bãi Mỹ Khê'), findsOneWidget);
      expect(find.textContaining('4 điểm'), findsOneWidget);
      expect(find.textContaining('19/12/2026'), findsOneWidget);
      expect(find.textContaining('18/12/2026'), findsOneWidget);

      // Search filters case-insensitively without Vietnamese diacritics
      await tester.enterText(
        find.byKey(const Key('add-poi-itinerary-search')),
        'my khe',
      );
      await tester.pumpAndSettle();
      expect(find.text('Hành trình Bãi Mỹ Khê'), findsOneWidget);
      expect(find.text('Chùa Cầu – Chợ Hàn'), findsNothing);

      // Create new itinerary CTA invokes callback
      await tester.tap(find.byKey(const Key('add-poi-create-itinerary')));
      await tester.pumpAndSettle();
      expect(created, isTrue);
    },
  );

  testWidgets(
    'ItinerarySharePicker appends (Ngày k/N) and keeps groupTrips=false',
    (tester) async {
      final listRepo = _FakeListRepo([
        _summary(
          id: 103,
          title: 'Hội An 2 ngày',
          tripId: 9,
          dayNo: 1,
          dayCount: 2,
        ),
        _summary(id: 51, title: 'Mỹ Khê'),
      ]);
      final cubit = ItineraryShareCubit(
        _StubShareRepo(),
        listRepo,
        canShare: (_) => true,
        userId: 1,
        retryStore: ItineraryShareRetryStore(),
      );
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ItinerarySharePicker(cubit: cubit)),
        ),
      );
      await cubit.open(const ChatThreadRef(kind: ChatKind.direct, id: 1));
      await tester.pumpAndSettle();

      expect(find.text('Hội An 2 ngày (Ngày 1/2)'), findsOneWidget);
      expect(find.text('Mỹ Khê'), findsOneWidget);
      expect(listRepo.groupTripsArgs, [false]);
    },
  );
}

final class _FakeListRepo implements ItineraryListRepository {
  _FakeListRepo(this.items);

  final List<ItinerarySummary> items;
  final List<bool> groupTripsArgs = [];

  @override
  Future<ItinerarySummaryPage> listMine({
    int page = 1,
    int pageSize = 20,
    bool groupTrips = false,
  }) async {
    groupTripsArgs.add(groupTrips);
    return ItinerarySummaryPage(
      items: items,
      page: page,
      pageSize: pageSize,
      totalCount: items.length,
    );
  }
}

final class _StubItineraryRepo implements ItineraryRepository {
  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> getById(int itineraryId) =>
      throw UnimplementedError();

  @override
  Future<ItineraryDetail> accept(int itineraryId) => throw UnimplementedError();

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
  }) => throw UnimplementedError();
}

final class _StubShareRepo implements ItineraryShareRepository {
  @override
  Future<ItineraryShareReceipt> share({
    required int itineraryId,
    required ChatThreadRef conversation,
    required String clientRequestId,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryShareSnapshot> snapshot(String shareId) =>
      throw UnimplementedError();
}
