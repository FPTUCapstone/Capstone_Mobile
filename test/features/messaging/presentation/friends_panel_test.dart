import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/usecases/friendship_use_cases.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/friends_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/pages/friends_panel.dart';

import '../domain/friendship_use_cases_test.dart' show FakeFriendships;
import 'cubit/messenger_cubit_test.dart' show TestRepository;

void main() {
  testWidgets('incoming and outgoing requests expose only permitted actions', (
    tester,
  ) async {
    final repo = FakeFriendships()
      ..rows = [
        const Friendship(
          userId: 8,
          displayName: 'Incoming',
          status: FriendshipStatus.pending,
          requestedByUserId: 8,
        ),
        const Friendship(
          userId: 9,
          displayName: 'Outgoing',
          status: FriendshipStatus.pending,
          requestedByUserId: 7,
        ),
      ];
    final cubit = FriendsCubit(
      FriendshipUseCases(repo),
      MessagingUseCases(TestRepository()),
      7,
    );
    addTearDown(cubit.close);
    await cubit.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider.value(
          value: cubit,
          child: FriendsPanel(onMessage: (_) async => null),
        ),
      ),
    );
    await tester.tap(find.text('Lời mời nhận'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('friend_accept_8')), findsOneWidget);
    expect(find.byKey(const Key('friend_decline_8')), findsOneWidget);
    expect(find.byKey(const Key('friend_cancel_8')), findsNothing);
    await tester.tap(find.text('Đã gửi'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('friend_cancel_9')), findsOneWidget);
    expect(find.byKey(const Key('friend_accept_9')), findsNothing);
    expect(find.byKey(const Key('friend_decline_9')), findsNothing);
  });

  testWidgets('friend actions wrap on small screens with larger theme text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = FakeFriendships()
      ..rows = [
        const Friendship(
          userId: 8,
          displayName: 'A very long traveler display name that wraps',
          status: FriendshipStatus.accepted,
          requestedByUserId: 7,
        ),
      ];
    final cubit = FriendsCubit(
      FriendshipUseCases(repo),
      MessagingUseCases(TestRepository()),
      7,
    );
    addTearDown(cubit.close);
    await cubit.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.7)),
          child: child!,
        ),
        home: BlocProvider.value(
          value: cubit,
          child: FriendsPanel(onMessage: (_) async => null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('friend_remove_8')), findsOneWidget);
  });

  testWidgets('removal requires confirmation and leaves messaging available', (
    tester,
  ) async {
    final repo = FakeFriendships()
      ..rows = [
        const Friendship(
          userId: 8,
          displayName: 'An',
          status: FriendshipStatus.accepted,
          requestedByUserId: 7,
        ),
      ];
    final cubit = FriendsCubit(
      FriendshipUseCases(repo),
      MessagingUseCases(TestRepository()),
      7,
    );
    addTearDown(cubit.close);
    await cubit.load();
    var messaged = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider.value(
          value: cubit,
          child: FriendsPanel(
            onMessage: (_) async {
              messaged = true;
              return null;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('friend_remove_8')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Lịch sử trò chuyện vẫn được giữ'),
      findsOneWidget,
    );
    expect(repo.actions, isEmpty);
    await tester.tap(find.text('Giữ bạn bè'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhắn tin'));
    await tester.pumpAndSettle();
    expect(messaged, isTrue);
    await tester.tap(find.byKey(const Key('friend_remove_8')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hủy kết bạn'));
    await tester.pumpAndSettle();
    expect(repo.actions, [FriendshipAction.remove]);
    expect(cubit.state.friendships, isEmpty);
  });
}
