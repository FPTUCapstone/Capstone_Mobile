import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/auth/domain/entities/user_role.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/pages/messenger_page.dart';

import 'cubit/messenger_cubit_test.dart'
    show TestRepository, TestRealtime, directThread;

const _travel = ChatThread(
  ref: ChatThreadRef(kind: ChatKind.group, id: 1),
  title: 'Travel group',
  unreadCount: 0,
  hostUserId: 7,
  memberCount: 3,
  itineraryId: 42,
);
const _independent = ChatThread(
  ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 1),
  title: 'Chat friends',
  unreadCount: 0,
  hostUserId: 7,
  memberCount: 3,
);

void main() {
  Future<({GoRouter router, MessengerCubit cubit})> mount(
    WidgetTester tester, {
    ChatThread? thread,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cubit = MessengerCubit(
      MessagingUseCases(_Repository()),
      TestRealtime(),
      7,
    );
    cubit.emit(cubit.state.copyWith(selected: thread, threads: [?thread]));
    addTearDown(cubit.close);
    final router = GoRouter(
      initialLocation: AppRoutes.travelerMessages,
      routes: [
        GoRoute(
          path: AppRoutes.travelerMessages,
          builder: (_, _) => BlocProvider.value(
            value: cubit,
            child: MessengerPage(
              userId: 7,
              userRole: UserRole.traveler,
              initialGroupId: thread?.id,
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.travelGroupMembers,
          name: AppRouteNames.travelGroupMembers,
          builder: (_, state) => Scaffold(
            body: Text('Members ${state.pathParameters['groupId']}'),
          ),
        ),
        GoRoute(
          path: AppRoutes.groupLocationSharing,
          builder: (_, state) => Scaffold(
            body: Text('Location setup ${state.pathParameters['groupId']}'),
          ),
        ),
        GoRoute(
          path: AppRoutes.activeTripLivePattern,
          builder: (_, state) => Scaffold(
            body: Text('Live GPS ${state.pathParameters['itineraryId']}'),
          ),
        ),
        GoRoute(
          path: AppRoutes.joinTravelGroup,
          name: AppRouteNames.joinTravelGroup,
          builder: (_, _) => const Scaffold(body: Text('Invite code entry')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pumpAndSettle();
    return (router: router, cubit: cubit);
  }

  Future<void> unmount(WidgetTester tester, MessengerCubit cubit) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await cubit.close();
  }

  testWidgets('travel title opens existing UC19 members route', (tester) async {
    final fixture = await mount(tester, thread: _travel);
    await tester.tap(find.byKey(const Key('conversation_members_title')));
    await tester.pumpAndSettle();
    expect(find.text('Members 1'), findsOneWidget);
    await unmount(tester, fixture.cubit);
  });
  testWidgets(
    'travel controls open UC22 setup and itinerary GPS using distinct IDs',
    (tester) async {
      final fixture = await mount(tester, thread: _travel);
      await tester.tap(find.byKey(const Key('fixed_chat_tools_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thiết lập chia sẻ vị trí'));
      await tester.pumpAndSettle();
      expect(find.text('Location setup 1'), findsOneWidget);
      fixture.router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fixed_chat_tools_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPS trực tiếp chuyến đi'));
      await tester.pumpAndSettle();
      expect(find.text('Live GPS 42'), findsOneWidget);
      await unmount(tester, fixture.cubit);
    },
  );
  testWidgets('invite code is discoverable in conversation list', (
    tester,
  ) async {
    final fixture = await mount(tester);
    await tester.tap(find.byKey(const Key('join_group_code_button')));
    await tester.pumpAndSettle();
    expect(find.text('Invite code entry'), findsOneWidget);
    await unmount(tester, fixture.cubit);
  });
  testWidgets('independent title loads real members without travel controls', (
    tester,
  ) async {
    final fixture = await mount(tester, thread: _independent);
    expect(find.byKey(const Key('travel_group_controls')), findsNothing);
    expect(find.byKey(const Key('important_messages_button')), findsNothing);
    await tester.tap(find.byKey(const Key('conversation_members_title')));
    await tester.pumpAndSettle();
    expect(find.text('An'), findsOneWidget);
    expect(find.text('Trưởng nhóm'), findsOneWidget);
    await unmount(tester, fixture.cubit);
  });
  testWidgets(
    'closed independent chat group keeps composer disabled while allowing group info sheet',
    (tester) async {
      const closed = ChatThread(
        ref: ChatThreadRef(kind: ChatKind.chatGroup, id: 1),
        title: 'Closed friends',
        unreadCount: 0,
        hostUserId: 7,
        memberCount: 2,
        status: ChatThreadStatus.closed,
      );
      final fixture = await mount(tester, thread: closed);
      fixture.cubit.emit(fixture.cubit.state.copyWith(blocked: true));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat_draft_input')))
            .enabled,
        isFalse,
      );
      await tester.tap(find.byKey(const Key('conversation_members_title')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('chat_group_readonly_badge')),
        findsOneWidget,
      );
      expect(find.text('An'), findsOneWidget);
      await unmount(tester, fixture.cubit);
    },
  );
  for (final thread in [_independent, directThread]) {
    testWidgets(
      '${thread.kind.name} plus offers sharing without travel controls',
      (tester) async {
        final fixture = await mount(tester, thread: thread);
        await tester.tap(find.byKey(const Key('fixed_chat_tools_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tool_share_itinerary')), findsOneWidget);
        expect(find.byKey(const Key('tool_location')), findsNothing);
        expect(find.byKey(const Key('tool_live')), findsNothing);
        expect(find.byKey(const Key('tool_invite')), findsNothing);
        expect(find.byKey(const Key('tool_create_poll')), findsNothing);
        await unmount(tester, fixture.cubit);
      },
    );
  }
  testWidgets('blocked conversation keeps the plus disabled', (tester) async {
    final fixture = await mount(tester, thread: _travel);
    fixture.cubit.emit(fixture.cubit.state.copyWith(blocked: true));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('fixed_chat_tools_button')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('chat_draft_input')))
          .enabled,
      isFalse,
    );
    await unmount(tester, fixture.cubit);
  });
  testWidgets('latest important question and counts stay above history', (
    tester,
  ) async {
    final fixture = await mount(tester, thread: _travel);
    fixture.cubit.emit(
      fixture.cubit.state.copyWith(
        importantMessages: [
          ChatMessage(
            id: 99,
            thread: _travel.ref,
            senderUserId: 7,
            senderName: 'An',
            type: ChatMessageType.poll,
            content: 'Đi đâu ngày mai?',
            metadata: ChatMetadata(pollOptions: ['Biển', 'Núi']),
            createdAtUtc: DateTime.utc(2026),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final preview = find.descendant(
      of: find.byKey(const Key('important_messages_button')),
      matching: find.textContaining('Đi đâu ngày mai?'),
    );
    expect(preview, findsOneWidget);
    expect(find.textContaining('Biển (0) · Núi (0)'), findsOneWidget);
    expect(tester.widget<Text>(preview).maxLines, 2);
    await unmount(tester, fixture.cubit);
  });
  testWidgets(
    'important entry is fixed and queries outside loaded chat history',
    (tester) async {
      final fixture = await mount(tester, thread: _travel);
      expect(find.byKey(const Key('fixed_chat_tools_button')), findsOneWidget);
      expect(find.text('Tiện ích'), findsNothing);
      expect(
        tester.getCenter(find.byKey(const Key('fixed_chat_tools_button'))).dx,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('chat_draft_input'))).dx,
        ),
      );
      await tester.tap(find.byKey(const Key('important_messages_button')));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có nội dung quan trọng.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester, fixture.cubit);
    },
  );
}

class _Repository extends TestRepository {
  @override
  Future<List<ChatMember>> members(ChatThreadRef thread) async => [
    const ChatMember(userId: 7, displayName: 'An', isHost: true),
  ];
  @override
  Future<ChatPage<ChatMessage>> important(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) async => ChatPage(items: [], nextBeforeId: null);
}
