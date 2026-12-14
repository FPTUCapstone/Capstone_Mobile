import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/reroute_proposal.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/trip_alert.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/recommendation_feedback_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/active_trip_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/demo/active_trip_demo_fixtures.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/demo/demo_navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/active_trip_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/navigation_map_canvas.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/reroute_proposal_sheet.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_alert_banner.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_alerts_sheet.dart';

import '../../../../support/trip_alert_test_data.dart';
import '../cubit/active_trip_cubit_rerouting_test.dart'
    show FakeReroutingRepository, rerouteAlert;
import '../cubit/active_trip_cubit_test.dart';

void main() {
  void usePhoneSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  // The existing RerouteProposalSheet (UC-15) is laid out for wider screens.
  void useWideSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(2400, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Widget buildPage({
    ActiveTripCubit? cubit,
    String? title,
    ItineraryRepository? repository,
    FakeSessionRepository? sessionRepository,
    NavigationLocationTracker? locationTracker,
    bool isDemoMode = false,
  }) {
    return MaterialApp(
      home: ActiveTripPage(
        itineraryId: 101,
        title: title,
        cubit: cubit,
        repository: repository,
        sessionRepository: sessionRepository,
        locationTracker: locationTracker,
        useMapbox: false,
        isDemoMode: isDemoMode,
      ),
    );
  }

  Future<ActiveTripCubit> startedDemoCubit() async {
    final cubit = ActiveTripCubit(
      itineraryId: 101,
      itineraryTitle: 'Đà Nẵng City Explorer',
      sessionRepository: DemoNavigationSessionRepository(),
      initialAlerts: const [],
      isDemoMode: true,
    );
    await cubit.start();
    return cubit;
  }

  group('ActiveTripPage navigation', () {
    for (final (bookingId, expected) in [
      (42, 'notice-42'),
      (null, 'history'),
    ]) {
      testWidgets('an emergency stop leads to $expected', (tester) async {
        usePhoneSurface(tester);
        final repository = FakeSessionRepository();
        final cubit = ActiveTripCubit(
          itineraryId: 101,
          itineraryTitle: 'Trip',
          sessionRepository: repository,
          locationTracker: FakeLocationTracker(),
          idempotencyKey: 'start-key',
        );
        addTearDown(cubit.close);
        await cubit.start();
        final running = cubit.state.session!;
        repository.others[running.sessionId] = NavigationSession(
          sessionId: running.sessionId,
          itineraryId: running.itineraryId,
          itineraryVersion: running.itineraryVersion,
          bookingId: bookingId,
          state: NavigationSessionState.interrupted,
          completionReason: null,
          startedAt: running.startedAt,
          expiresAt: running.expiresAt,
          endedAt: running.startedAt,
          exploringItemId: null,
          nextItemId: null,
          items: running.items,
        );
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => ActiveTripPage(
                itineraryId: 101,
                cubit: cubit,
                useMapbox: false,
              ),
            ),
            GoRoute(
              path: AppRoutes.tripHistory,
              builder: (_, _) => const Text('history'),
            ),
            GoRoute(
              path: AppRoutes.travelerEmergencyPattern,
              builder: (_, state) =>
                  Text('notice-${state.pathParameters.values.single}'),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pump();

        await cubit.refreshSession();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // Android Back must not leave the Traveler without the safety notice.
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Tour đã dừng vì an toàn'), findsOneWidget);

        await tester.tap(find.text('Xem thông báo an toàn'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text(expected), findsOneWidget);
      });
    }

    testWidgets(
      'renders the preview map, target stop, and manual arrival action',
      (tester) async {
        usePhoneSurface(tester);
        final cubit = await startedDemoCubit();

        await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
        await tester.pumpAndSettle();

        expect(find.byType(NavigationMapCanvas), findsOneWidget);
        expect(find.textContaining('CHƯA CẤU HÌNH MAPBOX'), findsOneWidget);
        expect(find.text('Ngũ Hành Sơn'), findsOneWidget);
        expect(find.text('Gợi ý tiếp theo'), findsOneWidget);
        expect(find.text('Bạn chọn'), findsOneWidget);
        expect(find.text('Bắt buộc'), findsNothing);
        expect(find.text('0 / 5 điểm đã đến'), findsOneWidget);
        expect(find.byKey(const Key('manual_arrived_button')), findsOneWidget);
        expect(find.text('Tôi đã đến'), findsOneWidget);

        await cubit.close();
      },
    );

    testWidgets(
      'manual arrival asks for confirmation, then shows the exploring card',
      (tester) async {
        usePhoneSurface(tester);
        final cubit = await startedDemoCubit();
        await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('manual_arrived_button')));
        await tester.pumpAndSettle();
        expect(find.text('Xác nhận đã đến?'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Tôi đã đến'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bạn đang ở Ngũ Hành Sơn'), findsOneWidget);
        expect(find.text('Đang tham quan'), findsOneWidget);
        expect(find.text('1 / 5 điểm đã đến'), findsOneWidget);

        await tester.tap(find.byKey(const Key('depart_button')));
        await tester.pumpAndSettle();

        expect(find.text('Cơm Gà Bà Buội'), findsOneWidget);
        expect(find.text('Đang dẫn đường'), findsOneWidget);

        await cubit.close();
      },
    );

    testWidgets('GPS-detected arrival prompt can be confirmed or postponed', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final cubit = await startedDemoCubit();
      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Điều khiển demo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giả lập đã đến điểm dừng'));
      await tester.pumpAndSettle();

      expect(find.text('Bạn đã đến nơi chưa?'), findsOneWidget);
      await tester.tap(find.text('Chưa đến'));
      await tester.pumpAndSettle();
      expect(cubit.state.arrivalPromptItemId, isNull);
      expect(cubit.state.isExploring, isFalse);

      cubit.demoSimulateArrivalAtNextStop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đúng, tôi đã đến'));
      await tester.pumpAndSettle();

      expect(cubit.state.isExploring, isTrue);
      expect(find.text('Đã đến Ngũ Hành Sơn.'), findsOneWidget);

      await cubit.close();
    });

    testWidgets('skipping warns about mandatory stops and moves on', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final cubit = await startedDemoCubit();
      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('skip_target_button')));
      await tester.pumpAndSettle();

      expect(find.text('Bỏ qua điểm dừng này?'), findsOneWidget);
      expect(
        find.textContaining('Đây là điểm bạn đã chọn khi lập lịch.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Bỏ qua điểm'));
      await tester.pumpAndSettle();

      expect(find.text('Cơm Gà Bà Buội'), findsOneWidget);
      expect(cubit.state.isExploring, isFalse);

      await cubit.close();
    });

    testWidgets('finishing confirms unvisited stops and shows the summary', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final cubit = await startedDemoCubit();
      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('finish_trip_button')));
      await tester.pumpAndSettle();

      expect(find.text('Kết thúc chuyến đi?'), findsOneWidget);
      expect(
        find.textContaining('Còn 5 điểm dừng chưa ghé thăm'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Kết thúc chuyến'));
      await tester.pumpAndSettle();

      expect(find.text('Đã kết thúc dẫn đường'), findsOneWidget);
      expect(find.text('0/5'), findsOneWidget);
      expect(find.text('Về trang chủ'), findsOneWidget);

      await cubit.close();
    });

    testWidgets('the stop list sheet shows statuses and 1-tap actions', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final cubit = await startedDemoCubit();
      await cubit.skipItem(1002);
      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('view_all_stops_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('stops_timeline_sheet')), findsOneWidget);
      expect(find.text('Lộ trình chuyến đi'), findsOneWidget);
      expect(find.textContaining('Đã bỏ qua'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('stops_timeline_sheet')),
          matching: find.text('Đang dẫn đường'),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('stop_navigate_1003')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stop_navigate_1003')));
      await tester.pumpAndSettle();

      expect(cubit.state.targetItemId, 1003);
      expect(find.byKey(const Key('stops_timeline_sheet')), findsNothing);

      await cubit.close();
    });

    testWidgets('GPS ticks do not rebuild the shell; session changes do', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final cubit = await startedDemoCubit();
      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();

      final before = tester.widget<NavigationMapCanvas>(
        find.byType(NavigationMapCanvas),
      );

      cubit.updatePosition(
        NavigationPosition(
          coordinate: const NavigationCoordinate(
            latitude: 16.0544,
            longitude: 108.2022,
          ),
          timestamp: DateTime.now(),
        ),
      );
      await tester.pump();
      final afterGps = tester.widget<NavigationMapCanvas>(
        find.byType(NavigationMapCanvas),
      );
      expect(identical(before, afterGps), isTrue);
      await tester.pump();
      expect(find.textContaining('(đường chim bay)'), findsOneWidget);

      await cubit.skipItem(1001);
      await tester.pump();
      final afterSkip = tester.widget<NavigationMapCanvas>(
        find.byType(NavigationMapCanvas),
      );
      expect(identical(afterGps, afterSkip), isFalse);

      await cubit.close();
    });

    testWidgets('opening the stop list sheet does not rebuild the shell', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final cubit = await startedDemoCubit();
      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();
      final before = tester.widget<NavigationMapCanvas>(
        find.byType(NavigationMapCanvas),
      );

      await tester.tap(find.byKey(const Key('view_all_stops_button')));
      await tester.pumpAndSettle();
      expect(find.text('Lộ trình chuyến đi'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('stops_timeline_sheet')),
          matching: find.text('Đóng'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('stops_timeline_sheet')), findsNothing);
      expect(
        identical(
          before,
          tester.widget<NavigationMapCanvas>(find.byType(NavigationMapCanvas)),
        ),
        isTrue,
      );

      await cubit.close();
    });

    testWidgets('location permission denial offers settings and retry', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final tracker = FakeLocationTracker()
        ..access = NavigationLocationAccess.denied;
      addTearDown(tracker.dispose);

      await tester.pumpWidget(
        buildPage(
          title: 'Real Trip',
          sessionRepository: FakeSessionRepository(),
          locationTracker: tracker,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cần quyền truy cập vị trí'), findsOneWidget);
      expect(find.text('Mở cài đặt'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });
  });

  group('ActiveTripPage start states', () {
    testWidgets('shows a specific error when the trip cannot start', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final sessions = FakeSessionRepository()
        ..startFailure = const NavigationFailure(
          'Only an Active itinerary can be navigated. Accept the itinerary first.',
          reason: NavigationFailureReason.itineraryNotActive,
        );

      await tester.pumpWidget(
        buildPage(title: 'Real Trip', sessionRepository: sessions),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không thể bắt đầu dẫn đường'), findsOneWidget);
      expect(
        find.text(
          'Only an Active itinerary can be navigated. Accept the itinerary first.',
        ),
        findsOneWidget,
      );

      // Retrying cannot make the itinerary Active: only "Quay lại" is offered.
      expect(find.text('Thử lại'), findsNothing);
      expect(find.text('Quay lại'), findsOneWidget);
    });

    testWidgets('offers Retry when the start failed for a network reason', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final sessions = FakeSessionRepository()
        ..startFailure = const NetworkFailure();

      await tester.pumpWidget(
        buildPage(title: 'Real Trip', sessionRepository: sessions),
      );
      await tester.pumpAndSettle();

      expect(find.text('Vui lòng kiểm tra kết nối mạng.'), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Ngũ Hành Sơn'), findsOneWidget);
    });

    testWidgets('offers Resume or End when another trip is in progress', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final sessions = FakeSessionRepository()
        ..startFailure = const NavigationFailure(
          'You already have a trip in progress.',
          reason: NavigationFailureReason.activeSessionExists,
          activeSessionId: 77,
        )
        ..others[77] = ActiveTripDemoFixtures.createDemoSession(
          itineraryId: 55,
          sessionId: 77,
        );

      await tester.pumpWidget(
        buildPage(title: 'Real Trip', sessionRepository: sessions),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Bạn đang dẫn đường một chuyến đi khác'),
        findsOneWidget,
      );
      expect(find.textContaining('Lịch trình #55'), findsOneWidget);
      expect(find.text('Tiếp tục chuyến kia'), findsOneWidget);

      await tester.tap(find.text('Kết thúc chuyến kia & bắt đầu chuyến này'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kết thúc & bắt đầu'));
      await tester.pumpAndSettle();

      expect(sessions.calls, contains('complete:77'));
      expect(find.text('Ngũ Hành Sơn'), findsOneWidget);
    });

    testWidgets('resuming the same trip tells the Traveler', (tester) async {
      usePhoneSurface(tester);
      final sessions = FakeSessionRepository()
        ..startFailure = const NavigationFailure(
          'You already have a trip in progress.',
          reason: NavigationFailureReason.activeSessionExists,
          activeSessionId: 9001,
        )
        ..others[9001] = ActiveTripDemoFixtures.createDemoSession();

      await tester.pumpWidget(
        buildPage(title: 'Real Trip', sessionRepository: sessions),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đã tiếp tục chuyến đi đang diễn ra.'), findsOneWidget);
      expect(find.text('Ngũ Hành Sơn'), findsOneWidget);
    });

    testWidgets('production mode hides DEMO_ONLY controls', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        buildPage(
          title: 'Real Trip',
          sessionRepository: FakeSessionRepository(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Điều khiển demo'), findsNothing);
      expect(find.byIcon(Icons.build_circle_outlined), findsNothing);
    });

    testWidgets('demo mode shows the DEMO_ONLY controls and fixture title', (
      tester,
    ) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(buildPage(isDemoMode: true));
      await tester.pumpAndSettle();

      expect(find.text('Chuyến đi Đà Nẵng trong ngày'), findsOneWidget);
      await tester.tap(find.byTooltip('Điều khiển demo'));
      await tester.pumpAndSettle();
      expect(find.text('Điều khiển thử nghiệm (Demo)'), findsOneWidget);
    });

    testWidgets('loads the itinerary title without fabricating demo titles', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final repo = _FakeItineraryRepository(
        detail: _detail(title: 'Hanoi Heritage Tour'),
      );

      await tester.pumpWidget(
        buildPage(repository: repo, sessionRepository: FakeSessionRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chuyến đi Đà Nẵng trong ngày'), findsNothing);
      expect(find.text('Hanoi Heritage Tour'), findsOneWidget);
    });

    testWidgets('shows loading while metadata is being retrieved', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final completer = Completer<ItineraryDetail>();

      await tester.pumpWidget(
        buildPage(
          repository: _FakeItineraryRepository(completer: completer),
          sessionRepository: FakeSessionRepository(),
        ),
      );
      await tester.pump();

      expect(find.text('Đang tải chuyến đi...'), findsOneWidget);

      completer.complete(_detail(title: 'Saigon Explorer'));
      await tester.pumpAndSettle();
      expect(find.text('Saigon Explorer'), findsOneWidget);
    });

    testWidgets('shows an error when metadata retrieval fails', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        buildPage(repository: _FakeItineraryRepository(shouldThrow: true)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không thể tải chuyến đi'), findsOneWidget);
      expect(find.text('Không thể tải thông tin chuyến đi.'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Quay lại'), findsOneWidget);
    });
  });

  group('ActiveTripPage UC-14/UC-15 alert and reroute UI', () {
    testWidgets('an open alerts sheet shows alerts received afterwards', (
      tester,
    ) async {
      useWideSurface(tester);
      final cubit = ActiveTripCubit(
        itineraryId: 101,
        sessionRepository: DemoNavigationSessionRepository(),
        initialAlerts: TripAlertTestData.sampleAlerts(),
        isDemoMode: true,
      );
      await cubit.start();

      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cảnh báo chuyến đi'));
      await tester.pumpAndSettle();

      expect(find.text('Live weather update'), findsNothing);
      cubit.addAlert(
        TripAlert(
          id: 'live-alert',
          title: 'Live weather update',
          description: 'Heavy rain is approaching the next stop.',
          severity: AlertSeverity.warning,
          type: TripAlertType.weather,
          affectedStopName: 'Next stop',
          timestamp: DateTime(2026, 10, 29),
        ),
      );
      expect(cubit.state.alerts.first.id, 'live-alert');
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(TripAlertsSheet),
          matching: find.text('Live weather update'),
        ),
        findsOneWidget,
      );
      await cubit.close();
    });

    testWidgets('renders the alert banner for an undismissed alert', (
      tester,
    ) async {
      useWideSurface(tester);
      final cubit = ActiveTripCubit(
        itineraryId: 101,
        sessionRepository: DemoNavigationSessionRepository(),
        initialAlerts: TripAlertTestData.sampleAlerts(),
        isDemoMode: true,
      );
      await cubit.start();

      await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
      await tester.pumpAndSettle();

      expect(find.byType(TripAlertBanner), findsOneWidget);
      expect(find.textContaining('Severe weather warning'), findsOneWidget);
      await cubit.close();
    });

    testWidgets(
      'keeps map clear below compact alert banner and collapses bottom panel on toggle',
      (tester) async {
        usePhoneSurface(tester);
        final cubit = ActiveTripCubit(
          itineraryId: 101,
          sessionRepository: DemoNavigationSessionRepository(),
          initialAlerts: TripAlertTestData.sampleAlerts(),
          isDemoMode: true,
        );
        await cubit.start();

        await tester.pumpWidget(buildPage(cubit: cubit, isDemoMode: true));
        await tester.pumpAndSettle();

        final bannerRect = tester.getRect(find.byType(TripAlertBanner));
        final expandedPanelRect = tester.getRect(
          find.byKey(const Key('active_trip_bottom_panel')),
        );
        // Compact banner must stay well above the bottom panel with open map space.
        expect(expandedPanelRect.top - bannerRect.bottom, greaterThan(120));

        // Dismissing the alert works cleanly without being obstructed.
        await tester.tap(find.byTooltip('Đóng cảnh báo'));
        await tester.pumpAndSettle();
        expect(find.byType(TripAlertBanner), findsNothing);

        // Collapsing the bottom panel frees substantial map viewport while
        // keeping primary controls reachable.
        await tester.tap(find.byKey(const Key('bottom_panel_toggle')));
        await tester.pumpAndSettle();
        final collapsedPanelRect = tester.getRect(
          find.byKey(const Key('active_trip_bottom_panel')),
        );
        expect(
          collapsedPanelRect.height,
          lessThan(expandedPanelRect.height - 80),
        );
        expect(find.byKey(const Key('manual_arrived_button')), findsOneWidget);
        expect(find.byKey(const Key('view_all_stops_button')), findsOneWidget);
        expect(find.byKey(const Key('finish_trip_button')), findsOneWidget);

        // Tapping again expands it back.
        await tester.tap(find.byKey(const Key('bottom_panel_toggle')));
        await tester.pumpAndSettle();
        final reExpandedRect = tester.getRect(
          find.byKey(const Key('active_trip_bottom_panel')),
        );
        expect(
          reExpandedRect.height,
          greaterThan(collapsedPanelRect.height + 80),
        );

        await cubit.close();
      },
    );

    Future<(ActiveTripCubit, FakeReroutingRepository)> reroutableCubit() async {
      final rerouting = FakeReroutingRepository(
        TripAlertTestData.sampleRerouteProposal(
          expiresAt: DateTime.now().add(const Duration(minutes: 15)),
        ),
      );
      final cubit = ActiveTripCubit(
        itineraryId: 101,
        itineraryTitle: 'Đà Nẵng City Explorer',
        sessionRepository: DemoNavigationSessionRepository(),
        reroutingRepository: rerouting,
        initialAlerts: const [],
      );
      await cubit.start();
      return (cubit, rerouting);
    }

    testWidgets('accepting the proposal applies the Backend session', (
      tester,
    ) async {
      useWideSurface(tester);
      final (cubit, rerouting) = await reroutableCubit();
      await tester.pumpWidget(buildPage(cubit: cubit));
      await tester.pumpAndSettle();

      await cubit.openRerouteProposal(rerouteAlert());
      await tester.pumpAndSettle();
      expect(find.byType(RerouteProposalSheet), findsOneWidget);
      expect(find.text('Dự báo thời tiết xấu tại Chợ Hàn.'), findsOneWidget);
      expect(find.text('Đã loại khỏi lịch trình: Chợ Hàn'), findsOneWidget);

      await tester.tap(find.text('Chấp nhận đổi lộ trình'));
      await tester.pumpAndSettle();

      expect(find.byType(RerouteProposalSheet), findsNothing);
      expect(rerouting.calls, contains('accept:9001:77'));
      expect(cubit.state.itineraryVersion, 2);
      await cubit.close();
    });

    testWidgets('keeping the current route leaves the version alone', (
      tester,
    ) async {
      useWideSurface(tester);
      final (cubit, rerouting) = await reroutableCubit();
      await tester.pumpWidget(buildPage(cubit: cubit));
      await tester.pumpAndSettle();

      await cubit.openRerouteProposal(rerouteAlert());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giữ lộ trình hiện tại'));
      await tester.pumpAndSettle();

      expect(find.byType(RerouteProposalSheet), findsNothing);
      expect(rerouting.calls, contains('reject:9001:77'));
      expect(cubit.state.itineraryVersion, 1);
      await cubit.close();
    });

    testWidgets('closing the sheet keeps the proposal pending and reopens it', (
      tester,
    ) async {
      useWideSurface(tester);
      final (cubit, rerouting) = await reroutableCubit();
      await tester.pumpWidget(buildPage(cubit: cubit));
      await tester.pumpAndSettle();

      await cubit.openRerouteProposal(rerouteAlert());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Đóng mà không đổi lịch trình'));
      await tester.pumpAndSettle();

      expect(find.byType(RerouteProposalSheet), findsNothing);
      expect(cubit.state.activeRerouteProposal?.status, RerouteStatus.pending);

      await cubit.openRerouteProposal(rerouteAlert());
      await tester.pumpAndSettle();
      expect(find.byType(RerouteProposalSheet), findsOneWidget);
      expect(
        rerouting.calls.where((call) => call.startsWith('get')).length,
        1,
        reason: 'reopening a live proposal does not call the Backend again',
      );
      await cubit.close();
    });

    testWidgets('an expiring proposal closes the open sheet', (tester) async {
      useWideSurface(tester);
      final (cubit, _) = await reroutableCubit();
      await tester.pumpWidget(buildPage(cubit: cubit));
      await tester.pumpAndSettle();
      await cubit.openRerouteProposal(rerouteAlert());
      await tester.pumpAndSettle();
      expect(find.byType(RerouteProposalSheet), findsOneWidget);

      cubit.expireRerouteProposal();
      await tester.pumpAndSettle();

      expect(find.byType(RerouteProposalSheet), findsNothing);
      expect(cubit.state.activeRerouteProposal?.status, RerouteStatus.expired);
      await cubit.close();
    });
  });

  group('ActiveTripPage completion feedback', () {
    const marble = 'Ngũ Hành Sơn';
    const chamMuseum = 'Bảo tàng Điêu khắc Chăm';
    final dialog = find.byKey(const Key('active_trip_completion_dialog'));
    Finder inDialog(Finder finder) =>
        find.descendant(of: dialog, matching: finder);
    List<String?> snackBarTexts(WidgetTester tester) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .toList();

    /// The trip page pushed over a home route, as in the app, so that
    /// "Về trang chủ" has somewhere to go.
    Future<void> pumpOverHome(
      WidgetTester tester,
      ActiveTripCubit cubit, {
      RecommendationFeedbackRepository? feedback,
    }) async {
      usePhoneSurface(tester);
      addTearDown(cubit.close);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('home screen'))),
      );
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (_) => ActiveTripPage(
                  itineraryId: 101,
                  cubit: cubit,
                  feedbackRepository: feedback,
                  useMapbox: false,
                  isDemoMode: true,
                ),
              ),
            ),
      );
      await tester.pumpAndSettle();
    }

    /// Reaches the Marble Mountains (POI 11) and the Cham museum (POI 13),
    /// skips the restaurant in between and ends the trip with two stops left.
    Future<void> finishWithTwoReachedStops(
      WidgetTester tester,
      ActiveTripCubit cubit,
    ) async {
      await cubit.reachItem(1001);
      await cubit.depart();
      await cubit.skipItem(1002);
      await cubit.reachItem(1003);
      await cubit.finish();
      await tester.pumpAndSettle();
    }

    testWidgets('asks about the reached stops only', (tester) async {
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit, feedback: _FakeFeedbackRepository());

      await finishWithTwoReachedStops(tester, cubit);

      expect(find.text('Đã kết thúc dẫn đường'), findsOneWidget);
      expect(inDialog(find.text('2/5')), findsOneWidget);
      expect(inDialog(find.text('Điểm đã đến')), findsOneWidget);
      expect(
        inDialog(find.text('Trải nghiệm các điểm dừng? (tùy chọn)')),
        findsOneWidget,
      );
      expect(inDialog(find.text(marble)), findsOneWidget);
      expect(inDialog(find.text(chamMuseum)), findsOneWidget);
      // Skipped and never-reached stops are not asked about.
      expect(inDialog(find.text('Cơm Gà Bà Buội')), findsNothing);
      expect(inDialog(find.text('Chợ Hàn')), findsNothing);
      expect(find.byTooltip('Thích $marble'), findsOneWidget);
      expect(find.byTooltip('Không thích $marble'), findsOneWidget);
      expect(inDialog(find.byIcon(Icons.thumb_up_outlined)), findsNWidgets(2));
      expect(
        inDialog(find.byIcon(Icons.thumb_down_outlined)),
        findsNWidgets(2),
      );
    });

    testWidgets('sends the chosen thumbs when the traveler leaves', (
      tester,
    ) async {
      final feedback = _FakeFeedbackRepository();
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit, feedback: feedback);
      await finishWithTwoReachedStops(tester, cubit);

      await tester.tap(find.byTooltip('Thích $marble'));
      // Changing one's mind keeps the last answer only.
      await tester.tap(find.byTooltip('Thích $chamMuseum'));
      await tester.pump();
      await tester.tap(find.byTooltip('Không thích $chamMuseum'));
      await tester.pump();

      expect(inDialog(find.byIcon(Icons.thumb_up)), findsOneWidget);
      expect(inDialog(find.byIcon(Icons.thumb_down)), findsOneWidget);
      // Nothing is sent while the dialog is still open.
      expect(feedback.sent, isEmpty);

      await tester.tap(find.text('Về trang chủ'));
      await tester.pumpAndSettle();

      expect(find.text('home screen'), findsOneWidget);
      expect(
        feedback.sent.map(
          (event) => (event.itineraryId, event.poiId, event.liked),
        ),
        [(101, 11, true), (101, 13, false)],
      );
      final eventIds = feedback.sent.map((event) => event.clientEventId);
      expect(eventIds.toSet(), hasLength(2));
      expect(
        eventIds,
        everyElement(
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        ),
      );
    });

    testWidgets('tapping the chosen thumb again clears the answer', (
      tester,
    ) async {
      final feedback = _FakeFeedbackRepository();
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit, feedback: feedback);
      await finishWithTwoReachedStops(tester, cubit);

      await tester.tap(find.byTooltip('Thích $marble'));
      await tester.pump();
      expect(inDialog(find.byIcon(Icons.thumb_up)), findsOneWidget);

      await tester.tap(find.byTooltip('Thích $marble'));
      await tester.pump();
      expect(inDialog(find.byIcon(Icons.thumb_up)), findsNothing);

      await tester.tap(find.text('Về trang chủ'));
      await tester.pumpAndSettle();

      expect(find.text('home screen'), findsOneWidget);
      expect(feedback.sent, isEmpty);
    });

    testWidgets('leaving without an answer sends nothing', (tester) async {
      final feedback = _FakeFeedbackRepository();
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit, feedback: feedback);
      await finishWithTwoReachedStops(tester, cubit);

      await tester.tap(find.text('Về trang chủ'));
      await tester.pumpAndSettle();

      expect(find.text('home screen'), findsOneWidget);
      expect(feedback.sent, isEmpty);
    });

    testWidgets('still goes home when sending fails', (tester) async {
      final feedback = _FakeFeedbackRepository()
        ..failure = const NetworkFailure();
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit, feedback: feedback);
      await finishWithTwoReachedStops(tester, cubit);

      await tester.tap(find.byTooltip('Thích $marble'));
      await tester.tap(find.byTooltip('Không thích $chamMuseum'));
      await tester.pump();
      // The trip's own "Arrived at ..." message may still be showing.
      final messagesBefore = snackBarTexts(tester);
      await tester.tap(find.text('Về trang chủ'));
      await tester.pumpAndSettle();

      expect(find.text('home screen'), findsOneWidget);
      // Both were tried; neither failure reached the traveler.
      expect(feedback.sent, hasLength(2));
      expect(snackBarTexts(tester), messagesBefore);
      expect(tester.takeException(), isNull);
    });

    testWidgets('does not wait for a send that never answers', (tester) async {
      final feedback = _FakeFeedbackRepository()..neverAnswers = true;
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit, feedback: feedback);
      await finishWithTwoReachedStops(tester, cubit);

      await tester.tap(find.byTooltip('Thích $marble'));
      await tester.tap(find.byTooltip('Thích $chamMuseum'));
      await tester.pump();
      await tester.tap(find.text('Về trang chủ'));
      await tester.pumpAndSettle();

      expect(find.text('home screen'), findsOneWidget);
      // The second answer is not held back by the first.
      expect(feedback.sent, hasLength(2));
    });

    testWidgets('does not ask when feedback cannot be sent', (tester) async {
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit);

      await finishWithTwoReachedStops(tester, cubit);

      expect(inDialog(find.text('2/5')), findsOneWidget);
      expect(find.text('Trải nghiệm các điểm dừng? (tùy chọn)'), findsNothing);
      expect(inDialog(find.byIcon(Icons.thumb_up_outlined)), findsNothing);
      expect(find.text('Về trang chủ'), findsOneWidget);
    });

    testWidgets('does not ask when no stop was reached', (tester) async {
      final cubit = await startedDemoCubit();
      await pumpOverHome(tester, cubit, feedback: _FakeFeedbackRepository());

      await cubit.finish();
      await tester.pumpAndSettle();

      expect(inDialog(find.text('0/5')), findsOneWidget);
      expect(find.text('Trải nghiệm các điểm dừng? (tùy chọn)'), findsNothing);
    });

    testWidgets('a long list of reached stops scrolls inside the dialog', (
      tester,
    ) async {
      final feedback = _FakeFeedbackRepository();
      final template = ActiveTripDemoFixtures.createDemoSession();
      final session = template.copyWith(
        items: [
          for (var number = 1; number <= 30; number++)
            NavigationSessionItem(
              itemId: 2000 + number,
              sequenceNo: number,
              poiId: 500 + number,
              poiName: 'Stop $number',
              latitude: 16,
              longitude: 108,
              plannedArrival: template.startedAt,
              plannedDeparture: template.startedAt,
              isMandatory: false,
              status: NavigationItemStatus.reached,
              reachedAt: template.startedAt,
              skippedAt: null,
            ),
        ],
      );
      final cubit = ActiveTripCubit(
        itineraryId: 101,
        itineraryTitle: 'Long trip',
        sessionRepository: DemoNavigationSessionRepository(
          initialSession: session,
        ),
        initialAlerts: const [],
        isDemoMode: true,
      );
      await cubit.start();
      await pumpOverHome(tester, cubit, feedback: feedback);

      await cubit.finish();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Hoàn thành chuyến đi!'), findsOneWidget);
      // The button stays on screen; the last stop is reached by scrolling.
      expect(find.text('Về trang chủ').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Không thích Stop 30').hitTestable(), findsNothing);

      await tester.ensureVisible(find.byTooltip('Không thích Stop 30'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Không thích Stop 30'));
      await tester.pump();
      await tester.tap(find.text('Về trang chủ'));
      await tester.pumpAndSettle();

      expect(find.text('home screen'), findsOneWidget);
      expect(
        feedback.sent.map(
          (event) => (event.itineraryId, event.poiId, event.liked),
        ),
        [(101, 530, false)],
      );
    });
  });
}

final class _FakeFeedbackRepository
    implements RecommendationFeedbackRepository {
  final sent =
      <({String clientEventId, int itineraryId, int poiId, bool liked})>[];
  Failure? failure;
  bool neverAnswers = false;

  @override
  Future<void> sendStopFeedback({
    required String clientEventId,
    required int itineraryId,
    required int poiId,
    required bool liked,
  }) async {
    sent.add((
      clientEventId: clientEventId,
      itineraryId: itineraryId,
      poiId: poiId,
      liked: liked,
    ));
    if (neverAnswers) await Completer<void>().future;
    if (failure case final failure?) throw failure;
  }
}

ItineraryDetail _detail({required String title}) => ItineraryDetail(
  itineraryId: 101,
  schedulingRequestId: 1,
  title: title,
  version: 1,
  status: 'Active',
  validFrom: null,
  validTo: null,
  canManage: true,
  totalEstimatedCost: 150000,
  totalDurationMinutes: 180,
  items: const [],
);

final class _FakeItineraryRepository implements ItineraryRepository {
  _FakeItineraryRepository({
    this.detail,
    this.completer,
    this.shouldThrow = false,
  });

  final ItineraryDetail? detail;
  final Completer<ItineraryDetail>? completer;
  final bool shouldThrow;

  @override
  Future<ItineraryDetail> getById(int itineraryId) async {
    if (shouldThrow) throw Exception('Server unreachable');
    if (completer != null) return completer!.future;
    return detail ?? _detail(title: 'Sample Trip');
  }

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();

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
