import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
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
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_detail_content_cards.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_section.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_texts.dart';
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

  setUp(() {
    directions = FakeRouteDirections();
    origin = FakeRouteOriginService();
    serviceLocator
        .registerFactoryParam<PoiRoutePreviewCubit, NavigationCoordinate, void>(
          (destination, _) => PoiRoutePreviewCubit(
            destination: destination,
            directions: directions,
            originService: origin,
          ),
        );
  });

  tearDown(() => serviceLocator.unregister<PoiRoutePreviewCubit>());

  Future<void> pumpDetail(
    WidgetTester tester, {
    required PoiNavigationAccess access,
    bool openNavigationOnLoad = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final cubit = PoiDetailCubit(GetPoiDetailUseCase(_FixtureRepository()));
    addTearDown(cubit.close);
    await cubit.load('356');
    final router = GoRouter(
      initialLocation: '/explore/poi/356',
      routes: [
        GoRoute(
          path: '/explore/poi/:id',
          builder: (_, state) => BlocProvider.value(
            value: cubit,
            child: PoiDetailPage(
              isTraveler: access == PoiNavigationAccess.start,
              navigationAccess: access,
              openNavigationOnLoad: openNavigationOnLoad,
            ),
          ),
        ),
        GoRoute(
          path: '/traveler/pois/:id/navigate',
          builder: (_, state) => Text('NAV ${state.uri}'),
        ),
        GoRoute(
          path: '/auth/login',
          builder: (_, state) => Text('LOGIN ${state.uri}'),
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

  testWidgets('a guest sees the route box and signs in to start guidance', (
    tester,
  ) async {
    await pumpDetail(tester, access: PoiNavigationAccess.signIn);
    await show(tester, find.text('Chỉ đường đến đây'));
    expect(find.text('Xem tuyến từ vị trí của tôi'), findsOneWidget);
    expect(find.text('Cần đăng nhập để bắt đầu dẫn đường.'), findsOneWidget);

    await show(tester, find.text('Bắt đầu dẫn đường'));
    await tester.tap(find.text('Bắt đầu dẫn đường'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'LOGIN /auth/login?from=${Uri.encodeQueryComponent('/explore/poi/356?navigate=1')}',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a Traveler opens guidance with the chosen mode', (tester) async {
    await pumpDetail(tester, access: PoiNavigationAccess.start);
    await show(tester, find.text('Ô tô'));
    await tester.tap(find.text('Ô tô'));
    await tester.pumpAndSettle();
    await show(tester, find.text('Bắt đầu dẫn đường'));
    await tester.tap(find.text('Bắt đầu dẫn đường'));
    await tester.pumpAndSettle();
    expect(
      find.text('NAV /traveler/pois/356/navigate?mode=car'),
      findsOneWidget,
    );
  });

  testWidgets('a Tour Operator can preview but not start guidance', (
    tester,
  ) async {
    await pumpDetail(tester, access: PoiNavigationAccess.none);
    await show(tester, find.text('Xem tuyến từ vị trí của tôi'));
    expect(find.text('Bắt đầu dẫn đường'), findsNothing);
  });

  testWidgets('draws the route on load when allowed and nearby, no prompt', (
    tester,
  ) async {
    origin.permitted = northOf(chuaCau, 2000);
    await pumpDetail(tester, access: PoiNavigationAccess.signIn);
    await show(tester, find.byKey(const ValueKey('poi-route-summary')));
    expect(find.text('2.0 km · 10 phút (xe máy)'), findsOneWidget);
    expect(origin.requestCount, 0);
    expect(find.text(poiMotorbikeNote), findsOneWidget);
  });

  testWidgets('the shortcut scrolls to the route box and asks for a route', (
    tester,
  ) async {
    origin.requested = PoiRouteOrigin(
      access: NavigationLocationAccess.granted,
      coordinate: northOf(chuaCau, 2000),
    );
    await pumpDetail(tester, access: PoiNavigationAccess.signIn);
    await tester.tap(find.byKey(const ValueKey('poi-directions-shortcut')));
    await tester.pumpAndSettle();
    expect(origin.requestCount, 1);
    expect(
      find.byKey(const ValueKey('poi-route-summary')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('permission denied shows MSG46 with a settings button', (
    tester,
  ) async {
    origin.requested = const PoiRouteOrigin(
      access: NavigationLocationAccess.denied,
    );
    await pumpDetail(tester, access: PoiNavigationAccess.signIn);
    await show(tester, find.text('Xem tuyến từ vị trí của tôi'));
    await tester.tap(find.text('Xem tuyến từ vị trí của tôi'));
    await tester.pumpAndSettle();
    expect(find.text(poiLocationPermissionMessage), findsOneWidget);
    await tester.tap(find.text('Mở cài đặt'));
    expect(origin.appSettingsOpened, 1);
  });

  testWidgets('walking hides the Old Town vehicle notice in the route box', (
    tester,
  ) async {
    await pumpDetail(tester, access: PoiNavigationAccess.signIn);
    await show(tester, find.text('Chỉ đường đến đây'));
    expect(find.byType(PoiPedestrianZoneNotice), findsNWidgets(2));
    await show(tester, find.text('Đi bộ'));
    await tester.tap(find.text('Đi bộ'));
    await tester.pumpAndSettle();
    expect(find.byType(PoiPedestrianZoneNotice), findsOneWidget);
  });

  testWidgets('after signing in for it, guidance opens by itself', (
    tester,
  ) async {
    await pumpDetail(
      tester,
      access: PoiNavigationAccess.start,
      openNavigationOnLoad: true,
    );
    expect(
      find.text('NAV /traveler/pois/356/navigate?mode=motorbike'),
      findsOneWidget,
    );
  });
}
