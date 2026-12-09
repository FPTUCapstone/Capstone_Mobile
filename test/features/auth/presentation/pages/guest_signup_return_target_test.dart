import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/auth_credentials.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/traveler_registration.dart';
import 'package:trip_mate_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:trip_mate_mobile/features/auth/domain/services/auth_identity_service.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/register_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:trip_mate_mobile/features/auth/presentation/pages/traveler_registration_page.dart';

/// TM-241: a Guest without an account who taps "Đặt tour" must keep the
/// booking return target through Sign In -> Traveler registration -> email
/// verification.
void main() {
  final bookingTarget = AppRoutes.bookTour('rec-101', 'sch-9');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await serviceLocator.reset();
    await configureDependencies(
      config: AppConfig(
        environment: Environment.development,
        apiBaseUrl: Uri.parse('https://api.test.invalid'),
      ),
    );
    await serviceLocator.unregister<RegisterCubit>();
    serviceLocator.registerFactory<RegisterCubit>(
      () => RegisterCubit(_FakeAuthRepository(), _FakeIdentityService()),
    );
  });

  tearDown(() => serviceLocator.reset());

  Future<GoRouter> pumpAuthFlow(WidgetTester tester, String location) async {
    final session = AuthSessionCubit();
    addTearDown(session.close);
    String? from(GoRouterState state) => state.uri.queryParameters['from'];
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: AppRoutes.login,
          builder: (_, state) => LoginPage(returnTo: from(state)),
        ),
        GoRoute(
          path: AppRoutes.travelerRegistration,
          builder: (_, state) =>
              TravelerRegistrationPage(returnTo: from(state)),
        ),
        GoRoute(
          path: AppRoutes.verifyEmail,
          builder: (_, state) => Scaffold(
            body: Text('Verify email from=${from(state)} email=${state.extra}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<AuthSessionCubit>.value(
        value: session,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  String withFrom(String path) =>
      Uri(path: path, queryParameters: {'from': bookingTarget}).toString();

  testWidgets(
    'Sign In -> Tạo tài khoản -> Tài khoản Du khách keeps the booking return target',
    (tester) async {
      final router = await pumpAuthFlow(tester, withFrom(AppRoutes.login));

      await _tapVisible(tester, find.text('Tạo tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tài khoản Du khách'));
      await tester.pumpAndSettle();

      final current = router.routerDelegate.currentConfiguration;
      expect(current.last.matchedLocation, AppRoutes.travelerRegistration);
      expect(current.uri.queryParameters['from'], bookingTarget);
    },
  );

  testWidgets(
    'successful Traveler registration hands the return target to email verification',
    (tester) async {
      await pumpAuthFlow(tester, withFrom(AppRoutes.travelerRegistration));

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Nguyễn Minh An');
      await tester.enterText(fields.at(1), 'guest@example.invalid');
      await tester.enterText(fields.at(3), 'Secret#2026');
      await tester.enterText(fields.at(4), 'Secret#2026');
      await _tapVisible(tester, find.byType(Checkbox));
      await _tapVisible(tester, find.widgetWithText(FilledButton, 'Đăng ký'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Verify email from=$bookingTarget email=guest@example.invalid',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('registration "Đăng nhập" link keeps the return target', (
    tester,
  ) async {
    final router = await pumpAuthFlow(
      tester,
      withFrom(AppRoutes.travelerRegistration),
    );

    final signIn = find.widgetWithText(TextButton, 'Đăng nhập');
    await tester.ensureVisible(signIn);
    await tester.pumpAndSettle();
    await tester.tap(signIn);
    await tester.pumpAndSettle();

    final current = router.routerDelegate.currentConfiguration;
    expect(current.last.matchedLocation, AppRoutes.login);
    expect(current.uri.queryParameters['from'], bookingTarget);
  });

  testWidgets('registration without a return target still verifies plainly', (
    tester,
  ) async {
    final router = await pumpAuthFlow(tester, AppRoutes.login);

    await _tapVisible(tester, find.text('Tạo tài khoản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tài khoản Du khách'));
    await tester.pumpAndSettle();

    final current = router.routerDelegate.currentConfiguration;
    expect(current.last.matchedLocation, AppRoutes.travelerRegistration);
    expect(current.uri.queryParameters.containsKey('from'), isFalse);
  });
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(finder);
  await tester.pump();
}

final class _FakeAuthRepository implements AuthRepository {
  @override
  Future<TravelerRegistrationResult> registerTraveler(
    TravelerRegistration request,
    String firebaseIdToken,
  ) async => TravelerRegistrationResult(
    userId: 41,
    email: request.email,
    fullName: request.fullName,
    role: 'Traveler',
    status: 'PendingEmailVerification',
    emailSent: true,
    messageCode: 'MSG01',
  );

  @override
  Future<AuthSession> verifyEmail(String firebaseIdToken) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> googleAuth(String firebaseIdToken) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> login(
    AuthCredentials request, [
    String? firebaseIdToken,
  ]) => throw UnimplementedError();

  @override
  Future<void> logout(String? refreshToken) => throw UnimplementedError();
}

final class _FakeIdentityService implements AuthIdentityService {
  @override
  Future<String?> get currentUserEmail async => null;

  @override
  Future<String> registerWithEmail({
    required String email,
    required String password,
  }) async => 'firebase-id-token';

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<String> signInWithGoogle() => throw UnimplementedError();

  @override
  Future<String?> refreshIdToken() async => null;

  @override
  Future<bool> get isEmailVerified async => false;

  @override
  Future<void> signOut() async {}
}
