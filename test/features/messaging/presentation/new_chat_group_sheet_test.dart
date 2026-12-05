import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/new_chat_group_sheet.dart';

import 'cubit/messenger_cubit_test.dart' show TestRepository, TestRealtime;

void main() {
  testWidgets(
    'group creation selects across searches and retains form after failure',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _Repository();
      final cubit = MessengerCubit(MessagingUseCases(repo), TestRealtime(), 7);
      addTearDown(cubit.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: NewChatGroupSheet(onCreated: (_) async {}),
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('chat_group_name')),
        'Friends',
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('create_chat_group_submit')),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const Key('chat_group_user_search')),
        '0999000048',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat_group_user_8')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('chat_group_user_search')),
        '0999000049',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat_group_user_9')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('create_chat_group_submit')));
      await tester.pumpAndSettle();
      expect(repo.selected, [8, 9]);
      expect(find.text('Friends'), findsOneWidget);
      expect(find.byType(InputChip), findsNWidgets(2));
      expect(find.textContaining('Mất kết nối mạng'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await cubit.close();
    },
  );
}

class _Repository extends TestRepository {
  List<int>? selected;
  @override
  Future<List<ChatUser>> searchUsers(String query) async => switch (query) {
    '0999000048' => const [ChatUser(userId: 8, displayName: 'An')],
    '0999000049' => const [ChatUser(userId: 9, displayName: 'Binh')],
    _ => const [],
  };
  @override
  Future<ChatThread> createChatGroup({
    required String name,
    required List<int> memberUserIds,
    required String clientRequestId,
  }) async {
    selected = memberUserIds;
    throw const NetworkFailure();
  }
}
