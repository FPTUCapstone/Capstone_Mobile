import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';

import 'messenger_cubit_test.dart' show TestRepository, TestRealtime;

const independent = ChatThread(
  ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 1),
  title: 'Friends',
  unreadCount: 0,
  hostUserId: 7,
  memberCount: 3,
);

void main() {
  test(
    'creation normalizes selection and retains retry key after lost response',
    () async {
      final repository = _Repository();
      final cubit = MessengerCubit(
        MessagingUseCases(repository),
        TestRealtime(),
        7,
      );
      addTearDown(cubit.close);
      expect(await cubit.createChatGroup(' Friends ', [9, 7, 8, 9]), isNull);
      repository.fail = false;
      expect(await cubit.createChatGroup('Friends', [8, 9]), independent);
      expect(repository.names, ['Friends', 'Friends']);
      expect(repository.selections, [
        [8, 9],
        [8, 9],
      ]);
      expect(repository.keys.toSet(), hasLength(1));
      expect(cubit.state.threads.single, independent);
    },
  );
  test(
    'invalid selections and structured independent messages never reach transport',
    () async {
      final repository = _Repository();
      final cubit = MessengerCubit(
        MessagingUseCases(repository),
        TestRealtime(),
        7,
      );
      addTearDown(cubit.close);
      expect(await cubit.createChatGroup('Friends', [7, 8, 8]), isNull);
      expect(repository.keys, isEmpty);
      await cubit.select(independent);
      expect(
        await cubit.send(
          ChatMessageType.poll,
          'Poll',
          ChatMetadata(pollOptions: ['A', 'B']),
        ),
        isFalse,
      );
      expect(repository.nonces, isEmpty);
      expect(cubit.state.members.single.userId, 7);
      expect(cubit.state.membersError, isNull);
    },
  );
  test(
    'members access error surfaces separately without blocking text history',
    () async {
      final repository = _Repository()..membersFail = true;
      final cubit = MessengerCubit(
        MessagingUseCases(repository),
        TestRealtime(),
        7,
      );
      addTearDown(cubit.close);
      await cubit.select(independent);
      expect(cubit.state.membersError, isNotNull);
      expect(cubit.state.blocked, isFalse);
      expect(cubit.state.loadingMembers, isFalse);
    },
  );
  test('late creation result cannot repopulate a closed route', () async {
    final repository = _Repository()..pending = Completer<ChatThread>();
    final cubit = MessengerCubit(
      MessagingUseCases(repository),
      TestRealtime(),
      7,
    );
    final creation = cubit.createChatGroup('Friends', [8, 9]);
    await cubit.close();
    repository.pending!.complete(independent);
    expect(await creation, isNull);
  });

  test(
    'head refresh prunes vanished threads in head range while preserving paginated pages and syncing isClosed',
    () async {
      final repository = _HostManagementRepository();
      final cubit = MessengerCubit(
        MessagingUseCases(repository),
        TestRealtime(),
        7,
      );
      addTearDown(cubit.close);

      await cubit.initialize();
      await cubit.loadMoreThreads();
      expect(cubit.state.threads.map((t) => t.id), containsAll([10, 8, 5]));

      // Select group 10 and simulate group 8 kicked + group 10 dissolved on head refresh.
      await cubit.select(cubit.state.threads.firstWhere((t) => t.id == 10));
      repository.headChatGroups = const [
        ChatThread(
          ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 10),
          title: 'Group 10',
          unreadCount: 0,
          hostUserId: 7,
          memberCount: 3,
          status: ChatThreadStatus.closed,
        ),
      ];
      repository.headNextBefore = 8;

      await cubit.refresh();
      // Group 8 (in head range >= 8) is pruned; Group 5 (older paginated page < 8) is preserved!
      expect(cubit.state.threads.map((t) => t.id), containsAll([10, 5]));
      expect(cubit.state.threads.any((t) => t.id == 8), isFalse);
      // Group 10 synced isClosed -> blocked=true, accessRevoked=false, members still readable!
      expect(cubit.state.selected?.isReadOnly, isTrue);
      expect(cubit.state.blocked, isTrue);
      expect(cubit.state.accessRevoked, isFalse);
      expect(cubit.state.members, isNotEmpty);
    },
  );

  test(
    'rename, kick, dissolve, leave retry idempotency, and kicked-user revocation work end-to-end',
    () async {
      final repository = _HostManagementRepository();
      final cubit = MessengerCubit(
        MessagingUseCases(repository),
        TestRealtime(),
        7,
      );
      addTearDown(cubit.close);

      await cubit.initialize();
      await cubit.select(cubit.state.threads.firstWhere((t) => t.id == 10));

      // Rename
      expect(await cubit.renameChatGroup('  Updated Name  '), isTrue);
      expect(cubit.state.selected?.title, 'Updated Name');
      expect(repository.renamedTo, 'Updated Name');

      // Kick non-host member refreshes members and count
      expect(await cubit.kickChatGroupMember(8), isTrue);
      expect(repository.kickedUserIds, [8]);
      expect(cubit.state.members.any((m) => m.userId == 8), isFalse);
      expect(cubit.state.selected?.memberCount, 2);

      // Leave retains identical Idempotency-Key across retryable network failure
      repository.failLeaveOnce = true;
      expect(await cubit.leaveChatGroup(replacementHostUserId: 9), isFalse);
      expect(cubit.state.groupActionError, isNotNull);
      expect(await cubit.leaveChatGroup(replacementHostUserId: 9), isTrue);
      expect(repository.leaveKeys, hasLength(2));
      expect(repository.leaveKeys.toSet(), hasLength(1));
      expect(cubit.state.selected, isNull);
      expect(cubit.state.threads.any((t) => t.id == 10), isFalse);

      // Dissolve sets closed/read-only immediately
      final activeGroup = cubit.state.threads.firstWhere((t) => t.id == 8);
      await cubit.select(activeGroup);
      expect(await cubit.dissolveChatGroup(), isTrue);
      expect(cubit.state.selected?.isReadOnly, isTrue);
      expect(cubit.state.blocked, isTrue);
      expect(cubit.state.accessRevoked, isFalse);
      expect(cubit.state.members.every((m) => !m.canReceiveHost), isTrue);

      // Kicked-user access revocation (history returns 404)
      repository.historyDenied = true;
      await cubit.refresh();
      expect(cubit.state.blocked, isTrue);
      expect(cubit.state.accessRevoked, isTrue);
      expect(cubit.state.messages, isEmpty);
      expect(cubit.state.members, isEmpty);
      expect(cubit.state.threads.any((t) => t.id == 8), isFalse);
    },
  );
}

class _HostManagementRepository extends TestRepository {
  List<ChatThread> headChatGroups = const [
    ChatThread(
      ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 10),
      title: 'Group 10',
      unreadCount: 0,
      hostUserId: 7,
      memberCount: 3,
    ),
    ChatThread(
      ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 8),
      title: 'Group 8',
      unreadCount: 0,
      hostUserId: 7,
      memberCount: 3,
    ),
  ];
  int? headNextBefore = 8;
  List<ChatMember> groupMembers = const [
    ChatMember(userId: 7, displayName: 'Host An', isHost: true),
    ChatMember(
      userId: 8,
      displayName: 'Binh',
      isHost: false,
      canReceiveHost: true,
    ),
    ChatMember(
      userId: 9,
      displayName: 'Chi',
      isHost: false,
      canReceiveHost: true,
    ),
  ];
  String? renamedTo;
  final kickedUserIds = <int>[];
  final leaveKeys = <String>[];
  bool failLeaveOnce = false;
  bool historyDenied = false;

  @override
  Future<ChatPage<ChatThread>> listThreads(
    ChatKind kind, {
    int? beforeId,
  }) async {
    if (kind != ChatKind.chatGroup) {
      return ChatPage(items: const [], nextBeforeId: null);
    }
    if (beforeId == null) {
      return ChatPage(items: headChatGroups, nextBeforeId: headNextBefore);
    }
    return ChatPage(
      items: const [
        ChatThread(
          ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 5),
          title: 'Older Page Group 5',
          unreadCount: 0,
          hostUserId: 7,
          memberCount: 3,
        ),
      ],
      nextBeforeId: null,
    );
  }

  @override
  Future<ChatPage<ChatMessage>> history(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) async {
    if (historyDenied) throw const NotFoundFailure();
    return ChatPage(items: const [], nextBeforeId: null);
  }

  @override
  Future<List<ChatMember>> members(ChatThreadRef thread) async => groupMembers;

  @override
  Future<ChatThread> renameChatGroup({
    required int groupId,
    required String name,
  }) async {
    renamedTo = name;
    return ChatThread(
      ref: ChatThreadRef(kind: ChatKind.chatGroup, id: groupId),
      title: name,
      unreadCount: 0,
      hostUserId: 7,
      memberCount: groupMembers.length,
    );
  }

  @override
  Future<void> kickChatGroupMember({
    required int groupId,
    required int memberUserId,
  }) async {
    kickedUserIds.add(memberUserId);
    groupMembers = groupMembers.where((m) => m.userId != memberUserId).toList();
  }

  @override
  Future<void> dissolveChatGroup({required int groupId}) async {}

  @override
  Future<ChatGroupLeaveResult> leaveChatGroup({
    required int groupId,
    required String idempotencyKey,
    int? replacementHostUserId,
  }) async {
    leaveKeys.add(idempotencyKey);
    if (failLeaveOnce) {
      failLeaveOnce = false;
      throw const NetworkFailure();
    }
    return ChatGroupLeaveResult(
      groupId: groupId,
      membershipStatus: 'Left',
      newHostUserId: replacementHostUserId ?? 9,
      leftAtUtc: DateTime.utc(2026, 11, 28, 12),
    );
  }
}

class _Repository extends TestRepository {
  bool fail = true, membersFail = false;
  final keys = <String>[], names = <String>[];
  final selections = <List<int>>[];
  Completer<ChatThread>? pending;
  @override
  Future<ChatThread> createChatGroup({
    required String name,
    required List<int> memberUserIds,
    required String clientRequestId,
  }) async {
    keys.add(clientRequestId);
    names.add(name);
    selections.add(memberUserIds);
    if (pending != null) return pending!.future;
    if (fail) throw const NetworkFailure();
    return independent;
  }

  @override
  Future<List<ChatMember>> members(ChatThreadRef thread) async {
    if (membersFail) throw const NotFoundFailure();
    return [const ChatMember(userId: 7, displayName: 'An', isHost: true)];
  }
}
