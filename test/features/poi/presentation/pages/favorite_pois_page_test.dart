import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/list_favorite_pois_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/set_poi_favorite_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/favorite_pois_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/pages/favorite_pois_page.dart';

import '../cubit/favorite_pois_cubit_test.dart';

void main() {
  Future<FavoritePoisCubit> pumpPage(
    WidgetTester tester,
    FakeFavoriteListRepository repository,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cubit = FavoritePoisCubit(
      listFavorites: ListFavoritePoisUseCase(repository),
      setFavorite: SetPoiFavoriteUseCase(repository),
    );
    addTearDown(cubit.close);
    unawaited(cubit.load());
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const FavoritePoisPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('lists favorites on a small screen with large text', (
    tester,
  ) async {
    await pumpPage(tester, FakeFavoriteListRepository(total: 2));

    expect(find.text('Địa điểm yêu thích'), findsOneWidget);
    expect(find.text('2 địa điểm'), findsOneWidget);
    expect(find.byKey(const Key('poi-card-1')), findsOneWidget);
    expect(find.byKey(const Key('poi-card-2')), findsOneWidget);
    final heart = tester.getSize(find.byKey(const Key('remove-favorite-1')));
    expect(heart.width, greaterThanOrEqualTo(48));
    expect(heart.height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('removing a favorite takes its card away', (tester) async {
    await pumpPage(tester, FakeFavoriteListRepository(total: 2));

    await tester.tap(find.byKey(const Key('remove-favorite-1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('poi-card-1')), findsNothing);
    expect(find.byKey(const Key('poi-card-2')), findsOneWidget);
    expect(find.text('1 địa điểm'), findsOneWidget);
  });

  testWidgets('a failed removal keeps the card and shows an error', (
    tester,
  ) async {
    final repository = FakeFavoriteListRepository(total: 2)
      ..saveFailure = const NetworkFailure();
    await pumpPage(tester, repository);

    await tester.tap(find.byKey(const Key('remove-favorite-1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('poi-card-1')), findsOneWidget);
    expect(find.text('2 địa điểm'), findsOneWidget);
    expect(find.textContaining('Chưa gỡ được "Địa điểm 1"'), findsOneWidget);
  });

  testWidgets('no favorites shows the empty state', (tester) async {
    await pumpPage(tester, FakeFavoriteListRepository());

    expect(find.text('Chưa có địa điểm yêu thích'), findsOneWidget);
    expect(find.text('Khám phá địa điểm'), findsOneWidget);
    expect(find.text('Lập lịch chuyến mới'), findsNothing);
  });

  testWidgets('leads to planning and says where the saved places are', (
    tester,
  ) async {
    final cubit = await pumpPage(tester, FakeFavoriteListRepository(total: 2));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              BlocProvider.value(value: cubit, child: const FavoritePoisPage()),
        ),
        GoRoute(
          path: AppRoutes.createItinerary,
          builder: (_, _) => const Scaffold(body: Text('planning form')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.textContaining('mở tab "Yêu thích"'), findsOneWidget);
    await tester.tap(find.text('Lập lịch chuyến mới'));
    await tester.pumpAndSettle();

    expect(find.text('planning form'), findsOneWidget);
  });

  testWidgets('a failed load offers a retry', (tester) async {
    await pumpPage(
      tester,
      FakeFavoriteListRepository(listFailure: const NetworkFailure()),
    );

    expect(find.text('Chưa thể tải danh sách yêu thích'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });
}
