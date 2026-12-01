import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/pages/messenger_page.dart';

import 'cubit/messenger_cubit_test.dart';

void main() {
  testWidgets('unread filter and deep-link back fall back to traveler home', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cubit = MessengerCubit(
      MessagingUseCases(TestRepository()),
      TestRealtime(),
      7,
    );
    addTearDown(cubit.close);
    cubit.emit(
      cubit.state.copyWith(
        threads: [
          directThread,
          const ChatThread(
            ref: ChatThreadRef(kind: ChatKind.group, id: 9),
            title: 'Unread group',
            unreadCount: 2,
          ),
        ],
      ),
    );
    final router = GoRouter(
      initialLocation: AppRoutes.travelerMessages,
      routes: [
        GoRoute(
          path: AppRoutes.travelerMessages,
          builder: (_, _) => BlocProvider.value(
            value: cubit,
            child: const MessengerPage(userId: 7),
          ),
        ),
        GoRoute(
          path: AppRoutes.traveler,
          builder: (_, _) => const Scaffold(body: Text('Traveler home')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chưa đọc'));
    await tester.pumpAndSettle();
    expect(find.text('Unread group'), findsOneWidget);
    expect(find.text('Recipient'), findsNothing);
    await tester.tap(find.byKey(const Key('messenger_back')));
    await tester.pumpAndSettle();
    expect(find.text('Traveler home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await cubit.close();
  });
}
