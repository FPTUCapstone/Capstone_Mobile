import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/emergency_push_handler.dart';
import 'package:trip_mate_mobile/app/router/app_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/service_push_tap_handler.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/network/session_coordinator.dart';
import 'package:trip_mate_mobile/core/platform/device_window.dart';
import 'package:trip_mate_mobile/core/push/chat_push_hint.dart';
import 'package:trip_mate_mobile/core/push/emergency_push_hint.dart';
import 'package:trip_mate_mobile/core/push/push_device_coordinator.dart';
import 'package:trip_mate_mobile/core/push/trip_push_messaging.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_state.dart';
import 'package:trip_mate_mobile/features/auth/presentation/pages/splash_page.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_retry_store.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/presentation/cubit/operator_safety_reviews_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler_emergency/presentation/cubit/traveler_emergency_notices_cubit.dart';

class TripMateApp extends StatefulWidget {
  const TripMateApp({super.key});

  @override
  State<TripMateApp> createState() => _TripMateAppState();
}

class _TripMateAppState extends State<TripMateApp> with WidgetsBindingObserver {
  GroupLocationPublisher? get _groupLocations =>
      serviceLocator.isRegistered<GroupLocationPublisher>()
      ? serviceLocator<GroupLocationPublisher>()
      : null;
  bool _foregroundForGps = true;

  void _syncGroupLocations() {
    final publisher = _groupLocations;
    if (publisher == null) return;
    final session = _sessionCubit.state;
    final action = !session.isAuthenticated || session.role != UserRole.traveler
        ? publisher.stopAll()
        : _foregroundForGps
        ? publisher.resume()
        : publisher.suspend();
    unawaited(action.catchError((Object _) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foregroundForGps = state == AppLifecycleState.resumed;
    _syncGroupLocations();
  }

  late final AuthSessionCubit _sessionCubit = serviceLocator();
  late final SessionCoordinator _sessionCoordinator = serviceLocator();
  late final GoRouter _router = createAppRouter(_sessionCubit);
  StreamSubscription<TripPushHint>? _pushSubscription;
  StreamSubscription<TripPushHint>? _servicePushSubscription;
  StreamSubscription<EmergencyPushHint>? _emergencyPushSubscription;
  StreamSubscription<ChatPushHint>? _chatPushSubscription;
  AppLifecycleListener? _lifecycle;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  int _authGeneration = 0;
  late final _servicePush = ServicePushTapHandler(
    isTravelerSession: () =>
        mounted &&
        _sessionCubit.state.isAuthenticated &&
        _sessionCubit.state.role == UserRole.traveler,
    sessionGeneration: () => _authGeneration,
    verifyBookingOwner: (bookingId) async {
      if (!serviceLocator.isRegistered<CommercialBookingRepository>()) {
        return false;
      }
      final booking = await serviceLocator<CommercialBookingRepository>()
          .requestById(bookingId);
      return booking.id == bookingId;
    },
    open: (location) => unawaited(_router.push(location)),
  );
  late final _emergencyPush = EmergencyPushHandler(
    open: (location) => _router.push(location),
    refresh: (hint) async => switch (hint) {
      OperatorReviewHint() =>
        await locateOptional<OperatorSafetyReviewsCubit>()?.refresh(),
      TravelerBookingHint() =>
        await locateOptional<TravelerEmergencyNoticesCubit>()?.refresh(),
      // The itinerary page reads the risks itself when it opens.
      TravelerPreTripHint() => null,
    },
    surface: (location) => _messengerKey.currentState?.showSnackBar(
      emergencyUpdateSnackBar(onOpen: () => _router.push(location)),
    ),
    dismissSurface: () => _messengerKey.currentState?.clearSnackBars(),
  );
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sessionCoordinator.register(
      _sessionCubit.handleSessionExpired,
      guarded: (isCurrent) =>
          _sessionCubit.handleSessionExpired(isCurrent: isCurrent),
    );
    if (serviceLocator.isRegistered<PushDeviceCoordinator>()) {
      final push = serviceLocator<PushDeviceCoordinator>();
      _pushSubscription = push.hints.listen(_handlePushHint);
      _servicePushSubscription = push.serviceTaps.listen(
        (hint) => unawaited(_servicePush.handle(hint)),
      );
      _emergencyPushSubscription = push.emergencyHints.listen(
        (hint) => unawaited(_emergencyPush.handle(hint)),
      );
      _chatPushSubscription = push.chatHints.listen(_handleChatPushHint);
      push.listen();
      _lifecycle = AppLifecycleListener(
        onResume: () => unawaited(push.onResumed()),
        // An update announced earlier is stale by the time the app returns. A
        // push can also land during the switch, after onHide has already run.
        onHide: () => _messengerKey.currentState?.clearSnackBars(),
        onShow: () => _messengerKey.currentState?.clearSnackBars(),
      );
    }
    unawaited(_sessionCubit.restoreSession());
  }

  Future<void> _handleChatPushHint(ChatPushHint hint) async {
    final session = _sessionCubit.state;
    if (!session.isAuthenticated) return;
    final basePath = session.role == UserRole.tourOperator
        ? AppRoutes.operatorMessages
        : AppRoutes.travelerMessages;
    final targetPath = Uri(
      path: basePath,
      queryParameters: {
        'kind': conversationKindApiName(hint.thread.kind),
        'threadId': '${hint.thread.id}',
      },
    ).toString();
    if (hint.opened) {
      unawaited(_router.push(targetPath));
      return;
    }
    // Foreground message arrival: show OS heads-up notification + clickable in-app banner.
    unawaited(
      ChannelDeviceWindow.showChatNotification(
        title: hint.notificationTitle,
        body: hint.notificationBody,
        tag: 'chat-${hint.thread.key}',
      ),
    );
    _messengerKey.currentState?.hideCurrentSnackBar();
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        content: Text('${hint.notificationTitle}: ${hint.notificationBody}'),
        action: SnackBarAction(
          label: 'Xem',
          onPressed: () => unawaited(_router.push(targetPath)),
        ),
      ),
    );
  }

  Future<void> _handlePushHint(TripPushHint hint) async {
    if (!hint.opened || hint.sessionId == null) return;
    try {
      final session = await serviceLocator<NavigationSessionRepository>()
          .getById(hint.sessionId!);
      _router.go(
        '${AppRoutes.activeTripLive(session.itineraryId)}'
        '?incidentId=${hint.incidentId}',
      );
    } catch (_) {
      // The push is a hint. A stale or inaccessible session is ignored.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final publisher = _groupLocations;
    if (publisher != null) {
      unawaited(publisher.stopAll().catchError((Object _) {}));
    }
    unawaited(_pushSubscription?.cancel());
    unawaited(_servicePushSubscription?.cancel());
    unawaited(_emergencyPushSubscription?.cancel());
    unawaited(_chatPushSubscription?.cancel());
    _lifecycle?.dispose();
    _router.dispose();
    _sessionCoordinator.unregister(_sessionCubit.handleSessionExpired);
    unawaited(_sessionCubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [BlocProvider<AuthSessionCubit>.value(value: _sessionCubit)],
      child: BlocListener<AuthSessionCubit, Object?>(
        listener: (_, _) {
          final session = _sessionCubit.state;
          if (!session.isAuthenticated ||
              session.operation == AuthSessionOperation.signOut) {
            _authGeneration++;
            locateOptional<ItineraryShareRetryStore>()?.clear();
            if (!session.isOfflineReadOnly ||
                session.operation == AuthSessionOperation.signOut) {
              locateOptional<CreateItineraryDraftStore>()?.clear();
            }
          }
          applySessionToRouter(_router, session);
          _syncGroupLocations();
        },
        child: MaterialApp.router(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          // Temporary Decision B1 compatibility guard: keep production runtime in
          // Light Mode until PR 2 shared widgets and un-migrated feature/Booking
          // screens adopt TripMateColors and pass full-app Dark Mode QA.
          themeMode: ThemeMode.light,
          routerConfig: _router,
          scaffoldMessengerKey: _messengerKey,
          builder: (context, child) {
            Widget content = Stack(
              children: [
                child ?? const SizedBox.shrink(),
                if (_showSplash)
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      child: _showSplash
                          ? SplashPage(
                              autoNavigate: true,
                              onFinished: () {
                                if (mounted) {
                                  setState(() => _showSplash = false);
                                }
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
              ],
            );

            if (kIsWeb) {
              return ColoredBox(
                color: const Color(0xFF0F172A),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: content,
                  ),
                ),
              );
            }

            return content;
          },
        ),
      ),
    );
  }
}
