import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/service_push_tap_handler.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/push/push_device_coordinator.dart';
import 'package:trip_mate_mobile/core/push/push_device_repository.dart';
import 'package:trip_mate_mobile/core/push/trip_push_messaging.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/auth/presentation/cubit/auth_session_cubit.dart';

void main() {
  test(
    'service taps survive startup and deduplicate per notification',
    () async {
      TripPushHint tap(String booking, String notice) => TripPushHint.fromData({
        'kind': 'ServiceBooking',
        'bookingId': booking,
        'notificationId': notice,
      }, opened: true);
      final first = tap('42', '8');
      expect(first.isValid, isTrue);
      expect(tap('-2', '8').isValid, isFalse);
      expect(tap('42', '0').isValid, isFalse);
      final messaging = _FakeMessaging(token: 'test')..initial = first;
      final push = PushDeviceCoordinator(
        repository: _FakeRepository(),
        storage: _MemoryStorage(),
        messaging: messaging,
      );
      addTearDown(push.close);
      final received = <TripPushHint>[];
      push.serviceTaps.listen(received.add);
      push.listen();
      await push.onAuthenticated();
      messaging.openedController
        ..add(first)
        ..add(tap('42', '9'));
      await Future<void>.delayed(Duration.zero);
      expect(received.map((h) => h.bookingId), [42, 42]);
      await push.onBeforeLogout();
      messaging.openedController.add(tap('43', '10'));
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(2));
      await push.onAuthenticated();
      await Future<void>.delayed(Duration.zero);
      expect(received.last.bookingId, 43);
    },
  );

  test(
    'service tap handler verifies ownership and drops account-switch races',
    () async {
      final opened = <String>[];
      var isTraveler = false;
      var generation = 1;
      var verifyCalls = 0;
      Completer<bool>? pendingVerify;
      final handler = ServicePushTapHandler(
        isTravelerSession: () => isTraveler,
        sessionGeneration: () => generation,
        verifyBookingOwner: (bookingId) {
          verifyCalls++;
          return pendingVerify?.future ?? Future.value(bookingId == 42);
        },
        open: opened.add,
      );
      final tap = TripPushHint.fromData({
        'kind': 'ServiceBooking',
        'bookingId': '42',
        'notificationId': '8',
      }, opened: true);

      // Non-traveler / signed-out session never probes or navigates.
      await handler.handle(tap);
      expect(verifyCalls, 0);
      expect(opened, isEmpty);

      // Owner verified for active traveler session opens the service request.
      isTraveler = true;
      await handler.handle(tap);
      expect(opened, [AppRoutes.serviceRequest(42)]);

      // Unauthorized booking fails closed without navigation.
      await handler.handle(
        TripPushHint.fromData({
          'kind': 'ServiceBooking',
          'bookingId': '99',
          'notificationId': '9',
        }, opened: true),
      );
      expect(opened, hasLength(1));

      // Account switch while verification is in flight suppresses navigation.
      pendingVerify = Completer<bool>();
      final inFlight = handler.handle(tap);
      generation++;
      pendingVerify.complete(true);
      await inFlight;
      expect(opened, hasLength(1));
    },
  );

  test(
    'abandoned chat expiry restores real push registration and delivery',
    () async {
      final repository = _FakeRepository();
      repository.firstRegistration = Completer<void>();
      final storage = _MemoryStorage();
      storage.values.addAll({
        AppConstants.accessTokenKey: 'access-A',
        AppConstants.refreshTokenKey: 'refresh-A',
        AppConstants.sessionRoleKey: 'traveler',
        AppConstants.keepSignedInKey: 'true',
      });
      final messaging = _FakeMessaging(token: 'fcm-token');
      final started = Completer<void>();
      final resume = Completer<void>();
      final push = PushDeviceCoordinator(
        repository: repository,
        storage: storage,
        messaging: messaging,
        clearDisplayed: () async {
          started.complete();
          await resume.future;
        },
      );
      addTearDown(push.close);
      final cubit = AuthSessionCubit(null, storage, null, push);
      addTearDown(cubit.close);
      await cubit.restoreSession();
      await repository.firstRegistration!.future;
      final received = <TripPushHint>[];
      final subscription = push.hints.listen(received.add);
      addTearDown(subscription.cancel);
      var cancelled = false;
      final expiry = cubit.handleSessionExpired(
        isCurrent: () async => !cancelled,
      );
      await started.future;
      cancelled = true;
      resume.complete();
      await expiry;
      expect(cubit.state.isAuthenticated, isTrue);
      expect(repository.removals, hasLength(1));
      expect(repository.registrations, hasLength(2));
      messaging.foregroundController.add(
        const TripPushHint(sessionId: 7, incidentId: 9, opened: false),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(1));
      expect(storage.values[AppConstants.accessTokenKey], 'access-A');
    },
  );

  test(
    'registers a stable installation after authenticated permission',
    () async {
      final repository = _FakeRepository();
      final storage = _MemoryStorage();
      final messaging = _FakeMessaging(token: 'fcm-token');
      final coordinator = PushDeviceCoordinator(
        repository: repository,
        storage: storage,
        messaging: messaging,
      );

      await coordinator.onAuthenticated();
      await coordinator.onAuthenticated();

      expect(repository.registrations, hasLength(2));
      expect(repository.registrations[0].installationId, isNotEmpty);
      expect(
        repository.registrations[1].installationId,
        repository.registrations[0].installationId,
      );
      expect(repository.registrations[0].token, 'fcm-token');
      await coordinator.close();
    },
  );

  test('permission denial does not register a token', () async {
    final repository = _FakeRepository();
    final coordinator = PushDeviceCoordinator(
      repository: repository,
      storage: _MemoryStorage(),
      messaging: _FakeMessaging(permissionGranted: false, token: 'ignored'),
    );

    await coordinator.onAuthenticated();

    expect(repository.registrations, isEmpty);
    await coordinator.close();
  });

  test(
    'token rotation registers and logout removes the same installation',
    () async {
      final removal = Completer<void>();
      final repository = _FakeRepository()..removalStarted = removal;
      final messaging = _FakeMessaging(token: 'first-token');
      final coordinator = PushDeviceCoordinator(
        repository: repository,
        storage: _MemoryStorage(),
        messaging: messaging,
      );
      await coordinator.onAuthenticated();

      messaging.tokenController.add('rotated-token');
      await Future<void>.delayed(Duration.zero);
      await coordinator.onBeforeLogout();

      expect(repository.registrations.last.token, 'rotated-token');
      await removal.future.timeout(const Duration(seconds: 5));
      expect(repository.removals, [
        repository.registrations.first.installationId,
      ]);
      await coordinator.close();
    },
  );

  test(
    'forwards valid foreground and opened push hints while signed in',
    () async {
      final messaging = _FakeMessaging(token: 'token');
      final coordinator = PushDeviceCoordinator(
        repository: _FakeRepository(),
        storage: _MemoryStorage(),
        messaging: messaging,
      );
      final received = <TripPushHint>[];
      final subscription = coordinator.hints.listen(received.add);
      await coordinator.onAuthenticated();

      messaging.foregroundController.add(
        const TripPushHint(sessionId: 7, incidentId: 9, opened: false),
      );
      messaging.openedController.add(
        const TripPushHint(sessionId: 7, incidentId: 9, opened: true),
      );
      await Future<void>.delayed(Duration.zero);

      expect(received.map((hint) => hint.opened), [false, true]);
      await subscription.cancel();
      await coordinator.close();
    },
  );

  test('deduplicates repeated hints without swallowing a later open', () async {
    final messaging = _FakeMessaging(token: 'token');
    final coordinator = PushDeviceCoordinator(
      repository: _FakeRepository(),
      storage: _MemoryStorage(),
      messaging: messaging,
    );
    final received = <TripPushHint>[];
    final subscription = coordinator.hints.listen(received.add);
    await coordinator.onAuthenticated();

    const foreground = TripPushHint(sessionId: 7, incidentId: 9, opened: false);
    const opened = TripPushHint(sessionId: 7, incidentId: 9, opened: true);
    messaging.foregroundController
      ..add(foreground)
      ..add(foreground);
    messaging.openedController
      ..add(opened)
      ..add(opened);
    await Future<void>.delayed(Duration.zero);

    expect(received.map((hint) => hint.opened), [false, true]);
    await subscription.cancel();
    await coordinator.close();
  });
}

final class _Registration {
  const _Registration(this.installationId, this.token);
  final String installationId;
  final String token;
}

final class _FakeRepository implements PushDeviceRepository {
  final registrations = <_Registration>[];
  final removals = <String>[];
  Completer<void>? firstRegistration;
  Completer<void>? removalStarted;

  @override
  Future<void> register({
    required String installationId,
    required String token,
  }) async {
    registrations.add(_Registration(installationId, token));
    if (firstRegistration?.isCompleted == false) firstRegistration!.complete();
  }

  @override
  Future<void> remove(String installationId) async {
    removals.add(installationId);
    final started = removalStarted;
    if (started != null && !started.isCompleted) {
      started.complete();
    }
  }
}

final class _FakeMessaging implements TripPushMessaging {
  _FakeMessaging({this.permissionGranted = true, this.token});

  final bool permissionGranted;
  final String? token;
  final tokenController = StreamController<String>.broadcast();
  final foregroundController = StreamController<TripPushHint>.broadcast();
  final openedController = StreamController<TripPushHint>.broadcast();

  @override
  Stream<String> get tokenRefreshes => tokenController.stream;
  @override
  Stream<TripPushHint> get foregroundHints => foregroundController.stream;
  @override
  Stream<TripPushHint> get openedHints => openedController.stream;
  @override
  Future<String?> getToken() async => token;
  @override
  Future<TripPushHint?> getInitialHint() async {
    final tap = initial;
    initial = null;
    return tap;
  }

  TripPushHint? initial;
  @override
  Future<bool> requestPermission() async => permissionGranted;
  @override
  Future<bool> hasPermission() async => permissionGranted;
}

final class _MemoryStorage implements SecureStorageService {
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
