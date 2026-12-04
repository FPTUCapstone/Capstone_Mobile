import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/messaging_message_tile.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';

final class _FakeLocationShareRepo implements LocationShareRepository {
  _FakeLocationShareRepo(this.snapshotResult);
  final LocationShareSnapshot snapshotResult;

  @override
  Future<LocationShareSnapshot> snapshot(String shareId) async =>
      snapshotResult;

  @override
  Future<void> clear(ChatThreadRef conversation) async {}

  @override
  Future<List<ChatThreadRef>> getActiveSessions() async => const [];

  @override
  Future<List<ConversationLocation>> getLocations(
    ChatThreadRef conversation,
  ) async => const [];

  @override
  Future<ConversationLocationSetting> getSetting(
    ChatThreadRef conversation,
  ) async =>
      ConversationLocationSetting(conversation: conversation, enabled: false);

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
  );

  @override
  Future<ConversationLocationSetting> updateSetting(
    ChatThreadRef conversation,
    bool enabled,
  ) async =>
      ConversationLocationSetting(conversation: conversation, enabled: enabled);
}

void main() {
  const shareUuid = '123e4567-e89b-12d3-a456-426614174000';
  final directThread = ChatThread(
    ref: const ChatThreadRef(kind: ChatKind.direct, id: 7),
    title: 'An Nguyen',
    unreadCount: 0,
  );

  testWidgets(
    'renders LocationShareCard with sender name, preview, read receipt, and tap handler',
    (tester) async {
      var tapped = false;
      final repo = _FakeLocationShareRepo(
        LocationShareSnapshot(
          shareId: shareUuid,
          conversation: directThread.ref,
          senderUserId: 1,
          senderName: 'Linh Nguyen',
          latitude: 16.0544,
          longitude: 108.2022,
          sharedAtUtc: DateTime.utc(2026, 12, 4, 9),
          isActive: true,
        ),
      );
      final message = ChatMessage(
        id: 42,
        thread: directThread.ref,
        senderUserId: 1,
        senderName: 'Linh Nguyen',
        type: ChatMessageType.text,
        content: 'tripmate:location-share:$shareUuid',
        createdAtUtc: DateTime.utc(2026, 12, 4, 9),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessagingMessageTile(
              message: message,
              thread: directThread,
              userId: 1,
              busy: false,
              showReadReceiptAvatar: true,
              locationShareRepository: repo,
              mapboxAccessToken: null,
              onOpenLocationMap: () => tapped = true,
              onInteract: (_, _) async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('location_share_42')), findsOneWidget);
      expect(find.text('Linh Nguyen'), findsOneWidget);
      expect(find.text('Vị trí trực tiếp'), findsOneWidget);
      expect(find.byTooltip('Đã xem'), findsOneWidget);

      await tester.tap(find.byKey(const Key('location_share_42')));
      expect(tapped, isTrue);
    },
  );

  testWidgets(
    'falls back to plain text when location marker is embedded in longer text',
    (tester) async {
      final content = 'Xem này tripmate:location-share:$shareUuid nhé';
      final message = ChatMessage(
        id: 43,
        thread: directThread.ref,
        senderUserId: 2,
        senderName: 'An Nguyen',
        type: ChatMessageType.text,
        content: content,
        createdAtUtc: DateTime.utc(2026, 12, 4, 9),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessagingMessageTile(
              message: message,
              thread: directThread,
              userId: 1,
              busy: false,
              onInteract: (_, _) async => null,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('location_share_43')), findsNothing);
      expect(find.text(content), findsOneWidget);
    },
  );
}
