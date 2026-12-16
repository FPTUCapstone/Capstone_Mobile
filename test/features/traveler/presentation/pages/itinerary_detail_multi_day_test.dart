import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/create_travel_group_route_args.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_suggestion_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_detail_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_detail_route_extra.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/itinerary_detail_page.dart';

ItineraryDetail _detail({
  required int id,
  int? tripId = 7,
  int? dayNo = 1,
  int? dayCount = 2,
  String status = 'Draft',
  bool canManage = true,
  int version = 1,
}) => ItineraryDetail(
  itineraryId: id,
  schedulingRequestId: 200 + id,
  title: 'Ngày ${dayNo ?? 1}',
  version: version,
  status: status,
  validFrom: DateTime.utc(2026, 12, 21, 1, 0),
  validTo: DateTime.utc(2026, 12, 21, 12, 0),
  canManage: canManage,
  totalEstimatedCost: 150000,
  totalDurationMinutes: 300,
  tripId: tripId,
  dayNo: dayNo,
  dayCount: dayCount,
  items: [
    ItineraryDetailItem(
      itemId: 1,
      sequenceNo: 1,
      poiId: 12,
      poiName: 'Cầu Rồng',
      category: 'Landmark',
      itemKind: ItineraryItemKind.visit,
      plannedArrival: DateTime.utc(2026, 12, 21, 2, 0),
      plannedDeparture: DateTime.utc(2026, 12, 21, 3, 0),
      travelDurationFromPreviousMinutes: 15,
      stayDurationMinutes: 60,
      estimatedCost: 0,
      isMandatory: true,
      recommendationReason: 'Điểm nổi tiếng',
      isUnavailable: false,
    ),
  ],
);

MultiDayTrip _trip({
  String day1Status = 'Draft',
  String day2Status = 'Draft',
  int day1Late = 0,
  int day2Late = 0,
  List<TripPlace> unplaced = const [],
  bool includeMeta = true,
}) => MultiDayTrip(
  tripId: 7,
  title: 'Đà Nẵng 2 ngày',
  startDate: DateTime.utc(2026, 12, 21),
  dayCount: 2,
  timeZoneId: 'Asia/Ho_Chi_Minh',
  budgetVnd: includeMeta ? 2000000 : null,
  lodging: includeMeta
      ? const TripPlace(poiId: 3801, name: 'Khách sạn Mỹ Khê')
      : null,
  days: [
    TripDaySummary(
      dayNo: 1,
      date: DateTime.utc(2026, 12, 21),
      itineraryId: 101,
      schedulingRequestId: 201,
      status: day1Status,
      validFrom: DateTime.utc(2026, 12, 21, 1, 0),
      validTo: DateTime.utc(2026, 12, 21, 12, 0),
      lateMinutes: day1Late,
      totalEstimatedCost: includeMeta ? 150000 : 0,
      stopCount: 3,
    ),
    TripDaySummary(
      dayNo: 2,
      date: DateTime.utc(2026, 12, 22),
      itineraryId: 102,
      schedulingRequestId: 202,
      status: day2Status,
      validFrom: DateTime.utc(2026, 12, 22, 1, 0),
      validTo: DateTime.utc(2026, 12, 22, 12, 0),
      lateMinutes: day2Late,
      totalEstimatedCost: includeMeta ? 200000 : 0,
      stopCount: 4,
    ),
  ],
  unplacedPlaces: unplaced,
);

void main() {
  Future<GoRouter> pumpMultiDayDetail(
    WidgetTester tester, {
    required _FakeItineraryRepo itineraryRepo,
    required _FakeTripRepo tripRepo,
    ItinerarySuggestionRepository? suggestionRepo,
    int initialItineraryId = 101,
    MultiDayTrip? initialTrip,
    void Function(Object? extra)? onCreateGroup,
  }) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push(
                AppRoutes.itineraryDetailPath(initialItineraryId),
                extra: initialTrip == null
                    ? null
                    : ItineraryDetailRouteExtra(initialTrip: initialTrip),
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.createTravelGroup,
          builder: (_, state) {
            onCreateGroup?.call(state.extra);
            return const Scaffold(body: Text('CREATE_GROUP'));
          },
        ),
        GoRoute(
          path: AppRoutes.itineraryDetail,
          builder: (_, state) {
            final id = int.parse(state.pathParameters['itineraryId']!);
            return BlocProvider(
              key: ValueKey('itinerary-detail-$id'),
              create: (_) => ItineraryDetailCubit(repository: itineraryRepo),
              child: ItineraryDetailPage(
                itineraryId: id,
                useMapbox: false,
                tripRepository: tripRepo,
                suggestionRepository: suggestionRepo,
                initialTrip: ItineraryDetailRouteExtra.initialTripFrom(
                  state.extra,
                  id,
                ),
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets(
    'shows trip header, lodging, unplacedPlaces, day tabs with lateMinutes',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({101: _detail(id: 101)});
      final tripRepo = _FakeTripRepo([
        _trip(
          day2Late: 25,
          unplaced: const [TripPlace(poiId: 40, name: 'Bà Nà Hills')],
        ),
      ]);

      await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
      );

      expect(find.text('Đà Nẵng 2 ngày'), findsOneWidget);
      expect(find.textContaining('Khách sạn Mỹ Khê'), findsOneWidget);
      expect(
        find.byKey(const Key('trip_unplaced_places_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Bà Nà Hills'), findsOneWidget);
      expect(find.byKey(const Key('trip_day_tab_1')), findsOneWidget);
      expect(find.byKey(const Key('trip_day_tab_2')), findsOneWidget);
      expect(find.byKey(const Key('trip_day_late_2')), findsOneWidget);
    },
  );

  testWidgets(
    'the owner creates one travel group for the whole trip from a day',
    (tester) async {
      Object? args;
      await pumpMultiDayDetail(
        tester,
        itineraryRepo: _FakeItineraryRepo({101: _detail(id: 101)}),
        tripRepo: _FakeTripRepo([_trip()]),
        onCreateGroup: (extra) => args = extra,
      );

      final button = find.byKey(const Key('create_travel_group_button'));
      await tester.scrollUntilVisible(
        button,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(find.text('Một nhóm dùng chung cho cả chuyến.'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();

      final group = args! as CreateTravelGroupRouteArgs;
      expect(group.itineraryId, 101);
      expect(group.itineraryTitle, 'Đà Nẵng 2 ngày');
      expect(group.dateRange, allOf(contains('21'), contains('22')));
    },
  );

  testWidgets('a trip member cannot create a travel group', (tester) async {
    await pumpMultiDayDetail(
      tester,
      itineraryRepo: _FakeItineraryRepo({
        101: _detail(id: 101, canManage: false),
      }),
      tripRepo: _FakeTripRepo([_trip()]),
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('create_travel_group_button')), findsNothing);
  });

  testWidgets(
    'switching day tab uses pushReplacement so Back returns to previous screen and fresh GET /trips is called',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({
        101: _detail(id: 101, dayNo: 1),
        102: _detail(id: 102, dayNo: 2),
      });
      final tripRepo = _FakeTripRepo([_trip(), _trip()]);

      final router = await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
      );
      expect(tripRepo.getTripCalls, 1);

      await tester.tap(find.byKey(const Key('trip_day_tab_2')));
      await tester.pumpAndSettle();

      // Fresh page mounted for day 2 and refreshed GET /trips/{tripId}.
      expect(tripRepo.getTripCalls, 2);
      expect(router.state.uri.path, '/traveler/itineraries/102');

      // Back returns directly to /home (pushReplacement did not stack day 1).
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('OPEN'), findsOneWidget);
    },
  );

  testWidgets(
    'initialTrip renders immediately but locks Accept until fresh GET /trips finishes',
    (tester) async {
      final gate = Completer<MultiDayTrip>();
      final itineraryRepo = _FakeItineraryRepo({101: _detail(id: 101)});
      final tripRepo = _FakeTripRepo([], pending: gate);

      final router = GoRouter(
        initialLocation: '/traveler/itineraries/101',
        routes: [
          GoRoute(
            path: AppRoutes.itineraryDetail,
            builder: (_, _) => BlocProvider(
              create: (_) => ItineraryDetailCubit(repository: itineraryRepo),
              child: ItineraryDetailPage(
                itineraryId: 101,
                useMapbox: false,
                tripRepository: tripRepo,
                initialTrip: _trip(),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pump();
      await tester.pump();

      // Header from initialTrip is shown, but Accept button is locked while GET /trips is in flight.
      expect(find.text('Đà Nẵng 2 ngày'), findsOneWidget);
      final acceptBtnFinder = find.widgetWithText(
        FilledButton,
        'Chấp nhận cả chuyến',
      );
      expect(acceptBtnFinder, findsOneWidget);
      expect(tester.widget<FilledButton>(acceptBtnFinder).onPressed, isNull);

      gate.complete(_trip());
      await tester.pumpAndSettle();

      expect(tester.widget<FilledButton>(acceptBtnFinder).onPressed, isNotNull);
    },
  );

  testWidgets(
    'when trip reload fails while old _trip is kept: shows old header/tabs, Retry button, and LOCKS Accept',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({101: _detail(id: 101)});
      final tripRepo = _FakeTripRepo([const ServerFailure(), _trip()]);

      final router = GoRouter(
        initialLocation: '/traveler/itineraries/101',
        routes: [
          GoRoute(
            path: AppRoutes.itineraryDetail,
            builder: (_, _) => BlocProvider(
              create: (_) => ItineraryDetailCubit(repository: itineraryRepo),
              child: ItineraryDetailPage(
                itineraryId: 101,
                useMapbox: false,
                tripRepository: tripRepo,
                initialTrip: _trip(),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      // Old header and tabs remain visible, Retry button appears, Accept is LOCKED.
      expect(find.text('Đà Nẵng 2 ngày'), findsOneWidget);
      expect(find.byKey(const Key('trip_day_tab_2')), findsOneWidget);
      expect(find.byKey(const Key('retry_trip_load_button')), findsOneWidget);
      final acceptBtnFinder = find.widgetWithText(
        FilledButton,
        'Chấp nhận cả chuyến',
      );
      expect(tester.widget<FilledButton>(acceptBtnFinder).onPressed, isNull);

      // Tapping Retry reloads successfully and unlocks Accept.
      await tester.tap(find.byKey(const Key('retry_trip_load_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('retry_trip_load_button')), findsNothing);
      expect(tester.widget<FilledButton>(acceptBtnFinder).onPressed, isNotNull);
    },
  );

  testWidgets(
    'Accept asks confirmation listing other draft days with lateMinutes > 0 and reloads trip on confirm',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({
        101: _detail(id: 101, status: 'Draft'),
      }, acceptResult: _detail(id: 101, status: 'Active'));
      final tripRepo = _FakeTripRepo([
        _trip(day1Status: 'Draft', day2Status: 'Draft', day2Late: 20),
        _trip(day1Status: 'Active', day2Status: 'Active', day2Late: 20),
      ]);

      await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
      );

      await tester.tap(
        find.widgetWithText(FilledButton, 'Chấp nhận cả chuyến'),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('accept_trip_overtime_dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('Ngày 2'), findsWidgets);
      expect(find.textContaining('20 phút'), findsOneWidget);
      expect(itineraryRepo.acceptCalls, 0);

      // Cancel does not call accept.
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(itineraryRepo.acceptCalls, 0);

      // Confirm calls accept and reloads trip.
      await tester.tap(
        find.widgetWithText(FilledButton, 'Chấp nhận cả chuyến'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vẫn chấp nhận cả chuyến'));
      await tester.pumpAndSettle();

      expect(itineraryRepo.acceptCalls, 1);
      expect(tripRepo.getTripCalls, 2);
    },
  );

  testWidgets(
    'Accept button still shows when current day is Active but another day is Draft',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({
        101: _detail(id: 101, status: 'Active'),
      }, acceptResult: _detail(id: 101, status: 'Active'));
      final tripRepo = _FakeTripRepo([
        _trip(day1Status: 'Active', day2Status: 'Draft'),
        _trip(day1Status: 'Active', day2Status: 'Active'),
      ]);

      await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
      );

      expect(
        find.widgetWithText(FilledButton, 'Chấp nhận cả chuyến'),
        findsOneWidget,
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Chấp nhận cả chuyến'),
      );
      await tester.pumpAndSettle();
      expect(itineraryRepo.acceptCalls, 1);
      expect(tripRepo.getTripCalls, 2);
    },
  );

  testWidgets(
    '403 on GET /trips/{id} falls back cleanly without breaking day view',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({
        101: _detail(id: 101, canManage: false),
      });
      final tripRepo = _FakeTripRepo([const PermissionFailure()]);

      await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
      );

      expect(find.text('Cầu Rồng'), findsOneWidget);
      expect(find.byKey(const Key('trip_day_tab_1')), findsNothing);
      expect(find.byKey(const Key('retry_trip_load_button')), findsNothing);
    },
  );

  test(
    'ItineraryDetailCubit resolves stop name for TripPlaceUsedOnAnotherDayFailure',
    () async {
      final repo = _FakeItineraryRepo(
        {101: _detail(id: 101)},
        updateStopsError: const TripPlaceUsedOnAnotherDayFailure(
          poiId: 99,
          dayNo: 2,
        ),
      );
      final cubit = ItineraryDetailCubit(repository: repo);
      addTearDown(cubit.close);

      await cubit.load(101);
      await cubit.insertStop(
        afterPoiId: 12,
        poiId: 99,
        poiName: 'Công viên 29/3',
      );

      expect(
        cubit.state.message,
        'Công viên 29/3 đã có trong Ngày 2 của chuyến đi này.',
      );
    },
  );

  testWidgets(
    'itinerary.invalid_state on accept shows exact message and reloads day + trip',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo(
        {101: _detail(id: 101, status: 'Draft')},
        acceptError: const ConstraintFailure(
          'Lịch trình này đã kết thúc hoặc bị hủy và không thể chỉnh sửa thêm.',
          null,
          true,
        ),
        postErrorDetail: _detail(id: 101, status: 'Completed'),
      );
      final tripRepo = _FakeTripRepo([
        _trip(day1Status: 'Draft', day2Status: 'Draft'),
        _trip(day1Status: 'Completed', day2Status: 'Draft'),
      ]);

      await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
      );
      expect(itineraryRepo.getByIdCalls, 1);
      expect(tripRepo.getTripCalls, 1);

      await tester.tap(
        find.widgetWithText(FilledButton, 'Chấp nhận cả chuyến'),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Lịch trình này đã kết thúc hoặc bị hủy và không thể chỉnh sửa thêm.',
        ),
        findsOneWidget,
      );
      expect(itineraryRepo.getByIdCalls, 2);
      expect(tripRepo.getTripCalls, 2);
      // After reload shows Completed, Accept button is gone.
      expect(
        find.widgetWithText(FilledButton, 'Chấp nhận cả chuyến'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'closed trip day (detail Active, trip day Completed) hides accept, edit, regenerate and add-stop suggestions',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({
        101: _detail(id: 101, status: 'Active', canManage: true),
      });
      final tripRepo = _FakeTripRepo([
        _trip(day1Status: 'Completed', day2Status: 'Draft'),
      ]);

      await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
        suggestionRepo: _FakeSuggestionRepo(),
      );

      expect(find.textContaining('Chấp nhận cả chuyến'), findsNothing);
      expect(find.byKey(const Key('reorder_stops_button')), findsNothing);
      expect(find.text('Chỉnh sửa thứ tự'), findsNothing);
      expect(find.text('Tạo lại lịch trình'), findsNothing);
      expect(find.text('Tùy chỉnh lại'), findsNothing);
      expect(find.text('Xếp lại lịch'), findsNothing);
      expect(find.text('Thêm quán ăn'), findsNothing);
    },
  );

  testWidgets(
    'whole-trip Accept button includes current day late minutes when lateMinutes > 0',
    (tester) async {
      final itineraryRepo = _FakeItineraryRepo({
        101: _detail(id: 101, status: 'Draft', canManage: true),
      });
      final tripRepo = _FakeTripRepo([
        _trip(day1Status: 'Draft', day2Status: 'Draft', day1Late: 15),
      ]);

      await pumpMultiDayDetail(
        tester,
        itineraryRepo: itineraryRepo,
        tripRepo: tripRepo,
      );

      expect(
        find.widgetWithText(
          FilledButton,
          'Chấp nhận cả chuyến (về trễ 15 phút)',
        ),
        findsOneWidget,
      );
    },
  );

  group('sticky bottom bar button labels do not clip at 360dp and 411dp', () {
    void expectButtonLabelNotClipped(WidgetTester tester, String label) {
      final textFinder = find.text(label);
      expect(textFinder, findsOneWidget);
      final buttonFinder = find.ancestor(
        of: textFinder,
        matching: find.byWidgetPredicate(
          (w) => w is FilledButton || w is OutlinedButton,
        ),
      );
      expect(buttonFinder, findsOneWidget);

      final paragraph = tester.renderObject<RenderParagraph>(textFinder);
      final buttonBox = tester.renderObject<RenderBox>(buttonFinder);
      final textRect = tester.getRect(textFinder);
      final buttonRect = tester.getRect(buttonFinder);

      final painter = TextPainter(
        text: paragraph.text,
        textDirection: paragraph.textDirection,
        textAlign: paragraph.textAlign,
        textScaler: paragraph.textScaler,
      )..layout(maxWidth: paragraph.size.width);
      addTearDown(painter.dispose);

      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason: '"$label" exceeded maxLines',
      );
      expect(
        paragraph.size.height,
        greaterThanOrEqualTo(painter.height - 0.5),
        reason:
            '"$label" paragraph height (${paragraph.size.height}) < natural text height (${painter.height})',
      );
      expect(
        buttonBox.size.height,
        greaterThanOrEqualTo(painter.height + 8),
        reason:
            '"$label" button height (${buttonBox.size.height}) too small for text height (${painter.height})',
      );
      expect(
        textRect.top >= buttonRect.top - 0.5 &&
            textRect.bottom <= buttonRect.bottom + 0.5 &&
            textRect.left >= buttonRect.left - 0.5 &&
            textRect.right <= buttonRect.right + 0.5,
        isTrue,
        reason:
            '"$label" text rect $textRect overflows button rect $buttonRect',
      );
    }

    for (final width in [360.0, 411.0]) {
      testWidgets(
        'case A (Draft + late 167m) shows full button labels at ${width.toInt()}dp',
        (tester) async {
          tester.view.physicalSize = Size(width, 840);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final itineraryRepo = _FakeItineraryRepo({
            101: _detail(id: 101, status: 'Draft', canManage: true),
          });
          final tripRepo = _FakeTripRepo([
            _trip(
              day1Status: 'Draft',
              day2Status: 'Draft',
              day1Late: 167,
              includeMeta: false,
            ),
          ]);

          await pumpMultiDayDetail(
            tester,
            itineraryRepo: itineraryRepo,
            tripRepo: tripRepo,
          );

          expectButtonLabelNotClipped(tester, 'Sắp xếp');
          expectButtonLabelNotClipped(
            tester,
            'Chấp nhận cả chuyến (về trễ 167 phút)',
          );
        },
      );

      testWidgets(
        'case B (Active + other Draft, no late) shows all 3 button labels at ${width.toInt()}dp',
        (tester) async {
          tester.view.physicalSize = Size(width, 840);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final itineraryRepo = _FakeItineraryRepo({
            101: _detail(id: 101, status: 'Active', canManage: true),
          });
          final tripRepo = _FakeTripRepo([
            _trip(
              day1Status: 'Active',
              day2Status: 'Draft',
              day1Late: 0,
              includeMeta: false,
            ),
          ]);

          await pumpMultiDayDetail(
            tester,
            itineraryRepo: itineraryRepo,
            tripRepo: tripRepo,
          );

          expectButtonLabelNotClipped(tester, 'Sắp xếp');
          expectButtonLabelNotClipped(tester, 'Bắt đầu dẫn đường');
          expectButtonLabelNotClipped(tester, 'Chấp nhận cả chuyến');
        },
      );

      testWidgets(
        'case B (Active + other Draft + late 167m) shows all 3 button labels at ${width.toInt()}dp',
        (tester) async {
          tester.view.physicalSize = Size(width, 840);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final itineraryRepo = _FakeItineraryRepo({
            101: _detail(id: 101, status: 'Active', canManage: true),
          });
          final tripRepo = _FakeTripRepo([
            _trip(
              day1Status: 'Active',
              day2Status: 'Draft',
              day1Late: 167,
              includeMeta: false,
            ),
          ]);

          await pumpMultiDayDetail(
            tester,
            itineraryRepo: itineraryRepo,
            tripRepo: tripRepo,
          );

          expectButtonLabelNotClipped(tester, 'Sắp xếp');
          expectButtonLabelNotClipped(tester, 'Bắt đầu dẫn đường');
          expectButtonLabelNotClipped(
            tester,
            'Chấp nhận cả chuyến (về trễ 167 phút)',
          );
        },
      );
    }
  });
}

final class _FakeSuggestionRepo implements ItinerarySuggestionRepository {
  @override
  Future<ItinerarySuggestions> getSuggestions({
    required int itineraryId,
    required SuggestionKind kind,
    required int itemId,
    bool indoorOnly = false,
  }) async => ItinerarySuggestions(
    itineraryId: itineraryId,
    kind: kind,
    searchRadiusKm: 10,
    items: const [],
  );

  @override
  Future<void> closeFillPrompt(int itineraryId) async {}
}

final class _FakeItineraryRepo implements ItineraryRepository {
  _FakeItineraryRepo(
    this.details, {
    this.acceptResult,
    this.acceptError,
    this.postErrorDetail,
    this.updateStopsError,
  });

  final Map<int, ItineraryDetail> details;
  final ItineraryDetail? acceptResult;
  final Object? acceptError;
  final ItineraryDetail? postErrorDetail;
  final Object? updateStopsError;
  int acceptCalls = 0;
  int getByIdCalls = 0;

  @override
  Future<ItineraryDetail> getById(int itineraryId) async {
    getByIdCalls++;
    if (getByIdCalls > 1 && postErrorDetail != null) return postErrorDetail!;
    return details[itineraryId]!;
  }

  @override
  Future<ItineraryDetail> accept(int itineraryId) async {
    acceptCalls++;
    if (acceptError != null) throw acceptError!;
    return acceptResult ?? details[itineraryId]!;
  }

  @override
  Future<ItineraryDetail> updateStops({
    required int itineraryId,
    required List<ItineraryStop> stops,
    required String idempotencyKey,
    Map<int, StopRemovalReason> removalReasons = const {},
    bool requireCurrentVersion = false,
  }) async {
    if (updateStopsError != null) throw updateStopsError!;
    return details[itineraryId]!;
  }

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();
}

final class _FakeTripRepo implements TripRepository {
  _FakeTripRepo(List<Object> outcomes, {this.pending})
    : _outcomes = List<Object>.from(outcomes);

  final List<Object> _outcomes;
  final Completer<MultiDayTrip>? pending;
  int getTripCalls = 0;

  @override
  Future<MultiDayTrip> getTrip(int tripId) async {
    getTripCalls++;
    if (pending != null) return pending!.future;
    final next = _outcomes.removeAt(0);
    if (next is MultiDayTrip) return next;
    throw next;
  }

  @override
  Future<MultiDayTrip> createTrip({
    required CreateTripRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();
}
