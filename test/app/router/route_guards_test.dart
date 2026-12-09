import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/route_guards.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/auth_credentials.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/tour_operator_application_status.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/traveler_registration.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_state.dart';

void main() {
  testWidgets('authenticated Traveler leaves Sign In for the Traveler area', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(UserRole.traveler);
    final router = GoRouter(
      initialLocation: AppRoutes.login,
      redirect: (_, state) => RouteGuards.redirect(session, state),
      routes: [
        GoRoute(
          path: AppRoutes.login,
          builder: (_, _) => const Text('Sign In'),
        ),
        GoRoute(
          path: AppRoutes.traveler,
          builder: (_, _) => const Text('Traveler area'),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Traveler area'), findsOneWidget);
    expect(find.text('Sign In'), findsNothing);
  });

  Future<String> resolve(
    WidgetTester tester,
    AuthSessionState session,
    String location,
  ) async {
    final router = GoRouter(
      initialLocation: location,
      redirect: (_, state) => RouteGuards.redirect(session, state),
      routes: [
        GoRoute(
          path: AppRoutes.login,
          builder: (_, _) => const Text('Sign In'),
        ),
        GoRoute(
          path: AppRoutes.traveler,
          builder: (_, _) => const Text('Traveler area'),
        ),
        GoRoute(
          path: AppRoutes.operator,
          builder: (_, _) => const Text('Operator workspace'),
        ),
        GoRoute(
          path: AppRoutes.operatorInbox,
          builder: (_, _) => const Text('Operator notifications'),
        ),
        GoRoute(
          path: AppRoutes.createCoupon,
          builder: (_, _) => const Text('Create coupon'),
        ),
        GoRoute(
          path: AppRoutes.operatorApplication,
          builder: (_, _) => const Text('Operator application'),
        ),
        GoRoute(
          path: AppRoutes.operatorApplicationResubmit,
          builder: (_, _) => const Text('Operator application resubmit'),
        ),
        GoRoute(
          path: AppRoutes.joinTravelGroup,
          builder: (_, _) => const Text('Join Group'),
        ),
        GoRoute(
          path: AppRoutes.tripHistory,
          builder: (_, _) => const Text('Trip history'),
        ),
        GoRoute(
          path: AppRoutes.tripReviewPattern,
          builder: (_, _) => const Text('Trip review'),
        ),
        GoRoute(
          path: AppRoutes.tourDetailPattern,
          builder: (_, _) => const Text('Tour detail'),
        ),
        GoRoute(
          path: AppRoutes.bookTourPattern,
          builder: (_, _) => const Text('Book tour'),
        ),
        GoRoute(
          path: AppRoutes.bookingRefundPattern,
          builder: (_, _) => const Text('Refund progress'),
        ),
        GoRoute(
          path: AppRoutes.splash,
          builder: (_, _) => const Text('Splash'),
        ),
        GoRoute(
          path: AppRoutes.guestHome,
          builder: (_, _) => const Text('Guest home'),
        ),
        GoRoute(
          path: AppRoutes.createItinerary,
          builder: (_, _) => const Text('Create itinerary'),
        ),
        GoRoute(
          path: AppRoutes.verifyEmail,
          builder: (_, _) => const Text('Verify email'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router.routerDelegate.currentConfiguration.last.matchedLocation;
  }

  testWidgets(
    'TM-241: a Traveler verified after sign-up returns to the booking they started',
    (tester) async {
      const session = AuthSessionState.authenticated(UserRole.traveler);
      final verify = Uri(
        path: AppRoutes.verifyEmail,
        queryParameters: {'from': AppRoutes.bookTour('rec-101', 'sch-9')},
      ).toString();

      expect(
        await resolve(tester, session, verify),
        '/explore/tours/rec-101/book',
      );
    },
  );

  testWidgets(
    'TM-241: an external return target after verification falls back to the Traveler home',
    (tester) async {
      const session = AuthSessionState.authenticated(UserRole.traveler);
      for (final target in ['https://example.com', '//example.com/traveler']) {
        final verify = Uri(
          path: AppRoutes.verifyEmail,
          queryParameters: {'from': target},
        ).toString();
        expect(await resolve(tester, session, verify), AppRoutes.traveler);
      }
    },
  );

  testWidgets(
    'TM-241: an unauthenticated Guest may stay on email verification with a return target',
    (tester) async {
      const session = AuthSessionState.unauthenticated();
      final verify = Uri(
        path: AppRoutes.verifyEmail,
        queryParameters: {'from': AppRoutes.bookTour('rec-101', 'sch-9')},
      ).toString();

      expect(await resolve(tester, session, verify), AppRoutes.verifyEmail);
    },
  );

  testWidgets('the operator inbox follows the operator workspace permissions', (
    tester,
  ) async {
    const approved = AuthSessionState.authenticated(
      UserRole.tourOperator,
      applicationStatus: TourOperatorApplicationStatus.approved,
    );
    const pending = AuthSessionState.authenticated(UserRole.tourOperator);
    const traveler = AuthSessionState.authenticated(UserRole.traveler);

    expect(
      await resolve(tester, approved, AppRoutes.operatorInbox),
      AppRoutes.operatorInbox,
    );
    expect(
      await resolve(tester, pending, AppRoutes.operatorInbox),
      AppRoutes.operatorApplication,
    );
    expect(
      await resolve(tester, traveler, AppRoutes.operatorInbox),
      AppRoutes.traveler,
    );
  });

  testWidgets('TourOperator Approved lands on the operator workspace', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(
      UserRole.tourOperator,
      applicationStatus: TourOperatorApplicationStatus.approved,
    );
    expect(await resolve(tester, session, AppRoutes.login), AppRoutes.operator);
  });

  testWidgets('TourOperator PendingApproval lands on the application view', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(
      UserRole.tourOperator,
      applicationStatus: TourOperatorApplicationStatus.pendingApproval,
    );
    expect(
      await resolve(tester, session, AppRoutes.operator),
      AppRoutes.operatorApplication,
    );
  });

  testWidgets('TourOperator Rejected lands on the application view', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(
      UserRole.tourOperator,
      applicationStatus: TourOperatorApplicationStatus.rejected,
    );
    expect(
      await resolve(tester, session, AppRoutes.operator),
      AppRoutes.operatorApplication,
    );
  });

  testWidgets(
    'TourOperator Rejected is permitted to open the resubmit application route',
    (tester) async {
      const session = AuthSessionState.authenticated(
        UserRole.tourOperator,
        applicationStatus: TourOperatorApplicationStatus.rejected,
      );
      expect(
        await resolve(tester, session, AppRoutes.operatorApplicationResubmit),
        AppRoutes.operatorApplicationResubmit,
      );
    },
  );

  testWidgets(
    'TourOperator PendingApproval cannot open the resubmit route directly',
    (tester) async {
      const session = AuthSessionState.authenticated(
        UserRole.tourOperator,
        applicationStatus: TourOperatorApplicationStatus.pendingApproval,
      );
      expect(
        await resolve(tester, session, AppRoutes.operatorApplicationResubmit),
        AppRoutes.operatorApplication,
      );
    },
  );

  testWidgets(
    'TourOperator unresolved cannot open the resubmit route directly',
    (tester) async {
      const session = AuthSessionState.authenticated(UserRole.tourOperator);
      expect(
        await resolve(tester, session, AppRoutes.operatorApplicationResubmit),
        AppRoutes.operatorApplication,
      );
    },
  );

  testWidgets('TourOperator unresolved fails closed to the application view', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(UserRole.tourOperator);
    expect(
      await resolve(tester, session, AppRoutes.operator),
      AppRoutes.operatorApplication,
    );
  });

  testWidgets(
    'non-approved TourOperator cannot open the coupon route directly',
    (tester) async {
      const session = AuthSessionState.authenticated(
        UserRole.tourOperator,
        applicationStatus: TourOperatorApplicationStatus.pendingApproval,
      );
      expect(
        await resolve(tester, session, AppRoutes.createCoupon),
        AppRoutes.operatorApplication,
      );
    },
  );

  testWidgets('Traveler stays on the traveler area', (tester) async {
    const session = AuthSessionState.authenticated(UserRole.traveler);
    expect(
      await resolve(tester, session, AppRoutes.operator),
      AppRoutes.traveler,
    );
  });

  // UC-05 T09: the post-sign-out direction — an unauthenticated session on a
  // protected route must be sent to the sign-in screen by the guard alone.
  testWidgets(
    'an unauthenticated session is sent from protected routes to Sign In',
    (tester) async {
      const session = AuthSessionState.unauthenticated();
      expect(
        await resolve(tester, session, AppRoutes.traveler),
        AppRoutes.login,
      );
      expect(
        await resolve(tester, session, AppRoutes.operator),
        AppRoutes.login,
      );
      expect(
        await resolve(tester, session, AppRoutes.activeTripLive(101)),
        AppRoutes.login,
      );
      expect(
        await resolve(tester, session, AppRoutes.offlinePackage(101)),
        AppRoutes.login,
      );
      expect(
        await resolve(tester, session, AppRoutes.joinTravelGroup),
        AppRoutes.login,
      );
      expect(
        await resolve(tester, session, AppRoutes.bookingRefund('42')),
        AppRoutes.login,
      );
    },
  );

  testWidgets('refund progress is available to the booking traveler', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(UserRole.traveler);
    expect(
      await resolve(tester, session, AppRoutes.bookingRefund('42')),
      AppRoutes.bookingRefund('42'),
    );
  });

  testWidgets('refund progress is available to an approved tour operator', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(
      UserRole.tourOperator,
      applicationStatus: TourOperatorApplicationStatus.approved,
    );
    expect(
      await resolve(tester, session, AppRoutes.bookingRefund('42')),
      AppRoutes.bookingRefund('42'),
    );
  });

  testWidgets(
    'UC-23 Join Travel Group route guard permits Traveler and redirects TourOperator',
    (tester) async {
      // Unauthenticated -> Sign In
      expect(
        await resolve(
          tester,
          const AuthSessionState.unauthenticated(),
          AppRoutes.joinTravelGroup,
        ),
        AppRoutes.login,
      );

      // Authenticated Traveler -> permitted on Join Travel Group
      expect(
        await resolve(
          tester,
          const AuthSessionState.authenticated(UserRole.traveler),
          AppRoutes.joinTravelGroup,
        ),
        AppRoutes.joinTravelGroup,
      );

      // Authenticated TourOperator Approved -> redirected to Operator workspace
      expect(
        await resolve(
          tester,
          const AuthSessionState.authenticated(
            UserRole.tourOperator,
            applicationStatus: TourOperatorApplicationStatus.approved,
          ),
          AppRoutes.joinTravelGroup,
        ),
        AppRoutes.operator,
      );

      // Authenticated TourOperator Pending -> redirected to Operator application view
      expect(
        await resolve(
          tester,
          const AuthSessionState.authenticated(
            UserRole.tourOperator,
            applicationStatus: TourOperatorApplicationStatus.pendingApproval,
          ),
          AppRoutes.joinTravelGroup,
        ),
        AppRoutes.operatorApplication,
      );
    },
  );

  testWidgets(
    'UC-32/33 routes permit Traveler and deny Guest and TourOperator',
    (tester) async {
      for (final route in [
        AppRoutes.tripHistory,
        AppRoutes.tripReview('trip-tour-003'),
      ]) {
        expect(
          await resolve(
            tester,
            const AuthSessionState.unauthenticated(),
            route,
          ),
          AppRoutes.login,
        );
        expect(
          await resolve(
            tester,
            const AuthSessionState.authenticated(UserRole.traveler),
            route,
          ),
          route,
        );
        expect(
          await resolve(
            tester,
            const AuthSessionState.authenticated(
              UserRole.tourOperator,
              applicationStatus: TourOperatorApplicationStatus.approved,
            ),
            route,
          ),
          AppRoutes.operator,
        );
      }
    },
  );

  testWidgets(
    'a local cleanup failure stays on the protected route for retry',
    (tester) async {
      const session = AuthSessionState.authenticated(
        UserRole.traveler,
        errorMessage: AuthSessionCubit.signOutLocalCleanupFailureMessage,
      );

      expect(
        await resolve(tester, session, AppRoutes.traveler),
        AppRoutes.traveler,
      );
      expect(find.text('Traveler area'), findsOneWidget);
      expect(find.text('Sign In'), findsNothing);
    },
  );

  testWidgets(
    'real router does not redirect until pending sign-out completes locally',
    (tester) async {
      final logoutCompleter = Completer<void>();
      final storage = _MemoryStorage({
        AppConstants.accessTokenKey: 'access',
        AppConstants.refreshTokenKey: 'refresh',
        AppConstants.sessionRoleKey: 'traveler',
        AppConstants.keepSignedInKey: 'true',
      });
      final session = AuthSessionCubit(
        _PendingLogoutRepository(logoutCompleter),
        storage,
      );
      addTearDown(session.close);
      await session.restoreSession();

      final router = createAppRouter(session);
      addTearDown(router.dispose);
      router.go(AppRoutes.travelerSettings);
      await tester.pumpWidget(
        BlocProvider<AuthSessionCubit>.value(
          value: session,
          child: BlocListener<AuthSessionCubit, Object?>(
            listener: (_, _) => router.refresh(),
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        AppRoutes.travelerSettings,
      );

      final pending = session.signOut();
      await tester.pump();

      expect(session.state.operation, AuthSessionOperation.signOut);
      expect(session.state.isAuthenticated, isTrue);
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        AppRoutes.travelerSettings,
      );

      logoutCompleter.complete();
      await pending;
      await tester.pumpAndSettle();

      expect(session.state.isAuthenticated, isFalse);
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        AppRoutes.login,
      );
    },
  );

  testWidgets(
    'expired session restores the invitation after Traveler sign in',
    (tester) async {
      const invitation = '/traveler/groups/42/invitation?source=notification';
      var session = const AuthSessionState.authenticated(UserRole.traveler);
      final router = GoRouter(
        initialLocation: invitation,
        redirect: (_, state) => RouteGuards.redirect(session, state),
        routes: [
          GoRoute(
            path: AppRoutes.login,
            builder: (_, _) => const Text('Sign In'),
          ),
          GoRoute(
            path: AppRoutes.traveler,
            builder: (_, _) => const Text('Traveler area'),
          ),
          GoRoute(
            path: AppRoutes.inviteGroupMembers,
            builder: (_, _) => const Text('Invitation'),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Invitation'), findsOneWidget);

      session = const AuthSessionState.unauthenticated();
      router.refresh();
      await tester.pumpAndSettle();

      expect(find.text('Sign In'), findsOneWidget);
      expect(
        router.routeInformationProvider.value.uri.queryParameters['from'],
        invitation,
      );

      session = const AuthSessionState.authenticated(UserRole.traveler);
      router.refresh();
      await tester.pumpAndSettle();

      expect(find.text('Invitation'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.toString(), invitation);
    },
  );

  testWidgets('operator cannot restore a Traveler invitation after sign in', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(
      UserRole.tourOperator,
      applicationStatus: TourOperatorApplicationStatus.approved,
    );
    final login = Uri(
      path: AppRoutes.login,
      queryParameters: {'from': '/traveler/groups/42/invitation'},
    ).toString();

    expect(await resolve(tester, session, login), AppRoutes.operator);
  });

  testWidgets('external return targets fall back to the Traveler home', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(UserRole.traveler);
    for (final target in ['https://example.com', '//example.com/traveler']) {
      final login = Uri(
        path: AppRoutes.login,
        queryParameters: {'from': target},
      ).toString();
      expect(await resolve(tester, session, login), AppRoutes.traveler);
    }
  });

  testWidgets(
    'UC-26: authenticated Traveler is permitted to return to an explore tour detail route from login',
    (tester) async {
      const session = AuthSessionState.authenticated(UserRole.traveler);
      final login = Uri(
        path: AppRoutes.login,
        queryParameters: {'from': '/explore/tours/rec-101'},
      ).toString();

      expect(await resolve(tester, session, login), '/explore/tours/rec-101');
    },
  );

  testWidgets(
    'unauthenticated guest attempting tourRecommendations is redirected to login with from param',
    (tester) async {
      const session = AuthSessionState.unauthenticated();
      final router = GoRouter(
        initialLocation: AppRoutes.tourRecommendations,
        redirect: (_, state) => RouteGuards.redirect(session, state),
        routes: [
          GoRoute(
            path: AppRoutes.login,
            builder: (_, _) => const Text('Sign In'),
          ),
          GoRoute(
            path: AppRoutes.tourRecommendations,
            builder: (_, _) => const Text('Tour Recommendations'),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Tour Recommendations'), findsNothing);
    },
  );

  testWidgets(
    'unauthenticated guest can access tourDetailPattern without redirect',
    (tester) async {
      const session = AuthSessionState.unauthenticated();
      final router = GoRouter(
        initialLocation: AppRoutes.tourDetail('123'),
        redirect: (_, state) => RouteGuards.redirect(session, state),
        routes: [
          GoRoute(
            path: AppRoutes.login,
            builder: (_, _) => const Text('Sign In'),
          ),
          GoRoute(
            path: AppRoutes.tourDetailPattern,
            builder: (_, _) => const Text('Tour Detail 123'),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Tour Detail 123'), findsOneWidget);
      expect(find.text('Sign In'), findsNothing);
    },
  );

  testWidgets(
    'unauthenticated guest is redirected to sign in before booking a tour',
    (tester) async {
      const session = AuthSessionState.unauthenticated();
      final router = GoRouter(
        initialLocation: AppRoutes.bookTour('123', '456'),
        redirect: (_, state) => RouteGuards.redirect(session, state),
        routes: [
          GoRoute(
            path: AppRoutes.login,
            builder: (_, _) => const Text('Sign In'),
          ),
          GoRoute(
            path: AppRoutes.bookTourPattern,
            builder: (_, _) => const Text('Book tour'),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Book tour'), findsNothing);
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        contains('from=%2Fexplore%2Ftours%2F123%2Fbook%3FscheduleId%3D456'),
      );
    },
  );

  testWidgets(
    'unauthenticated guest at splash is routed to Guest Home instead of Login',
    (tester) async {
      const session = AuthSessionState.unauthenticated();
      expect(
        await resolve(tester, session, AppRoutes.splash),
        AppRoutes.guestHome,
      );
    },
  );

  testWidgets('Tour Operator cannot access the Traveler booking route', (
    tester,
  ) async {
    const session = AuthSessionState.authenticated(
      UserRole.tourOperator,
      applicationStatus: TourOperatorApplicationStatus.approved,
    );
    expect(
      await resolve(tester, session, AppRoutes.bookTour('123', '456')),
      AppRoutes.operator,
    );
  });

  // A restored session arrives after the splash has already moved to Guest Home.
  testWidgets('a signed-in account does not stay on Guest Home', (
    tester,
  ) async {
    expect(
      await resolve(
        tester,
        const AuthSessionState.authenticated(
          UserRole.tourOperator,
          applicationStatus: TourOperatorApplicationStatus.approved,
        ),
        AppRoutes.guestHome,
      ),
      AppRoutes.operator,
    );
    expect(
      await resolve(
        tester,
        const AuthSessionState.authenticated(UserRole.traveler),
        AppRoutes.guestHome,
      ),
      AppRoutes.traveler,
    );
  });

  testWidgets('unauthenticated guest remains on Guest Home without redirect', (
    tester,
  ) async {
    const session = AuthSessionState.unauthenticated();
    expect(
      await resolve(tester, session, AppRoutes.guestHome),
      AppRoutes.guestHome,
    );
  });

  testWidgets(
    'authenticated Traveler at splash is routed to Traveler dashboard',
    (tester) async {
      const session = AuthSessionState.authenticated(UserRole.traveler);
      expect(
        await resolve(tester, session, AppRoutes.splash),
        AppRoutes.traveler,
      );
    },
  );

  testWidgets(
    'authenticated approved TourOperator at splash is routed to Operator workspace',
    (tester) async {
      const session = AuthSessionState.authenticated(
        UserRole.tourOperator,
        applicationStatus: TourOperatorApplicationStatus.approved,
      );
      expect(
        await resolve(tester, session, AppRoutes.splash),
        AppRoutes.operator,
      );
    },
  );

  testWidgets(
    'authenticated pending TourOperator at splash is routed to application view',
    (tester) async {
      const session = AuthSessionState.authenticated(
        UserRole.tourOperator,
        applicationStatus: TourOperatorApplicationStatus.pendingApproval,
      );
      expect(
        await resolve(tester, session, AppRoutes.splash),
        AppRoutes.operatorApplication,
      );
    },
  );

  testWidgets(
    'authenticated rejected TourOperator at splash is routed to application view',
    (tester) async {
      const session = AuthSessionState.authenticated(
        UserRole.tourOperator,
        applicationStatus: TourOperatorApplicationStatus.rejected,
      );
      expect(
        await resolve(tester, session, AppRoutes.splash),
        AppRoutes.operatorApplication,
      );
    },
  );

  testWidgets(
    'authenticated Traveler signing in from guest itinerary action returns to createItinerary',
    (tester) async {
      const session = AuthSessionState.authenticated(UserRole.traveler);
      final login = Uri(
        path: AppRoutes.login,
        queryParameters: {'from': AppRoutes.createItinerary},
      ).toString();

      expect(await resolve(tester, session, login), AppRoutes.createItinerary);
    },
  );
}

final class _PendingLogoutRepository implements AuthRepository {
  const _PendingLogoutRepository(this.logoutCompleter);

  final Completer<void> logoutCompleter;

  @override
  Future<void> logout(String? refreshToken) => logoutCompleter.future;

  @override
  Future<AuthSession> googleAuth(String firebaseIdToken) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> login(
    AuthCredentials credentials, [
    String? firebaseIdToken,
  ]) => throw UnimplementedError();

  @override
  Future<TravelerRegistrationResult> registerTraveler(
    TravelerRegistration registration,
    String firebaseIdToken,
  ) => throw UnimplementedError();

  @override
  Future<AuthSession> verifyEmail(String firebaseIdToken) =>
      throw UnimplementedError();
}

final class _MemoryStorage implements SecureStorageService {
  _MemoryStorage(this.values);

  final Map<String, String> values;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<void> deleteAll() async => values.clear();

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}
