import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/live_offline_package_page.dart';

import '../../support/offline_fixture.dart';
import '../../support/offline_guidance_fixture.dart';

void main() {
  Widget app(FakeOfflineRepository repo) {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              LiveOfflinePackagePage(itineraryId: 10, repository: repo),
        ),
        GoRoute(
          path: AppRoutes.offlineMapPattern,
          builder: (_, state) => Text('map ${state.uri}'),
        ),
        GoRoute(
          path: AppRoutes.offlineItineraryPattern,
          builder: (_, state) => Text('itinerary ${state.uri}'),
        ),
      ],
    );
    return MaterialApp.router(routerConfig: router);
  }

  testWidgets(
    'ready package shows friendly title, storage bar, primary guidance CTA above the fold, and compact management rows',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final repo = FakeOfflineRepository()
        ..manifest = offlineFixture(snapshot: gSnapshot());
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();

      expect(find.text('Dẫn đường ngoại tuyến'), findsOneWidget);
      expect(find.text('Mở lịch trình'), findsOneWidget);
      expect(find.text('Xem bản đồ'), findsOneWidget);
      expect(find.text('Giới hạn gói: 150 MB'), findsOneWidget);
      expect(find.text('QUẢN LÝ DỮ LIỆU GÓI'), findsOneWidget);
      expect(find.text('Kiểm tra phiên bản mới'), findsOneWidget);
      expect(find.text('Xóa dữ liệu ngoại tuyến'), findsOneWidget);

      await tester.tap(find.text('Dẫn đường ngoại tuyến'));
      await tester.pumpAndSettle();
      expect(
        find.text('map /traveler/trips/10/offline/map?guidance=1'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'superseded package highlights update CTA while keeping guidance accessible',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final repo = FakeOfflineRepository()
        ..manifest = offlineFixture(superseded: true, snapshot: gSnapshot());
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();

      expect(find.text('Cập nhật phiên bản mới'), findsOneWidget);
      expect(find.text('Dẫn đường ngoại tuyến'), findsOneWidget);
    },
  );
}
