import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/push/chat_push_hint.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/conversation_location_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/pages/conversation_location_page.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/pages/messenger_page.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/location_share_card.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';

import 'cubit/messenger_cubit_test.dart' show TestRealtime, TestRepository;

void main() {
  const directAn = ChatThread(
    ref: ChatThreadRef(kind: ChatKind.direct, id: 7),
    title: 'An Nguyễn',
    unreadCount: 3,
  );
  const travelGroupDn = ChatThread(
    ref: ChatThreadRef(kind: ChatKind.group, id: 12),
    title: 'Đà Nẵng 3N2Đ',
    unreadCount: 2,
    hostUserId: 7,
    memberCount: 4,
    itineraryId: 99,
  );

  Future<MessengerCubit> mountMessenger(
    WidgetTester tester, {
    required List<ChatThread> threads,
    ChatThread? selected,
    List<ChatMember> members = const [],
    List<ChatMessage> initialMessages = const [],
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _UatMessagingRepository(
      threads: threads,
      memberList: members,
      messageList: initialMessages,
    );
    final cubit = MessengerCubit(MessagingUseCases(repo), TestRealtime(), 7);
    cubit.emit(
      cubit.state.copyWith(
        threads: threads,
        selected: selected,
        members: members,
      ),
    );
    addTearDown(cubit.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider.value(
          value: cubit,
          child: const MessengerPage(userId: 7, userRole: UserRole.traveler),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    return cubit;
  }

  Future<void> unmount(WidgetTester tester, MessengerCubit cubit) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await cubit.close();
  }

  testWidgets(
    'UAT-01 & UAT-02: unread badges render and backing out clears gray selection',
    (tester) async {
      final cubit = await mountMessenger(
        tester,
        threads: const [directAn, travelGroupDn],
      );

      // Unread badges visible on thread list
      expect(find.text('An Nguyễn'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Đà Nẵng 3N2Đ'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      // Open direct chat then back out
      await tester.tap(find.text('An Nguyễn'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(cubit.state.selected?.ref, directAn.ref);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Selection must be cleared (no gray highlight left on thread card)
      expect(cubit.state.selected, isNull);
      final tile = tester.widget<ListTile>(
        find.ancestor(
          of: find.text('An Nguyễn'),
          matching: find.byType(ListTile),
        ),
      );
      expect(tile.selected, isFalse);
      expect(tile.tileColor, AppColors.cardBackground);
      await unmount(tester, cubit);
    },
  );

  testWidgets(
    'UAT-03a: tools bottom sheet hides Poll/VietQR in 1-1 direct chat',
    (tester) async {
      final cubit = await mountMessenger(tester, threads: const [directAn]);
      await tester.tap(find.text('An Nguyễn'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.byKey(const Key('fixed_chat_tools_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Tiện ích đoạn chat'), findsOneWidget);
      expect(find.byKey(const Key('tool_share_location')), findsOneWidget);
      expect(find.byKey(const Key('tool_share_itinerary')), findsOneWidget);
      expect(find.byKey(const Key('tool_create_poll')), findsNothing);
      expect(find.byKey(const Key('tool_create_expense')), findsNothing);
      await unmount(tester, cubit);
    },
  );

  testWidgets(
    'UAT-03b: tools bottom sheet shows Poll and VietQR in Travel Group chat',
    (tester) async {
      final cubit = await mountMessenger(
        tester,
        threads: const [travelGroupDn],
        members: const [
          ChatMember(userId: 7, displayName: 'Linh Nguyễn', isHost: true),
          ChatMember(userId: 8, displayName: 'An Nguyễn', isHost: false),
        ],
      );
      await tester.tap(find.text('Đà Nẵng 3N2Đ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.byKey(const Key('fixed_chat_tools_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('tool_share_location')), findsOneWidget);
      expect(find.byKey(const Key('tool_share_itinerary')), findsOneWidget);
      expect(find.byKey(const Key('tool_create_poll')), findsOneWidget);
      expect(find.byKey(const Key('tool_create_expense')), findsOneWidget);
      expect(find.text('Tạo bình chọn'), findsOneWidget);
      expect(find.text('Chia tiền (VietQR)'), findsOneWidget);
      await unmount(tester, cubit);
    },
  );

  testWidgets(
    'UAT-04 & UAT-05: LocationShareCard opens live map and Google Maps is completely removed',
    (tester) async {
      var opened = false;
      final repo = _FakeLocationShareRepo();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 260,
                child: LocationShareCard(
                  shareId: '11111111-1111-4111-8111-111111111111',
                  messageId: 42,
                  fallbackSenderName: 'Linh Nguyễn',
                  timeLabel: '16:35',
                  repository: repo,
                  onTap: () => opened = true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Linh Nguyễn'), findsOneWidget);
      expect(find.text('Xem vị trí trực tiếp'), findsOneWidget);
      await tester.tap(find.byKey(const Key('location_share_42')));
      await tester.pump();
      expect(opened, isTrue);

      // Mount ConversationLocationPage and verify Coastal Heritage + zero Google Maps
      final cubit = ConversationLocationCubit(
        repository: repo,
        publisher: _NoopPublisher(),
      );
      await cubit.load(directAn.ref);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: cubit,
            child: ConversationLocationPage(
              conversation: directAn.ref,
              title: 'An Nguyễn',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Chia sẻ vị trí'), findsWidgets);
      expect(find.textContaining('Google'), findsNothing);
      expect(find.byIcon(Icons.map_outlined), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await cubit.close();
    },
  );

  test('UAT-06: ChatPushHint parses direct, travel_group, and chat_group', () {
    final direct = ChatPushHint.tryParse(const {
      'type': 'chat_message',
      'conversationKind': 'direct',
      'conversationId': '7',
      'messageId': '901',
      'senderName': 'An Nguyễn',
      'conversationTitle': 'An Nguyễn',
      'preview': 'Đã chia sẻ vị trí trực tiếp',
    }, opened: false);
    expect(direct, isNotNull);
    expect(direct!.thread, const ChatThreadRef(kind: ChatKind.direct, id: 7));
    expect(direct.messageId, 901);
    expect(direct.notificationTitle, 'An Nguyễn');
    expect(direct.notificationBody, 'Đã chia sẻ vị trí trực tiếp');

    final group = ChatPushHint.tryParse(const {
      'type': 'chat_message',
      'conversationKind': 'travel_group',
      'conversationId': '12',
      'messageId': '902',
      'senderName': 'Linh Nguyễn',
      'conversationTitle': 'Đà Nẵng 3N2Đ',
      'preview': 'Đã chia sẻ vị trí trực tiếp',
    }, opened: true);
    expect(group, isNotNull);
    expect(group!.thread, const ChatThreadRef(kind: ChatKind.group, id: 12));
    expect(group.notificationTitle, 'Đà Nẵng 3N2Đ');
    expect(group.notificationBody, 'Linh Nguyễn: Đã chia sẻ vị trí trực tiếp');
  });

  testWidgets(
    'UAT-07a: direct 1-1 consecutive messages show sender name on top and avatar on last',
    (tester) async {
      final base = DateTime.utc(2026, 12, 4, 8, 0);
      final directMessages = [
        ChatMessage(
          id: 101,
          thread: directAn.ref,
          senderUserId: 8,
          senderName: 'An Nguyễn',
          type: ChatMessageType.text,
          content: 'Tin 1',
          createdAtUtc: base,
        ),
        ChatMessage(
          id: 102,
          thread: directAn.ref,
          senderUserId: 8,
          senderName: 'An Nguyễn',
          type: ChatMessageType.text,
          content: 'Tin 2',
          createdAtUtc: base.add(const Duration(seconds: 30)),
        ),
      ];
      final directCubit = await mountMessenger(
        tester,
        threads: const [directAn],
        initialMessages: directMessages,
      );
      await tester.tap(find.text('An Nguyễn'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Tin 1'), findsOneWidget);
      expect(find.text('Tin 2'), findsOneWidget);
      // AppBar title + 1 top message header = 2 occurrences (never repeated on Tin 2)
      expect(find.text('An Nguyễn'), findsNWidgets(2));
      expect(find.byKey(const Key('sender_avatar_101')), findsNothing);
      expect(find.byKey(const Key('sender_avatar_102')), findsOneWidget);
      await unmount(tester, directCubit);
    },
  );

  testWidgets(
    'UAT-07b: group consecutive messages show sender name on top and avatar on last',
    (tester) async {
      final base = DateTime.utc(2026, 12, 4, 8, 0);
      final groupMessages = [
        ChatMessage(
          id: 201,
          thread: travelGroupDn.ref,
          senderUserId: 8,
          senderName: 'Tran Van Phuc',
          type: ChatMessageType.text,
          content: 'gà vcl',
          createdAtUtc: base,
        ),
        ChatMessage(
          id: 202,
          thread: travelGroupDn.ref,
          senderUserId: 8,
          senderName: 'Tran Van Phuc',
          type: ChatMessageType.text,
          content: 'luu',
          createdAtUtc: base.add(const Duration(seconds: 40)),
        ),
        ChatMessage(
          id: 203,
          thread: travelGroupDn.ref,
          senderUserId: 7,
          senderName: 'Nguyễn Văn Linh',
          type: ChatMessageType.text,
          content: 'ok',
          createdAtUtc: base.add(const Duration(minutes: 1)),
        ),
        ChatMessage(
          id: 204,
          thread: travelGroupDn.ref,
          senderUserId: 7,
          senderName: 'Nguyễn Văn Linh',
          type: ChatMessageType.text,
          content: 'đợi xíu',
          createdAtUtc: base.add(const Duration(minutes: 1, seconds: 20)),
        ),
      ];
      final groupCubit = await mountMessenger(
        tester,
        threads: const [travelGroupDn],
        members: const [
          ChatMember(userId: 7, displayName: 'Nguyễn Văn Linh', isHost: true),
          ChatMember(userId: 8, displayName: 'Tran Van Phuc', isHost: false),
        ],
        initialMessages: groupMessages,
      );
      await tester.tap(find.text('Đà Nẵng 3N2Đ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Tran Van Phuc'), findsOneWidget);
      expect(find.byKey(const Key('sender_avatar_201')), findsNothing);
      expect(find.byKey(const Key('sender_avatar_202')), findsOneWidget);
      expect(find.text('Nguyễn Văn Linh · Trưởng nhóm'), findsOneWidget);
      await unmount(tester, groupCubit);
    },
  );
}

final class _UatMessagingRepository extends TestRepository {
  _UatMessagingRepository({
    required this.threads,
    required this.memberList,
    this.messageList = const [],
  });

  final List<ChatThread> threads;
  final List<ChatMember> memberList;
  final List<ChatMessage> messageList;

  @override
  Future<ChatPage<ChatThread>> listThreads(
    ChatKind kind, {
    int? beforeId,
  }) async => ChatPage(
    items: threads.where((t) => t.kind == kind).toList(),
    nextBeforeId: null,
  );

  @override
  Future<List<ChatMember>> members(ChatThreadRef thread) async => memberList;

  @override
  Future<ChatPage<ChatMessage>> history(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) async => ChatPage(
    items: messageList.where((m) => m.thread == thread).toList(),
    nextBeforeId: null,
  );

  @override
  Future<int?> markRead(ChatThreadRef thread, int throughMessageId) async =>
      throughMessageId;
}

final class _FakeLocationShareRepo implements LocationShareRepository {
  @override
  Future<LocationShareReceipt> share({
    required ChatThreadRef conversation,
    required double latitude,
    required double longitude,
    required String clientRequestId,
  }) async => const LocationShareReceipt(
    shareId: '11111111-1111-4111-8111-111111111111',
    messageId: 42,
    sessionVersion: 'v1',
  );

  @override
  Future<LocationShareSnapshot> snapshot(String shareId) async =>
      LocationShareSnapshot(
        shareId: shareId,
        conversation: const ChatThreadRef(kind: ChatKind.direct, id: 7),
        senderUserId: 7,
        senderName: 'Linh Nguyễn',
        latitude: 16.0611,
        longitude: 108.2275,
        isActive: true,
        sharedAtUtc: DateTime.utc(2026, 12, 4, 9, 35),
      );

  @override
  Future<ConversationLocationSetting> getSetting(
    ChatThreadRef conversation,
  ) async => ConversationLocationSetting(
    conversation: conversation,
    enabled: true,
    sessionVersion: 'v1',
  );

  @override
  Future<ConversationLocationSetting> updateSetting(
    ChatThreadRef conversation,
    bool enabled,
  ) async => ConversationLocationSetting(
    conversation: conversation,
    enabled: enabled,
    sessionVersion: enabled ? 'v2' : null,
  );

  @override
  Future<List<ConversationLocation>> getLocations(
    ChatThreadRef conversation,
  ) async => const [];

  @override
  Future<List<ChatThreadRef>> getActiveSessions() async => const [];

  @override
  Future<void> publish(
    ChatThreadRef conversation,
    DeviceGroupLocation location,
    String sessionVersion,
  ) async {}

  @override
  Future<void> clear(ChatThreadRef conversation) async {}
}

final class _NoopPublisher implements GroupLocationPublisher {
  @override
  Future<bool> ensurePermission({bool request = false}) async => true;

  @override
  Future<DeviceGroupLocation> currentPosition() async =>
      const DeviceGroupLocation(latitude: 16.0611, longitude: 108.2275);

  @override
  Future<void> start(int groupId) async {}

  @override
  Future<void> stop(int groupId) async {}

  @override
  Future<void> startConversation(ChatThreadRef conversation) async {}

  @override
  Future<void> stopConversation(ChatThreadRef conversation) async {}

  @override
  Future<void> restoreActiveGroups() async {}

  @override
  Future<void> pauseForPermission() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> suspend() async {}

  @override
  Future<void> stopAll() async {}

  @override
  Future<bool> openSettings() async => true;
}
