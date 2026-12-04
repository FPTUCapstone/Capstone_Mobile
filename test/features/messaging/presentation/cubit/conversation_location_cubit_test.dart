import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/conversation_location_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';

final class _FakeRepo implements LocationShareRepository {
  final Map<ChatThreadRef, bool> enabledByThread = {};
  final Map<ChatThreadRef, List<ConversationLocation>> locationsByThread = {};

  @override
  Future<ConversationLocationSetting> getSetting(
    ChatThreadRef conversation,
  ) async {
    final enabled = enabledByThread[conversation] ?? false;
    return ConversationLocationSetting(
      conversation: conversation,
      enabled: enabled,
      sessionVersion: enabled ? 'v1' : null,
    );
  }

  @override
  Future<ConversationLocationSetting> updateSetting(
    ChatThreadRef conversation,
    bool enabled,
  ) async {
    enabledByThread[conversation] = enabled;
    if (!enabled) locationsByThread[conversation] = const [];
    return ConversationLocationSetting(
      conversation: conversation,
      enabled: enabled,
      sessionVersion: enabled ? 'v2' : null,
    );
  }

  @override
  Future<List<ConversationLocation>> getLocations(
    ChatThreadRef conversation,
  ) async => locationsByThread[conversation] ?? const [];

  @override
  Future<void> clear(ChatThreadRef conversation) async {}

  @override
  Future<List<ChatThreadRef>> getActiveSessions() async => const [];

  @override
  Future<void> publish(
    ChatThreadRef conversation,
    DeviceGroupLocation location,
    String sessionVersion,
  ) async {}

  @override
  Future<LocationShareReceipt> share({
    required ChatThreadRef conversation,
    required double latitude,
    required double longitude,
    required String clientRequestId,
  }) async => const LocationShareReceipt(
    shareId: '123e4567-e89b-12d3-a456-426614174000',
    messageId: 1,
    sessionVersion: 'v1',
  );

  @override
  Future<LocationShareSnapshot> snapshot(String shareId) async =>
      throw UnimplementedError();
}

final class _FakePublisher implements GroupLocationPublisher {
  bool permissionGranted = true;
  final Set<ChatThreadRef> activeThreads = {};

  @override
  Future<bool> ensurePermission({bool request = false}) async =>
      permissionGranted;

  @override
  Future<DeviceGroupLocation> currentPosition() async =>
      const DeviceGroupLocation(latitude: 16.0544, longitude: 108.2022);

  @override
  Future<void> startConversation(ChatThreadRef conversation) async =>
      activeThreads.add(conversation);

  @override
  Future<void> stopConversation(ChatThreadRef conversation) async =>
      activeThreads.remove(conversation);

  @override
  Future<void> start(int groupId) async {}

  @override
  Future<void> stop(int groupId) async {}

  @override
  Future<void> pauseForPermission() async {}

  @override
  Future<void> restoreActiveGroups() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stopAll() async => activeThreads.clear();

  @override
  Future<void> suspend() async {}

  @override
  Future<bool> openSettings() async => true;
}

void main() {
  test(
    'starts and stops sharing for direct thread without colliding with group thread of same id',
    () async {
      final repo = _FakeRepo();
      final publisher = _FakePublisher();
      const directRef = ChatThreadRef(kind: ChatKind.direct, id: 10);
      const groupRef = ChatThreadRef(kind: ChatKind.group, id: 10);
      repo.locationsByThread[groupRef] = [
        ConversationLocation(
          userId: 99,
          displayName: 'Group Member',
          latitude: 16.0,
          longitude: 108.0,
          recordedAtUtc: DateTime.utc(2026, 12, 4, 9),
        ),
      ];

      final cubit = ConversationLocationCubit(
        repository: repo,
        publisher: publisher,
      );
      addTearDown(cubit.close);

      await cubit.load(directRef);
      expect(cubit.state.status, ConversationLocationStatus.ready);
      expect(cubit.state.locations, isEmpty);

      await cubit.setEnabled(true);
      expect(cubit.state.enabled, isTrue);
      expect(publisher.activeThreads.contains(directRef), isTrue);
      expect(publisher.activeThreads.contains(groupRef), isFalse);

      await cubit.setEnabled(false);
      expect(cubit.state.enabled, isFalse);
      expect(publisher.activeThreads.contains(directRef), isFalse);
    },
  );
}
