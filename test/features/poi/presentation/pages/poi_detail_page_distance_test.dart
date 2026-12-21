import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_detail_model.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_detail_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_detail_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/pages/poi_detail_page.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_texts.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_location_card.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

import '../../helpers/poi_directions_fakes.dart';

/// Chùa Cầu (POI 356), production response of 20/12/2026.
final _chuaCauJson =
    jsonDecode(
          File(
            'test/fixtures/poi/poi_356_production_20261220.json',
          ).readAsStringSync(),
        )
        as Map<String, Object?>;

class _FixtureRepository implements PoiRepository {
  @override
  Future<PoiDetail> getPoiDetail(int id) async => PoiDetailModel.fromJson(
    _chuaCauJson,
    now: DateTime.utc(2026, 12, 21),
  ).toEntity();

  @override
  Future<PagedPoiResult> getPois(PoiQuery query) => throw UnimplementedError();
}

void main() {
  late FakeRouteDirections directions;
  late FakeRouteOriginService origin;
  final vehicle = straightRouteTo(chuaCau);
  final walking = straightRouteTo(chuaCau, meters: 1800, seconds: 1500);

  setUp(() {
    directions = FakeRouteDirections()
      ..byMode[TransportMode.motorbike] = vehicle
      ..byMode[TransportMode.walking] = walking;
    origin = FakeRouteOriginService();
    serviceLocator
        .registerFactoryParam<PoiRoutePreviewCubit, NavigationCoordinate, void>(
          (destination, _) => PoiRoutePreviewCubit(
            destination: destination,
            directions: directions,
            originService: origin,
            // 21:00 in Vietnam.
            clock: () => DateTime.utc(2026, 12, 21, 14),
          ),
        );
  });

  tearDown(() => serviceLocator.unregister<PoiRoutePreviewCubit>());

  Future<void> pumpDetail(
    WidgetTester tester, {
    bool isTraveler = false,
    String location = '/explore/poi/356',
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final cubit = PoiDetailCubit(GetPoiDetailUseCase(_FixtureRepository()));
    addTearDown(cubit.close);
    await cubit.load('356');
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/explore/poi/:id',
          builder: (_, state) => BlocProvider.value(
            value: cubit,
            child: PoiDetailPage(isTraveler: isTraveler),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Finder inRow(TransportMode mode, String text) => find.descendant(
    of: find.byKey(ValueKey('poi-distance-${mode.name}')),
    matching: find.text(text),
  );

  for (final isTraveler in [false, true]) {
    testWidgets('offers the distance and no guidance (traveler: $isTraveler), '
        'even from an old ?navigate=1 link', (tester) async {
      await pumpDetail(
        tester,
        isTraveler: isTraveler,
        location: '/explore/poi/356?navigate=1',
      );
      await show(tester, find.text('Khoảng cách đến đây'));
      expect(find.text('Xem khoảng cách từ vị trí của tôi'), findsOneWidget);
      expect(find.textContaining('dẫn đường'), findsNothing);
      expect(find.textContaining('Dẫn đường'), findsNothing);
    });
  }

  testWidgets('shows walking and vehicle distance, time and arrival on load '
      'when allowed and nearby, without prompting', (tester) async {
    origin.permitted = northOf(chuaCau, 2000);
    await pumpDetail(tester);
    await show(tester, find.byKey(const ValueKey('poi-distance-walking')));

    expect(inRow(TransportMode.motorbike, 'Xe máy / Ô tô'), findsOneWidget);
    expect(inRow(TransportMode.motorbike, '2.0 km · 10 phút'), findsOneWidget);
    expect(
      inRow(TransportMode.motorbike, 'Nếu đi ngay, đến khoảng 21:10'),
      findsOneWidget,
    );
    expect(inRow(TransportMode.walking, 'Đi bộ'), findsOneWidget);
    expect(inRow(TransportMode.walking, '1.8 km · 25 phút'), findsOneWidget);
    expect(
      inRow(TransportMode.walking, 'Nếu đi ngay, đến khoảng 21:25'),
      findsOneWidget,
    );
    expect(origin.requestCount, 0);
    expect(
      tester.widget<PoiLocationCard>(find.byType(PoiLocationCard)).route,
      vehicle,
    );
  });

  testWidgets('tapping walking draws the walking route on the map', (
    tester,
  ) async {
    origin.permitted = northOf(chuaCau, 2000);
    await pumpDetail(tester);
    await show(tester, find.byKey(const ValueKey('poi-distance-walking')));

    await tester.tap(find.byKey(const ValueKey('poi-distance-walking')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<PoiLocationCard>(find.byType(PoiLocationCard)).route,
      walking,
    );
    expect(directions.calls, hasLength(2));
  });

  testWidgets('a mode without a route says why', (tester) async {
    origin.permitted = northOf(chuaCau, 2000);
    directions.byMode[TransportMode.walking] = const NetworkFailure();
    await pumpDetail(tester);
    await show(tester, find.byKey(const ValueKey('poi-distance-walking')));

    expect(
      inRow(
        TransportMode.walking,
        poiRouteFailureMessage(const NetworkFailure()),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the "Xem khoảng cách" shortcut scrolls to the box and asks', (
    tester,
  ) async {
    origin.requested = PoiRouteOrigin(
      access: NavigationLocationAccess.granted,
      coordinate: northOf(chuaCau, 2000),
    );
    await pumpDetail(tester);
    final shortcut = find.byKey(const ValueKey('poi-directions-shortcut'));
    expect(
      find.descendant(of: shortcut, matching: find.text('Xem khoảng cách')),
      findsOneWidget,
    );
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(origin.requestCount, 1);
    expect(
      find.byKey(const ValueKey('poi-distance-motorbike')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('permission denied shows MSG46 with a settings button', (
    tester,
  ) async {
    origin.requested = const PoiRouteOrigin(
      access: NavigationLocationAccess.denied,
    );
    await pumpDetail(tester);
    await show(tester, find.text('Xem khoảng cách từ vị trí của tôi'));
    await tester.tap(find.text('Xem khoảng cách từ vị trí của tôi'));
    await tester.pumpAndSettle();
    expect(find.text(poiLocationPermissionMessage), findsOneWidget);
    await tester.tap(find.text('Mở cài đặt'));
    expect(origin.appSettingsOpened, 1);
  });

  testWidgets('no longer shows the Old Town vehicle-hours notice', (
    tester,
  ) async {
    await pumpDetail(tester);
    await show(tester, find.text('Khoảng cách đến đây'));
    expect(find.textContaining('hạn chế xe'), findsNothing);
  });
}
