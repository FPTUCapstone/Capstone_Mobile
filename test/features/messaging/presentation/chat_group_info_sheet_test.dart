import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/chat_group_info_sheet.dart';

import 'cubit/messenger_cubit_test.dart' show TestRealtime, TestRepository;

void main() {
  const activeThread = ChatThread(
    ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 11),
    title: 'Weekend Squad',
    unreadCount: 0,
    hostUserId: 7,
    memberCount: 3,
  );
  const closedThread = ChatThread(
    ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 11),
    title: 'Weekend Squad',
    unreadCount: 0,
    hostUserId: 7,
    memberCount: 3,
    status: ChatThreadStatus.closed,
  );

  Future<MessengerCubit> mountSheet(
    WidgetTester tester, {
    required int userId,
    required ChatThread thread,
    required List<ChatMember> members,
    _SheetRepository? repository,
    VoidCallback? onLeftGroup,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = repository ?? _SheetRepository(members: members);
    final cubit = MessengerCubit(
      MessagingUseCases(repo),
      TestRealtime(),
      userId,
    );
    addTearDown(cubit.close);
    cubit.emit(
      cubit.state.copyWith(
        selected: thread,
        threads: [thread],
        members: members,
        blocked: thread.isReadOnly,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: ChatGroupInfoSheet(userId: userId, onLeftGroup: onLeftGroup),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  Future<void> unmount(WidgetTester tester, MessengerCubit cubit) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await cubit.close();
  }

  testWidgets(
    'closed independent group renders members with read-only badge and hides mutations',
    (tester) async {
      final cubit = await mountSheet(
        tester,
        userId: 7,
        thread: closedThread,
        members: const [
          ChatMember(userId: 7, displayName: 'Alice Host', isHost: true),
          ChatMember(userId: 8, displayName: 'Bob Member', isHost: false),
        ],
      );

      expect(
        find.byKey(const Key('chat_group_readonly_badge')),
        findsOneWidget,
      );
      expect(find.text('Nhóm đã giải tán / chỉ đọc'), findsOneWidget);
      expect(find.text('Alice Host'), findsOneWidget);
      expect(find.text('Bob Member'), findsOneWidget);
      expect(find.byKey(const Key('chat_group_rename_button')), findsNothing);
      expect(find.byKey(const Key('chat_group_dissolve_button')), findsNothing);
      expect(find.byKey(const Key('chat_group_leave_button')), findsNothing);
      expect(find.byKey(const Key('chat_group_kick_member_8')), findsNothing);
      await unmount(tester, cubit);
    },
  );

  testWidgets(
    'active host can rename, kick with member+group confirmation, and dissolve into read-only',
    (tester) async {
      final repo = _SheetRepository(
        members: const [
          ChatMember(userId: 7, displayName: 'Alice Host', isHost: true),
          ChatMember(
            userId: 8,
            displayName: 'Bob Member',
            isHost: false,
            canReceiveHost: true,
          ),
          ChatMember(
            userId: 9,
            displayName: 'Carol Member',
            isHost: false,
            canReceiveHost: true,
          ),
        ],
      );
      final cubit = await mountSheet(
        tester,
        userId: 7,
        thread: activeThread,
        members: repo.currentMembers,
        repository: repo,
      );

      // Host never sees kick for self/host, sees kick for non-host
      expect(find.byKey(const Key('chat_group_kick_member_7')), findsNothing);
      expect(find.byKey(const Key('chat_group_kick_member_8')), findsOneWidget);

      // Rename with inline validation then valid name
      await tester.tap(find.byKey(const Key('chat_group_rename_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('chat_group_rename_input')),
        '   ',
      );
      await tester.tap(find.byKey(const Key('chat_group_rename_save')));
      await tester.pumpAndSettle();
      expect(find.text('Tên nhóm cần từ 1 đến 100 ký tự.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('chat_group_rename_input')),
        'Da Nang Crew',
      );
      await tester.tap(find.byKey(const Key('chat_group_rename_save')));
      await tester.pumpAndSettle();
      expect(find.text('Da Nang Crew'), findsOneWidget);

      // Kick requires confirmation naming both member and group
      await tester.tap(find.byKey(const Key('chat_group_kick_member_8')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bob Member'), findsWidgets);
      expect(find.textContaining('Da Nang Crew'), findsWidgets);
      await tester.tap(find.byKey(const Key('chat_group_kick_confirm')));
      await tester.pumpAndSettle();
      expect(repo.kickedIds, [8]);
      expect(find.text('Bob Member'), findsNothing);

      // Dissolve requires confirmation explaining read-only retention
      await tester.tap(find.byKey(const Key('chat_group_dissolve_button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('chế độ chỉ đọc'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat_group_dissolve_confirm')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('chat_group_readonly_badge')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('chat_group_rename_button')), findsNothing);
      await unmount(tester, cubit);
    },
  );

  testWidgets(
    'host leave requires explicit eligible replacement selection and handles none eligible',
    (tester) async {
      // Case 1: no eligible member (canReceiveHost == false)
      final cubit1 = await mountSheet(
        tester,
        userId: 7,
        thread: activeThread,
        members: const [
          ChatMember(userId: 7, displayName: 'Alice Host', isHost: true),
          ChatMember(
            userId: 8,
            displayName: 'Inactive Member',
            isHost: false,
            canReceiveHost: false,
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('chat_group_leave_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('chat_group_no_eligible_host')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('chat_group_leave_confirm')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('chat_group_leave_cancel')));
      await tester.pumpAndSettle();
      await unmount(tester, cubit1);

      // Case 2: eligible member present -> requires explicit tap before confirm enables
      var leftCallbackCalled = false;
      final repo = _SheetRepository(
        members: const [
          ChatMember(userId: 7, displayName: 'Alice Host', isHost: true),
          ChatMember(
            userId: 9,
            displayName: 'Carol Eligible',
            isHost: false,
            canReceiveHost: true,
          ),
        ],
      )..failLeaveOnce = true;
      final cubit2 = await mountSheet(
        tester,
        userId: 7,
        thread: activeThread,
        members: repo.currentMembers,
        repository: repo,
        onLeftGroup: () => leftCallbackCalled = true,
      );
      await tester.tap(find.byKey(const Key('chat_group_leave_button')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('chat_group_leave_confirm')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('replacement_host_9')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat_group_leave_confirm')));
      await tester.pumpAndSettle();
      // First attempt fails retryably -> stays open and retains same idempotency key on retry
      expect(find.byKey(const Key('chat_group_leave_error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat_group_leave_confirm')));
      await tester.pumpAndSettle();
      expect(leftCallbackCalled, isTrue);
      expect(repo.leaveKeys, hasLength(2));
      expect(repo.leaveKeys.toSet(), hasLength(1));
      await unmount(tester, cubit2);
    },
  );

  testWidgets('50-member group renders cleanly without layout overflow', (
    tester,
  ) async {
    final members = [
      const ChatMember(userId: 7, displayName: 'Alice Host', isHost: true),
      for (var i = 10; i < 59; i++)
        ChatMember(
          userId: i,
          displayName: 'Member Number $i With Long Display Name',
          isHost: false,
          canReceiveHost: true,
        ),
    ];
    final cubit = await mountSheet(
      tester,
      userId: 7,
      thread: activeThread,
      members: members,
    );
    expect(find.text('50 thành viên · Nhóm trò chuyện'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester, cubit);
  });
}

class _SheetRepository extends TestRepository {
  _SheetRepository({required List<ChatMember> members})
    : currentMembers = List.of(members);

  List<ChatMember> currentMembers;
  final kickedIds = <int>[];
  final leaveKeys = <String>[];
  bool failLeaveOnce = false;

  @override
  Future<List<ChatMember>> members(ChatThreadRef thread) async =>
      currentMembers;

  @override
  Future<ChatThread> renameChatGroup({
    required int groupId,
    required String name,
  }) async => ChatThread(
    ref: ChatThreadRef(kind: ChatKind.chatGroup, id: groupId),
    title: name,
    unreadCount: 0,
    hostUserId: 7,
    memberCount: currentMembers.length,
  );

  @override
  Future<void> kickChatGroupMember({
    required int groupId,
    required int memberUserId,
  }) async {
    kickedIds.add(memberUserId);
    currentMembers = currentMembers
        .where((m) => m.userId != memberUserId)
        .toList();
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
