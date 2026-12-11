import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_state.dart';

abstract final class RouteGuards {
  static String? redirect(AuthSessionState session, GoRouterState routerState) {
    final location = routerState.matchedLocation;
    final isAuthRoute = location.startsWith(AppRoutes.authPrefix);
    final isTravelerRoute = _isInScope(location, AppRoutes.travelerPrefix);
    final isOperatorRoute = _isInScope(location, AppRoutes.operatorPrefix);
    final isBookTourRoute = _isBookTourRoute(location);
    final isBookingRefundRoute = _isBookingRefundRoute(location);
    final isProtectedRoute =
        isTravelerRoute ||
        isOperatorRoute ||
        isBookTourRoute ||
        isBookingRefundRoute;

    if (!session.isAuthenticated) {
      if (session.isOfflineReadOnly) {
        if (_isOfflineReadRoute(location)) return null;
        if (location == AppRoutes.splash || location == AppRoutes.guestHome) {
          return AppRoutes.offlinePackages;
        }
      }
      if (isProtectedRoute) {
        return Uri(
          path: AppRoutes.login,
          queryParameters: {'from': routerState.uri.toString()},
        ).toString();
      }
      if (location == AppRoutes.splash) {
        return AppRoutes.guestHome;
      }
      return null;
    }

    final operatorHome = _operatorHome(session);
    final home = homeFor(session);

    // A Guest may reach verification through registration while carrying the
    // same return target as Sign In (TM-241), so both honour it.
    if (location == AppRoutes.login || location == AppRoutes.verifyEmail) {
      return returnTargetAfterSignIn(
            session,
            routerState.uri.queryParameters['from'],
          ) ??
          home;
    }
    if (location == AppRoutes.splash ||
        location == AppRoutes.guestHome ||
        isAuthRoute) {
      return home;
    }
    if (session.role == UserRole.traveler && isOperatorRoute) {
      return AppRoutes.traveler;
    }
    if (session.role == UserRole.tourOperator) {
      if (session.awaitsContractSignature) {
        return [
              AppRoutes.operatorContract,
              AppRoutes.operatorApplication,
              AppRoutes.operatorSupportChat,
              AppRoutes.operatorChangePassword,
            ].contains(location)
            ? null
            : AppRoutes.operatorContract;
      }
      if (isTravelerRoute || isBookTourRoute) {
        return operatorHome;
      }
      if (isBookingRefundRoute && !session.hasOperatorWorkspaceAccess) {
        return operatorHome;
      }
      // A non-approved operator may never remain on the approved workspace.
      if (isOperatorRoute &&
          location != AppRoutes.operatorApplication &&
          !(location == AppRoutes.operatorApplicationResubmit &&
              session.mayResubmitOperatorApplication) &&
          !session.hasOperatorWorkspaceAccess) {
        return AppRoutes.operatorApplication;
      }
    }
    return null;
  }

  static bool _isInScope(String path, String prefix) =>
      path == prefix || path.startsWith('$prefix/');

  static bool _isOfflineReadRoute(String location) =>
      location == AppRoutes.offlinePackages ||
      location == AppRoutes.offlineSync ||
      RegExp(
        r'^/traveler/trips/[1-9]\d*/offline(?:/view|/map)?$',
      ).hasMatch(location);

  static bool _isBookTourRoute(String path) =>
      RegExp(r'^/explore/tours/[^/]+/book$').hasMatch(path);

  static bool _isBookingRefundRoute(String path) =>
      RegExp(r'^/bookings/[1-9]\d*/refund$').hasMatch(path);

  // Operator destinations are decided by the backend-issued application
  // status only: approved reaches the workspace; every other value is
  // confined to the application view. Nothing is
  // inferred locally, so unresolved fails closed and never exposes approved
  // Operator content.
  static String _operatorHome(AuthSessionState session) =>
      session.awaitsContractSignature
      ? AppRoutes.operatorContract
      : session.hasOperatorWorkspaceAccess
      ? AppRoutes.operator
      : AppRoutes.operatorApplication;

  /// The landing page of an authenticated [session].
  static String homeFor(AuthSessionState session) =>
      session.role == UserRole.traveler
      ? AppRoutes.traveler
      : _operatorHome(session);

  /// Opens where an authenticated [session] continues after signing in.
  ///
  /// A safe [rawTarget] opens above its parent page (Tour Detail for a
  /// booking, otherwise the role home), so Back never closes the app.
  static void openAfterSignIn(
    GoRouter router,
    AuthSessionState session,
    String? rawTarget,
  ) {
    final home = homeFor(session);
    final target = returnTargetAfterSignIn(session, rawTarget);
    final path = target == null ? home : Uri.parse(target).path;
    if (target == null || path == home) {
      router.go(target ?? home);
      return;
    }
    router.go(
      _isBookTourRoute(path)
          ? path.substring(0, path.length - '/book'.length)
          : home,
    );
    unawaited(router.push(target));
  }

  /// The in-app location a freshly signed-in [session] may return to, or null
  /// when [rawTarget] is missing, external or outside the role's scope.
  static String? returnTargetAfterSignIn(
    AuthSessionState session,
    String? rawTarget,
  ) {
    if (rawTarget == null) return null;
    final target = Uri.tryParse(rawTarget);
    if (target == null ||
        target.hasScheme ||
        target.hasAuthority ||
        !target.path.startsWith('/')) {
      return null;
    }

    if (session.role == UserRole.traveler &&
        (_isInScope(target.path, AppRoutes.travelerPrefix) ||
            _isInScope(target.path, AppRoutes.explore) ||
            _isBookingRefundRoute(target.path))) {
      return target.toString();
    }
    if (session.role == UserRole.tourOperator &&
        ((_isInScope(target.path, AppRoutes.operatorPrefix) &&
                (session.hasOperatorWorkspaceAccess ||
                    (session.awaitsContractSignature &&
                        target.path == AppRoutes.operatorContract) ||
                    target.path == AppRoutes.operatorApplication ||
                    (session.mayResubmitOperatorApplication &&
                        target.path ==
                            AppRoutes.operatorApplicationResubmit))) ||
            (_isBookingRefundRoute(target.path) &&
                session.hasOperatorWorkspaceAccess))) {
      return target.toString();
    }
    return null;
  }
}
