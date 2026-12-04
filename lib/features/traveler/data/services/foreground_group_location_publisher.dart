import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/group_location_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';

abstract interface class GroupLocationDevice {
  Future<bool> ensurePermission({bool request = false});
  Future<DeviceGroupLocation> currentPosition();
  Stream<DeviceGroupLocation> positionStream();
  Future<bool> openSettings();
}

final class GeolocatorGroupLocationDevice implements GroupLocationDevice {
  const GeolocatorGroupLocationDevice();

  @override
  Future<bool> ensurePermission({bool request = false}) async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (request && permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  @override
  Future<DeviceGroupLocation> currentPosition() async {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    return DeviceGroupLocation(
      latitude: position.latitude,
      longitude: position.longitude,
    );
  }

  @override
  Stream<DeviceGroupLocation> positionStream() {
    final elapsed = Stopwatch()..start();
    int? lastFixAt;
    return Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
          ),
        )
        .where((position) {
          // Keep stationary members visible without replaying cached fixes.
          if (DateTime.now().toUtc().difference(position.timestamp.toUtc()) >
              const Duration(minutes: 1)) {
            return false;
          }
          if (lastFixAt != null &&
              elapsed.elapsedMilliseconds - lastFixAt! < 15000) {
            return false;
          }
          lastFixAt = elapsed.elapsedMilliseconds;
          return true;
        })
        .map(
          (position) => DeviceGroupLocation(
            latitude: position.latitude,
            longitude: position.longitude,
          ),
        );
  }

  @override
  Future<bool> openSettings() async => Geolocator.openAppSettings();
}

/// Keeps foreground GPS publishing alive across route changes. Never starts
/// without device permission and clears the last position when suspended.
final class ForegroundGroupLocationPublisher implements GroupLocationPublisher {
  ForegroundGroupLocationPublisher({
    required GroupLocationRepository repository,
    required GroupLocationDevice device,
    LocationShareRepository? conversationRepository,
    this.retryDelay = const Duration(seconds: 5),
  }) : _repository = repository,
       _conversationRepository = conversationRepository,
       _device = device;

  final GroupLocationRepository _repository;
  final LocationShareRepository? _conversationRepository;
  final GroupLocationDevice _device;
  final Duration retryDelay;
  final Set<int> _activeGroups = {};
  final Map<int, String> _sessionVersions = {};
  final Set<ChatThreadRef> _activeConversations = {};
  final Map<ChatThreadRef, String> _conversationVersions = {};
  StreamSubscription<DeviceGroupLocation>? _subscription;
  Timer? _reconnectTimer;
  Future<void> _pending = Future<void>.value();
  bool _suspended = false;
  bool _foreground = true;
  int _lifecycleEpoch = 0;

  bool get _hasActiveSessions =>
      _activeGroups.isNotEmpty || _activeConversations.isNotEmpty;

  @override
  Future<bool> ensurePermission({bool request = false}) =>
      _device.ensurePermission(request: request);

  @override
  Future<DeviceGroupLocation> currentPosition() => _device.currentPosition();

  @override
  Future<void> restoreActiveGroups() async {
    final epoch = _lifecycleEpoch;
    final groupIds = await _repository.getEnabledGroupIds();
    if (epoch != _lifecycleEpoch) return;
    final permission = await _device.ensurePermission();
    if (epoch != _lifecycleEpoch) return;
    final settings = permission
        ? await Future.wait(groupIds.map(_repository.getSetting))
        : <LocationSharingSetting>[];
    if (epoch != _lifecycleEpoch) return;
    final convRepo = _conversationRepository;
    final convRefs = convRepo == null
        ? const <ChatThreadRef>[]
        : await convRepo.getActiveSessions().catchError(
            (_) => const <ChatThreadRef>[],
          );
    if (epoch != _lifecycleEpoch) return;
    final convSettings = permission && convRepo != null
        ? await Future.wait(convRefs.map(convRepo.getSetting))
        : const [];
    if (epoch != _lifecycleEpoch) return;
    _activeGroups
      ..clear()
      ..addAll(groupIds);
    _sessionVersions.clear();
    for (final setting in settings) {
      if (setting.enabled && setting.sessionVersion != null) {
        _sessionVersions[setting.groupId] = setting.sessionVersion!;
      }
    }
    _activeConversations
      ..clear()
      ..addAll(convRefs);
    _conversationVersions.clear();
    for (final setting in convSettings) {
      if (setting.enabled && setting.sessionVersion != null) {
        _conversationVersions[setting.conversation] = setting.sessionVersion!;
      }
    }
    if (!_hasActiveSessions) return;
    if (!permission) {
      await pauseForPermission();
      return;
    }
    if (!_foreground) return;
    _suspended = false;
    _listen();
  }

  @override
  Future<void> startConversation(ChatThreadRef conversation) async {
    final convRepo = _conversationRepository;
    if (convRepo == null) {
      if (conversation.kind == ChatKind.group) {
        return start(conversation.id);
      }
      return;
    }
    final epoch = ++_lifecycleEpoch;
    if (!await _device.ensurePermission()) {
      throw const LocationPermissionFailure();
    }
    final setting = await convRepo.getSetting(conversation);
    if (epoch != _lifecycleEpoch) return;
    if (!setting.enabled || setting.sessionVersion == null) {
      throw StateError(
        'Location sharing is not enabled for this conversation.',
      );
    }
    _activeConversations.add(conversation);
    _conversationVersions[conversation] = setting.sessionVersion!;
    if (!_foreground) return;
    _suspended = false;
    _listen();
  }

  @override
  Future<void> stopConversation(ChatThreadRef conversation) async {
    final convRepo = _conversationRepository;
    if (convRepo == null) {
      if (conversation.kind == ChatKind.group) {
        return stop(conversation.id);
      }
      return;
    }
    ++_lifecycleEpoch;
    _activeConversations.remove(conversation);
    _conversationVersions.remove(conversation);
    if (!_hasActiveSessions) {
      await _subscription?.cancel();
      _subscription = null;
    }
    await _clearConversationBestEffort(conversation);
  }

  @override
  Future<void> start(int groupId) async {
    // An explicit opt-in supersedes an older in-flight restore snapshot.
    final epoch = ++_lifecycleEpoch;
    if (!await _device.ensurePermission()) {
      throw const LocationPermissionFailure();
    }
    final setting = await _repository.getSetting(groupId);
    if (epoch != _lifecycleEpoch) return;
    if (!setting.enabled || setting.sessionVersion == null) {
      throw StateError('Location sharing is not enabled for this group.');
    }
    _activeGroups.add(groupId);
    _sessionVersions[groupId] = setting.sessionVersion!;
    if (!_foreground) return;
    _suspended = false;
    _listen();
  }

  void _listen() {
    if (_subscription != null || _suspended || !_hasActiveSessions) return;
    _subscription = _device.positionStream().listen(
      (position) {
        _pending = _pending
            .catchError((Object _) {})
            .then((_) => _publish(position));
        unawaited(_pending.catchError((Object _) {}));
      },
      onError: (Object _) => unawaited(_recoverFromStreamInterruption()),
      onDone: () => unawaited(_recoverFromStreamInterruption()),
    );
  }

  Future<void> _recoverFromStreamInterruption() async {
    await pauseForPermission();
    final epoch = _lifecycleEpoch;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(retryDelay, () {
      if (epoch == _lifecycleEpoch && _foreground) {
        unawaited(resume());
      }
    });
  }

  Future<void> _publish(DeviceGroupLocation position) async {
    if (_suspended || !_foreground || !_hasActiveSessions) return;
    if (!await _device.ensurePermission()) {
      await pauseForPermission();
      return;
    }
    for (final groupId in _activeGroups.toList()) {
      if (_suspended || !_foreground || !_activeGroups.contains(groupId)) break;
      final sessionVersion = _sessionVersions[groupId];
      if (sessionVersion == null) continue;
      try {
        await _repository.publish(groupId, position, sessionVersion);
      } on ConflictFailure {
        final epoch = _lifecycleEpoch;
        try {
          final setting = await _repository.getSetting(groupId);
          if (epoch != _lifecycleEpoch || !_activeGroups.contains(groupId)) {
            continue;
          }
          if (!setting.enabled || setting.sessionVersion == null) {
            await stop(groupId);
          } else {
            _sessionVersions[groupId] = setting.sessionVersion!;
          }
        } on AuthenticationFailure {
          await stopAll();
        } on Failure {
          // A later fresh fix can retry; no stale position is replayed.
        }
      } on PermissionFailure {
        await stop(groupId);
      } on AuthenticationFailure {
        await stopAll();
      } on Failure {
        // Network failure leaves the last fix to expire on the server.
      }
    }
    final convRepo = _conversationRepository;
    if (convRepo == null) return;
    for (final conversation in _activeConversations.toList()) {
      if (_suspended ||
          !_foreground ||
          !_activeConversations.contains(conversation)) {
        break;
      }
      final sessionVersion = _conversationVersions[conversation];
      if (sessionVersion == null) continue;
      try {
        await convRepo.publish(conversation, position, sessionVersion);
      } on ConflictFailure {
        final epoch = _lifecycleEpoch;
        try {
          final setting = await convRepo.getSetting(conversation);
          if (epoch != _lifecycleEpoch ||
              !_activeConversations.contains(conversation)) {
            continue;
          }
          if (!setting.enabled || setting.sessionVersion == null) {
            await stopConversation(conversation);
          } else {
            _conversationVersions[conversation] = setting.sessionVersion!;
          }
        } on AuthenticationFailure {
          await stopAll();
        } on Failure {
          // A later fresh fix can retry.
        }
      } on PermissionFailure {
        await stopConversation(conversation);
      } on AuthenticationFailure {
        await stopAll();
      } on Failure {
        // Network failure leaves the last fix to expire on the server.
      }
    }
  }

  @override
  Future<void> stop(int groupId) async {
    ++_lifecycleEpoch;
    _activeGroups.remove(groupId);
    _sessionVersions.remove(groupId);
    if (!_hasActiveSessions) {
      await _subscription?.cancel();
      _subscription = null;
    }
    await _clearBestEffort(groupId);
  }

  @override
  Future<void> suspend() async {
    await _pause(background: true);
  }

  @override
  Future<void> pauseForPermission() async {
    await _pause(background: false);
  }

  Future<void> _pause({required bool background}) async {
    ++_lifecycleEpoch;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (background) _foreground = false;
    _suspended = true;
    await _subscription?.cancel();
    _subscription = null;
    for (final groupId in _activeGroups.toList()) {
      await _clearBestEffort(groupId);
    }
    for (final conversation in _activeConversations.toList()) {
      await _clearConversationBestEffort(conversation);
    }
  }

  @override
  Future<void> resume() async {
    _foreground = true;
    await restoreActiveGroups();
  }

  @override
  Future<void> stopAll() async {
    ++_lifecycleEpoch;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    final groups = _activeGroups.toList();
    final conversations = _activeConversations.toList();
    _activeGroups.clear();
    _sessionVersions.clear();
    _activeConversations.clear();
    _conversationVersions.clear();
    _foreground = false;
    _suspended = true;
    await _subscription?.cancel();
    _subscription = null;
    for (final groupId in groups) {
      await _clearBestEffort(groupId);
    }
    for (final conversation in conversations) {
      await _clearConversationBestEffort(conversation);
    }
  }

  Future<void> _clearConversationBestEffort(ChatThreadRef conversation) async {
    final convRepo = _conversationRepository;
    if (convRepo == null) return;
    try {
      await convRepo.clear(conversation);
    } catch (_) {
      // Server TTL also prevents an indefinitely visible stale position.
    }
  }

  Future<void> _clearBestEffort(int groupId) async {
    try {
      await _repository.clear(groupId);
    } catch (_) {
      // Server TTL also prevents an indefinitely visible stale position.
    }
  }

  @override
  Future<bool> openSettings() => _device.openSettings();
}
