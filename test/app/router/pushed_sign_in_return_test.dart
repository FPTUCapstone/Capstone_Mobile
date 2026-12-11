import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/route_guards.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/tour_operator_application_status.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_state.dart';

const _traveler = AuthSessionState.authenticated(UserRole.traveler);
const _operator = AuthSessionState.authenticated(
  UserRole.tourOperator,
  applicationStatus: TourOperatorApplicationStatus.approved,
);

void main() {
  late AuthSessionState session;

  Future<GoRouter> start(WidgetTester tester, String location) async {
    session = const AuthSessionState.unauthenticated();
    final router = GoRouter(
      initialLocation: location,
      redirect: (_, state) => RouteGuards.redirect(session, state),
      routes: [
        for (final path in [
          AppRoutes.guestHome,
          AppRoutes.login,
          AppRoutes.verifyEmail,
          AppRoutes.traveler,
          AppRoutes.operator,
          AppRoutes.createItinerary,
          AppRoutes.tourDetailPattern,
          AppRoutes.bookTourPattern,
        ])
          GoRoute(path: path, builder: (_, _) => Text(path)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> push(WidgetTester tester, GoRouter router, String path) async {
    unawaited(router.push(path));
    await tester.pumpAndSettle();
  }

  Future<String> signIn(
    WidgetTester tester,
    GoRouter router,
    AuthSessionState next,
  ) async {
    session = next;
    applySessionToRouter(router, next);
    await tester.pumpAndSettle();
    return router.state.uri.toString();
  }

  String loginFrom(String target) =>
      AppRoutes.withReturnTarget(AppRoutes.login, target);

  testWidgets(
    'TM-241: a Guest with an account returns to the booking after signing in from Tour Detail',
    (tester) async {
      final router = await start(tester, AppRoutes.guestHome);
      await push(tester, router, AppRoutes.tourDetail('180'));
      final booking = AppRoutes.bookTour('180', '741');
      await push(tester, router, loginFrom(booking));

      expect(await signIn(tester, router, _traveler), booking);
      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), AppRoutes.tourDetail('180'));
    },
  );

  testWidgets(
    'TM-241: the Guest Home itinerary call to action is honoured after sign-in',
    (tester) async {
      final router = await start(tester, AppRoutes.guestHome);
      await push(tester, router, loginFrom(AppRoutes.createItinerary));

      expect(
        await signIn(tester, router, _traveler),
        AppRoutes.createItinerary,
      );
      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), AppRoutes.traveler);
    },
  );

  testWidgets(
    'sign-in pushed over a public page never stays open once authenticated',
    (tester) async {
      final router = await start(tester, AppRoutes.tourDetail('180'));
      await push(tester, router, AppRoutes.login);

      expect(await signIn(tester, router, _traveler), AppRoutes.traveler);
      expect(router.canPop(), isFalse);
    },
  );

  testWidgets(
    'TM-241: Back from the booking opened after verification shows Tour Detail',
    (tester) async {
      final booking = AppRoutes.bookTour('180', '741');
      final router = await start(
        tester,
        AppRoutes.withReturnTarget(AppRoutes.verifyEmail, booking),
      );

      expect(await signIn(tester, router, _traveler), booking);
      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), AppRoutes.tourDetail('180'));
    },
  );

  testWidgets('unsafe or out-of-role targets fall back to the role home', (
    tester,
  ) async {
    for (final (next, target, home) in [
      (_traveler, 'https://example.com', AppRoutes.traveler),
      (_traveler, AppRoutes.operator, AppRoutes.traveler),
      (_operator, AppRoutes.bookTour('180', '741'), AppRoutes.operator),
    ]) {
      final router = await start(tester, AppRoutes.guestHome);
      await push(tester, router, loginFrom(target));

      expect(await signIn(tester, router, next), home, reason: target);
    }
  });

  testWidgets(
    'a session change keeps pushed pages that are not sign-in screens',
    (tester) async {
      final router = await start(tester, AppRoutes.tourDetail('1'));
      await push(tester, router, AppRoutes.tourDetail('180'));

      expect(
        await signIn(tester, router, _traveler),
        AppRoutes.tourDetail('180'),
      );
      expect(router.canPop(), isTrue);
    },
  );

  testWidgets('an unfinished or failed sign-in keeps the pushed screen', (
    tester,
  ) async {
    final router = await start(tester, AppRoutes.guestHome);
    final login = loginFrom(AppRoutes.bookTour('180', '741'));
    await push(tester, router, login);

    for (final next in [
      const AuthSessionState.loading(),
      const AuthSessionState.failure('Sai mật khẩu'),
    ]) {
      expect(await signIn(tester, router, next), login);
      expect(router.canPop(), isTrue);
    }
  });
}
