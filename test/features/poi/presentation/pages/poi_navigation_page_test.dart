import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_navigation_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/pages/poi_navigation_page.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_detail_content_cards.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_texts.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

import '../../helpers/poi_directions_fakes.dart';

void main() {
  late FakeRouteDirections directions;
  late FakeLocationTracker tracker;

  setUp(() {
    directions = FakeRouteDirections();
    tracker = FakeLocationTracker();
  });

  Future<void> pumpGuidance(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/explore/poi/356',
      routes: [
        GoRoute(
          path: '/explore/poi/:id',
          builder: (_, _) => const Text('POI DETAIL'),
          routes: [
            GoRoute(
              path: 'navigate',
              builder: (_, _) => BlocProvider(
                create: (_) => PoiNavigationCubit(
                  destination: chuaCau,
                  tracker: tracker,
                  directions: directions,
                )..start(),
                child: PoiNavigationPage(
                  poiId: 356,
                  name: 'Chùa Cầu',
                  latitude: chuaCau.latitude,
                  longitude: chuaCau.longitude,
                  clock: () => DateTime(2026, 12, 21, 16),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    unawaited(router.push('/explore/poi/356/navigate'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the next turn, what is left and the arrival time', (
    tester,
  ) async {
    await pumpGuidance(tester);
    expect(find.text('Đang xác định vị trí của bạn…'), findsOneWidget);

    tracker.emit(northOf(chuaCau, 2000));
    await tester.pumpAndSettle();
    expect(find.text('Sau 1.0 km'), findsOneWidget);
    expect(find.text('Rẽ trái vào Trần Phú'), findsOneWidget);
    expect(find.text('2.0 km · 10 phút · Đến lúc 16:10'), findsOneWidget);
    expect(find.text(poiMotorbikeNote), findsOneWidget);
    expect(find.byType(PoiPedestrianZoneNotice), findsOneWidget);
  });

  testWidgets('says when the Traveler has arrived', (tester) async {
    await pumpGuidance(tester);
    tracker.emit(northOf(chuaCau, 2000));
    await tester.pumpAndSettle();
    tracker.emit(northOf(chuaCau, 20), accuracy: 8);
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã đến Chùa Cầu'), findsOneWidget);
    expect(find.text('Xong'), findsOneWidget);
    expect(tracker.isWatching, isFalse);
  });

  testWidgets('permission denied shows MSG46 with settings and retry', (
    tester,
  ) async {
    tracker.access = NavigationLocationAccess.denied;
    await pumpGuidance(tester);
    expect(find.text(poiLocationPermissionMessage), findsOneWidget);
    await tester.tap(find.text('Mở cài đặt'));
    expect(tracker.appSettingsOpened, 1);

    tracker.access = NavigationLocationAccess.granted;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Đang xác định vị trí của bạn…'), findsOneWidget);
  });

  testWidgets('"Kết thúc" stops the GPS and goes back to the POI', (
    tester,
  ) async {
    await pumpGuidance(tester);
    tracker.emit(northOf(chuaCau, 2000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kết thúc'));
    await tester.pumpAndSettle();
    expect(find.text('POI DETAIL'), findsOneWidget);
    expect(tracker.isWatching, isFalse);
  });

  testWidgets('a lost GPS signal shows MSG36 without leaving guidance', (
    tester,
  ) async {
    await pumpGuidance(tester);
    tracker.emit(northOf(chuaCau, 2000));
    await tester.pumpAndSettle();
    tracker.controller!.addError(StateError('gps'));
    await tester.pumpAndSettle();
    expect(find.text(poiSignalLostMessage), findsOneWidget);
    expect(find.text('Rẽ trái vào Trần Phú'), findsOneWidget);
  });
}
