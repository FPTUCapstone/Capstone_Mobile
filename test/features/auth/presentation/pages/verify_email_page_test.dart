import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/core/error/exceptions.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/auth_credentials.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/traveler_registration.dart';
import 'package:trip_mate_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:trip_mate_mobile/features/auth/domain/services/auth_identity_service.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:trip_mate_mobile/features/auth/presentation/pages/verify_email_page.dart';

void main() {
  group('VerifyEmailPage', () {
    testWidgets(
      'does not render a stale sign-in error after registration navigation',
      (tester) async {
        final cubit = AuthSessionCubit(
          FakeAuthRepository(
            loginError: const ServerException(
              'Invalid email or password. Please try again.',
              'auth.invalid_credentials',
              401,
            ),
          ),
          FakeSecureStorageService(),
          FakeFirebaseAuthService(),
        );
        await cubit.signIn(email: 'old@example.com', password: 'wrong');

        await tester.pumpWidget(
          _testApp(cubit: cubit, email: 'new.traveler@example.com'),
        );

        expect(find.text('Xác minh email'), findsOneWidget);
        expect(find.text('n***@example.com'), findsOneWidget);
        expect(
          find.text('Invalid email or password. Please try again.'),
          findsNothing,
        );
      },
    );

    testWidgets('shows only a masked email supplied through route memory', (
      tester,
    ) async {
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            FakeFirebaseAuthService(),
          ),
          email: 'person@example.com',
        ),
      );

      expect(find.text('p***@example.com'), findsOneWidget);
      expect(find.text('person@example.com'), findsNothing);
    });

    testWidgets(
      'reads the email from GoRouter extra without putting it in URL',
      (tester) async {
        final cubit = AuthSessionCubit(
          FakeAuthRepository(),
          FakeSecureStorageService(),
          FakeFirebaseAuthService(),
        );
        final router = GoRouter(
          initialLocation: '/start',
          routes: [
            GoRoute(
              path: '/start',
              builder: (_, _) => const Scaffold(body: Text('Start')),
            ),
            GoRoute(
              path: '/verify',
              builder: (_, state) =>
                  VerifyEmailPage(email: state.extra as String?),
            ),
          ],
        );
        await tester.pumpWidget(
          BlocProvider<AuthSessionCubit>(
            create: (_) => cubit,
            child: MaterialApp.router(routerConfig: router),
          ),
        );

        router.go('/verify', extra: 'route@example.com');
        await tester.pumpAndSettle();

        expect(router.routeInformationProvider.value.uri.query, isEmpty);
        expect(find.text('r***@example.com'), findsOneWidget);
        expect(find.text('route@example.com'), findsNothing);
      },
    );

    testWidgets('falls back to the masked current Firebase user email', (
      tester,
    ) async {
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            FakeFirebaseAuthService(firebaseEmail: 'fallback@example.com'),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('f***@example.com'), findsOneWidget);
      expect(find.text('fallback@example.com'), findsNothing);
    });

    testWidgets('keeps the verification actions available when email is absent', (
      tester,
    ) async {
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            FakeFirebaseAuthService(
              sendEmailVerificationError: const AuthIdentityException(
                AuthIdentityFailure.noCurrentUser,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Tôi đã xác minh email'), findsOneWidget);
      expect(find.text('Gửi lại email xác minh'), findsOneWidget);
      expect(find.textContaining('@'), findsNothing);

      await tester.tap(find.text('Gửi lại email xác minh'));
      await tester.pump();

      expect(
        find.text(
          'Phiên xác minh đã hết hạn. Vui lòng đăng nhập để yêu cầu liên kết xác minh mới.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('resend success starts and completes a 60-second cooldown', (
      tester,
    ) async {
      final firebase = FakeFirebaseAuthService();
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            firebase,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Gửi lại email xác minh'));
      await tester.pump();

      expect(firebase.sendEmailVerificationCalls, 1);
      expect(
        find.text(
          'Liên kết xác minh mới đã được gửi đến địa chỉ email của bạn.',
        ),
        findsOneWidget,
      );
      expect(find.text('Gửi lại email (60s)'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
        isNull,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Gửi lại email (59s)'), findsOneWidget);

      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Gửi lại email xác minh'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
        isNotNull,
      );
    });

    testWidgets('resend loading prevents UI double-submit', (tester) async {
      final completer = Completer<void>();
      final firebase = FakeFirebaseAuthService(
        sendEmailVerificationCompleter: completer,
      );
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            firebase,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Gửi lại email xác minh'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton).first);
      await tester.pump();

      expect(firebase.sendEmailVerificationCalls, 1);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
        isNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNull,
      );
      expect(
        tester.widget<TextButton>(find.byType(TextButton)).onPressed,
        isNull,
      );

      completer.complete();
      await tester.pump();
    });

    testWidgets('disposes the resend countdown when leaving the page', (
      tester,
    ) async {
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            FakeFirebaseAuthService(),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Gửi lại email xác minh'));
      await tester.pump();

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(seconds: 61));

      expect(tester.takeException(), isNull);
    });

    testWidgets('rate-limited resend shows a safe error and starts cooldown', (
      tester,
    ) async {
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            FakeFirebaseAuthService(
              sendEmailVerificationError: const AuthIdentityException(
                AuthIdentityFailure.tooManyRequests,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Gửi lại email xác minh'));
      await tester.pump();

      expect(
        find.text(
          'Bạn đã gửi lại quá nhiều lần. Vui lòng đợi vài phút rồi thử lại.',
        ),
        findsOneWidget,
      );
      expect(find.text('Gửi lại email (60s)'), findsOneWidget);
    });

    testWidgets('network failure while resending shows a safe error', (
      tester,
    ) async {
      await tester.pumpWidget(
        _testApp(
          cubit: AuthSessionCubit(
            FakeAuthRepository(),
            FakeSecureStorageService(),
            FakeFirebaseAuthService(
              sendEmailVerificationError: const AuthIdentityException(
                AuthIdentityFailure.network,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Gửi lại email xác minh'));
      await tester.pump();

      expect(
        find.text(
          'TripMate tạm thời không thể xử lý yêu cầu của bạn. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
        findsOneWidget,
      );
      expect(find.text('Gửi lại email xác minh'), findsOneWidget);
    });

    testWidgets('unverified email stays on the page with an actionable error', (
      tester,
    ) async {
      final cubit = AuthSessionCubit(
        FakeAuthRepository(),
        FakeSecureStorageService(),
        FakeFirebaseAuthService(emailVerified: false),
      );
      await tester.pumpWidget(_routerTestApp(cubit));

      await tester.tap(find.text('Tôi đã xác minh email'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Xác minh email'), findsOneWidget);
      expect(
        find.text('Vui lòng xác minh email trước khi tiếp tục.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'unverified check exits loading and keeps an active resend countdown running',
      (tester) async {
        final repository = FakeAuthRepository();
        final cubit = AuthSessionCubit(
          repository,
          FakeSecureStorageService(),
          FakeFirebaseAuthService(emailVerified: false),
        );
        await tester.pumpWidget(_routerTestApp(cubit));

        await tester.tap(find.text('Gửi lại email xác minh'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 7));
        expect(find.text('Gửi lại email (53s)'), findsOneWidget);

        await tester.tap(find.text('Tôi đã xác minh email'));
        await tester.pump();

        expect(cubit.state.isLoading, isFalse);
        expect(
          find.text('Vui lòng xác minh email trước khi tiếp tục.'),
          findsOneWidget,
        );
        expect(find.text('Tôi đã xác minh email'), findsOneWidget);
        expect(repository.verifyEmailCalls, 0);

        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Gửi lại email (52s)'), findsOneWidget);
      },
    );

    testWidgets('backend verification failure stays on page without a session', (
      tester,
    ) async {
      final storage = FakeSecureStorageService();
      final cubit = AuthSessionCubit(
        FakeAuthRepository(
          verifyEmailError: const ServerException(
            'TripMate tạm thời không thể xử lý yêu cầu của bạn. Vui lòng kiểm tra kết nối mạng và thử lại.',
            'MSG127',
            500,
          ),
        ),
        storage,
        FakeFirebaseAuthService(refreshToken: 'refreshed-token'),
      );
      await tester.pumpWidget(_routerTestApp(cubit));

      await tester.tap(find.text('Tôi đã xác minh email'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Xác minh email'), findsOneWidget);
      expect(
        find.text(
          'TripMate tạm thời không thể xử lý yêu cầu của bạn. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
        findsOneWidget,
      );
      expect(storage.values, isEmpty);
    });

    testWidgets('successful verification navigates to the Traveler area', (
      tester,
    ) async {
      final cubit = AuthSessionCubit(
        FakeAuthRepository(),
        FakeSecureStorageService(),
        FakeFirebaseAuthService(refreshToken: 'refreshed-token'),
      );
      await tester.pumpWidget(_routerTestApp(cubit));

      await tester.tap(find.text('Tôi đã xác minh email'));
      await tester.pumpAndSettle();

      expect(find.text('Traveler destination'), findsOneWidget);
    });

    testWidgets(
      'TM-241: successful verification returns to the booking the Guest started',
      (tester) async {
        final cubit = AuthSessionCubit(
          FakeAuthRepository(),
          FakeSecureStorageService(),
          FakeFirebaseAuthService(refreshToken: 'refreshed-token'),
        );
        await tester.pumpWidget(
          _routerTestApp(cubit, returnTo: '/explore/tours/rec-101/book'),
        );

        await tester.tap(find.text('Tôi đã xác minh email'));
        await tester.pumpAndSettle();

        expect(find.text('Booking destination'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Tour detail destination'), findsOneWidget);
      },
    );

    testWidgets(
      'TM-241: an external return target falls back to the Traveler area',
      (tester) async {
        final cubit = AuthSessionCubit(
          FakeAuthRepository(),
          FakeSecureStorageService(),
          FakeFirebaseAuthService(refreshToken: 'refreshed-token'),
        );
        await tester.pumpWidget(
          _routerTestApp(cubit, returnTo: 'https://example.com'),
        );

        await tester.tap(find.text('Tôi đã xác minh email'));
        await tester.pumpAndSettle();

        expect(find.text('Traveler destination'), findsOneWidget);
      },
    );

    testWidgets('TM-241: Back to sign in keeps the return target', (
      tester,
    ) async {
      final cubit = AuthSessionCubit(
        FakeAuthRepository(),
        FakeSecureStorageService(),
        FakeFirebaseAuthService(),
      );
      await tester.pumpWidget(
        _routerTestApp(cubit, returnTo: '/explore/tours/rec-101/book'),
      );

      await tester.tap(find.text('Quay lại đăng nhập'));
      await tester.pumpAndSettle();

      expect(
        find.text('Sign in destination from=/explore/tours/rec-101/book'),
        findsOneWidget,
      );
    });

    testWidgets('Back to sign in navigates to the sign-in route', (
      tester,
    ) async {
      final cubit = AuthSessionCubit(
        FakeAuthRepository(),
        FakeSecureStorageService(),
        FakeFirebaseAuthService(),
      );
      await tester.pumpWidget(_routerTestApp(cubit));

      await tester.tap(find.text('Quay lại đăng nhập'));
      await tester.pumpAndSettle();

      expect(find.text('Sign in destination'), findsOneWidget);
    });
  });

  testWidgets('LoginPage still renders an invalid-credentials failure', (
    tester,
  ) async {
    final cubit = AuthSessionCubit(
      FakeAuthRepository(
        loginError: const ServerException(
          'Invalid email or password. Please try again.',
          'auth.invalid_credentials',
          401,
        ),
      ),
      FakeSecureStorageService(),
      FakeFirebaseAuthService(),
    );
    await cubit.signIn(email: 'traveler@example.com', password: 'wrong');

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<AuthSessionCubit>.value(
          value: cubit,
          child: const LoginPage(),
        ),
      ),
    );

    expect(
      find.text('Invalid email or password. Please try again.'),
      findsOneWidget,
    );
  });
}

Widget _testApp({required AuthSessionCubit cubit, String? email}) {
  return MaterialApp(
    home: BlocProvider<AuthSessionCubit>(
      create: (_) => cubit,
      child: VerifyEmailPage(email: email),
    ),
  );
}

Widget _routerTestApp(AuthSessionCubit cubit, {String? returnTo}) {
  final router = GoRouter(
    initialLocation: '/verify',
    routes: [
      GoRoute(
        path: '/verify',
        builder: (_, _) => VerifyEmailPage(returnTo: returnTo),
      ),
      GoRoute(
        path: '/auth/login',
        builder: (_, state) => Scaffold(
          body: Text(
            state.uri.queryParameters['from'] == null
                ? 'Sign in destination'
                : 'Sign in destination from=${state.uri.queryParameters['from']}',
          ),
        ),
      ),
      GoRoute(
        path: '/explore/tours/:tourId',
        builder: (_, _) =>
            const Scaffold(body: Text('Tour detail destination')),
      ),
      GoRoute(
        path: '/explore/tours/:tourId/book',
        builder: (_, _) => const Scaffold(body: Text('Booking destination')),
      ),
      GoRoute(
        path: '/traveler',
        builder: (_, _) => const Scaffold(body: Text('Traveler destination')),
      ),
    ],
  );
  return BlocProvider<AuthSessionCubit>(
    create: (_) => cubit,
    child: MaterialApp.router(routerConfig: router),
  );
}

final class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.loginError, this.verifyEmailError});

  final AppException? loginError;
  final AppException? verifyEmailError;
  var verifyEmailCalls = 0;

  @override
  Future<AuthSession> verifyEmail(String firebaseIdToken) async {
    verifyEmailCalls += 1;
    if (verifyEmailError != null) throw verifyEmailError!;
    return _session;
  }

  @override
  Future<AuthSession> googleAuth(String firebaseIdToken) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> login(
    AuthCredentials request, [
    String? firebaseIdToken,
  ]) async {
    if (loginError != null) throw loginError!;
    return _session;
  }

  @override
  Future<TravelerRegistrationResult> registerTraveler(
    TravelerRegistration request,
    String firebaseIdToken,
  ) => throw UnimplementedError();

  @override
  Future<void> logout(String? refreshToken) => throw UnimplementedError();
}

final class FakeSecureStorageService implements SecureStorageService {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<void> deleteAll() async => values.clear();

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

final class FakeFirebaseAuthService implements AuthIdentityService {
  FakeFirebaseAuthService({
    this.firebaseEmail,
    this.emailVerified = true,
    this.refreshError,
    this.refreshToken,
    this.sendEmailVerificationCompleter,
    this.sendEmailVerificationError,
  });

  final String? firebaseEmail;
  final bool emailVerified;
  final Object? refreshError;
  final String? refreshToken;
  final Completer<void>? sendEmailVerificationCompleter;
  final Object? sendEmailVerificationError;
  var sendEmailVerificationCalls = 0;

  @override
  Future<String?> get currentUserEmail async => firebaseEmail;

  @override
  Future<String?> refreshIdToken() async {
    if (refreshError != null) throw refreshError!;
    if (!emailVerified) return null;
    return refreshToken ?? 'refreshed-token';
  }

  @override
  Future<void> sendEmailVerification() async {
    sendEmailVerificationCalls += 1;
    if (sendEmailVerificationError != null) {
      throw sendEmailVerificationError!;
    }
    await sendEmailVerificationCompleter?.future;
  }

  @override
  Future<bool> get isEmailVerified async => emailVerified;

  @override
  Future<String> registerWithEmail({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<String> signInWithGoogle() => throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

// Post-A2 the backend verify-email session always carries the routing identity
// (role + effective status + applicationStatus), so the shared fixture mirrors
// the real Traveler verification response. A role-less response fails closed and
// is covered by the cubit tests instead.
const _session = AuthSession(
  userId: 1,
  status: 'Active',
  role: 'Traveler',
  accessToken: 'backend-access-token',
  refreshToken: 'backend-refresh-token',
);
