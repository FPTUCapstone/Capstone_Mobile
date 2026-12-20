import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/support_chat/domain/entities/support_chat.dart';
import 'package:trip_mate_mobile/features/support_chat/domain/usecases/send_support_message.dart';
import 'package:trip_mate_mobile/features/support_chat/presentation/cubit/support_chat_cubit.dart';
import 'package:trip_mate_mobile/features/support_chat/presentation/pages/support_chat_page.dart';

import 'support_chat_test.dart' show FakeChatRepository;

void main() {
  late FakeChatRepository repository;
  late SupportChatCubit cubit;
  setUp(() {
    repository = FakeChatRepository();
    cubit = SupportChatCubit(SendSupportMessage(repository));
  });
  tearDown(() async {
    await cubit.close();
  });
  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: BlocProvider.value(value: cubit, child: const SupportChatPage()),
    ),
  );

  testWidgets(
    'result actions select a record in the same chat and Clear chat clears it',
    (tester) async {
      await mount(tester);
      await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Find tours');
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      repository.pending.complete(
        const SupportChatReply(
          answer: 'Matching tour',
          sources: [],
          actions: [
            SupportChatAction(
              type: SupportChatActionType.selectContext,
              label: 'Choose beach tour',
              description: 'View available departures',
              context: SupportChatContext(kind: 'tour', id: '12'),
              prompt: 'Available departures',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Choose beach tour'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Choose beach tour'))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      await tester.tap(find.text('Choose beach tour'));
      await tester.pump();
      expect(repository.requests.last.message, 'Available departures');
      expect(repository.requests.last.context?.id, '12');
      expect(repository.requests.last.history, hasLength(2));
      repository.complete();
      await tester.pumpAndSettle();
      expect(find.text('Find tours'), findsOneWidget);
      expect(find.text('Đang chọn tour #12'), findsOneWidget);
      await tester.tap(find.byTooltip('Xóa cuộc trò chuyện'));
      await tester.pumpAndSettle();
      expect(cubit.state.messages, isEmpty);
      expect(cubit.state.context, isNull);
    },
  );

  testWidgets('safe action navigates and back keeps route-scoped chat', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoutes.supportChat,
      routes: [
        GoRoute(
          path: AppRoutes.supportChat,
          builder: (_, _) =>
              BlocProvider.value(value: cubit, child: const SupportChatPage()),
        ),
        GoRoute(
          path: AppRoutes.bookTourPattern,
          builder: (_, state) => Scaffold(
            appBar: AppBar(title: const Text('Booking form')),
            body: Text(
              'Schedule ${state.uri.queryParameters['scheduleId']}, adults ${state.uri.queryParameters['adults']}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Book tour');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    repository.pending.complete(
      const SupportChatReply(
        answer: 'Review your booking',
        sources: [],
        actions: [
          SupportChatAction(
            type: SupportChatActionType.navigate,
            label: 'Review booking',
            url: '/tours/12/book?scheduleId=34&adults=3',
          ),
          SupportChatAction(
            type: SupportChatActionType.navigate,
            label: 'Unsafe action',
            url: 'https://evil.test/tours/12',
          ),
          SupportChatAction(
            type: SupportChatActionType.navigate,
            label: 'Unsupported action',
            url: '/partner/bookings',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unsafe action'), findsNothing);
    expect(find.text('Unsupported action'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Review booking'));
    await tester.pumpAndSettle();
    expect(find.text('Schedule 34, adults 3'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Review your booking'), findsOneWidget);
    expect(repository.requests, hasLength(1));
  });

  testWidgets('long action labels fit a narrow screen with keyboard and large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: BlocProvider.value(value: cubit, child: const SupportChatPage()),
      ),
    );
    await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Find a trip');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    repository.pending.complete(
      const SupportChatReply(
        answer: 'Your options',
        sources: [],
        actions: [
          SupportChatAction(
            type: SupportChatActionType.selectContext,
            label:
                'Choose this tour with a long accessible label that wraps across lines',
            description:
                'Review departure times and participant availability for this matching tour',
            context: SupportChatContext(kind: 'tour', id: '12'),
            prompt: 'Tour details',
          ),
          SupportChatAction(
            type: SupportChatActionType.navigate,
            label: 'View this tour',
            url: '/tours/12',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      find.text(
        'Choose this tour with a long accessible label that wraps across lines',
      ),
      findsOneWidget,
    );
  });

  testWidgets('action replies preserve an unsent composer draft', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Find tours');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    repository.pending.complete(
      const SupportChatReply(
        answer: 'Matching tours',
        sources: [],
        actions: [
          SupportChatAction(
            type: SupportChatActionType.selectContext,
            label: 'Choose tour',
            context: SupportChatContext(kind: 'tour', id: '7'),
            prompt: 'Show this tour',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.bySemanticsLabel('Tin nhắn'),
      'My unsent question',
    );
    await tester.tap(find.text('Choose tour'));
    await tester.pump();
    repository.complete();
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'My unsent question',
    );
  });

  testWidgets(
    'send, loading, plain text answer and keyboard-safe small screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester);
      await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Help me');
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(repository.requests.single.message, 'Help me');
      repository.complete(answer: '<b>plain text</b>');
      await tester.pumpAndSettle();
      expect(find.text('<b>plain text</b>'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('error retry preserves question', (tester) async {
    await mount(tester);
    await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Help');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    repository.pending.completeError(const ServerFailure());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(repository.requests.last.message, 'Help');
    repository.complete();
    await tester.pumpAndSettle();
    expect(find.text('Helpful answer'), findsOneWidget);
  });

  testWidgets('sources render as plain text without a URL action', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Refund policy');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    repository.complete(
      sources: const [
        SupportChatSource(
          id: 'policy',
          title: '<b>Refund policy</b>',
          url: '/help/refunds',
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('<b>Refund policy</b>'), findsNothing);
    await tester.tap(find.text('Nguồn tham khảo (1)'));
    await tester.pumpAndSettle();
    expect(find.text('<b>Refund policy</b>'), findsOneWidget);
    expect(find.text('/help/refunds'), findsNothing);
  });

  testWidgets('explicit route context can be cleared without entering IDs', (
    tester,
  ) async {
    cubit.selectContext(const SupportChatContext(kind: 'refund', id: '12'));
    await mount(tester);
    expect(find.text('Đang chọn hoàn tiền #12'), findsOneWidget);
    await tester.tap(find.byTooltip('Xóa ngữ cảnh'));
    await tester.pumpAndSettle();
    expect(cubit.state.context, isNull);
    expect(
      find.text('Hãy hỏi về tour, đơn đặt tour, hoàn tiền hoặc lịch trình.'),
      findsOneWidget,
    );
    expect(repository.requests, isEmpty);
  });

  testWidgets(
    'tour choices group related actions in one padded full-width card',
    (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester);
      await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Find a tour');
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      repository.pending.complete(
        const SupportChatReply(
          answer: 'Choose a tour',
          sources: [],
          actions: [
            SupportChatAction(
              type: SupportChatActionType.selectContext,
              label: 'Tour Sơn Trà và Ngũ Hành Sơn',
              description: '650.000 VND/người lớn. Còn 20 chỗ.',
              context: SupportChatContext(kind: 'tour', id: '12'),
              prompt: 'Available departures',
            ),
            SupportChatAction(
              type: SupportChatActionType.navigate,
              label: 'Xem Tour Sơn Trà và Ngũ Hành Sơn',
              url: '/tours/12',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tour Sơn Trà và Ngũ Hành Sơn'), findsOneWidget);
      expect(find.text('Xem Tour Sơn Trà và Ngũ Hành Sơn'), findsNothing);
      expect(find.text('Hỏi về tour'), findsOneWidget);
      expect(find.text('Xem tour'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('support-tour-12'))).width,
        328,
      );
      await tester.ensureVisible(find.text('Hỏi về tour'));
      await tester.tap(find.text('Hỏi về tour'));
      await tester.pump();
      expect(repository.requests.last.context?.id, '12');
      repository.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('leaving page during response does not update disposed scroll', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(find.bySemanticsLabel('Tin nhắn'), 'Help');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    repository.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'separates right user bubble from left AI bubble and renders POI photo carousel',
    (tester) async {
      await mount(tester);
      await tester.enterText(
        find.bySemanticsLabel('Tin nhắn'),
        'Gợi ý điểm check-in Sơn Trà',
      );
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pump();
      expect(find.text('Đang kiểm tra…'), findsOneWidget);

      repository.pending.complete(
        const SupportChatReply(
          answer: 'Hai địa điểm nổi bật tại Sơn Trà:',
          sources: [],
          actions: [
            SupportChatAction(
              type: SupportChatActionType.navigate,
              label: 'Chùa Linh Ứng',
              description: 'Tâm linh · Đang mở · 4.8★',
              url: '/pois/12',
              imageUrl: 'https://cdn.example.test/linh-ung.jpg',
            ),
            SupportChatAction(
              type: SupportChatActionType.navigate,
              label: 'Đỉnh Bàn Cờ',
              url: '/pois/18',
              imageUrl: 'https://cdn.example.test/ban-co.jpg',
            ),
            SupportChatAction(
              type: SupportChatActionType.navigate,
              label: 'Khám phá địa điểm',
              url: '/pois',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Xin chào! Mình là trợ lý AI của TripMate. Mình có thể giúp gì cho bạn hôm nay?',
        ),
        findsOneWidget,
      );
      expect(find.text('Bạn'), findsOneWidget);
      expect(find.text('Hỗ trợ TripMate'), findsNWidgets(2));
      expect(find.text('AI'), findsNWidgets(3));
      expect(find.bySemanticsLabel('Chùa Linh Ứng'), findsOneWidget);
      expect(find.bySemanticsLabel('Đỉnh Bàn Cờ'), findsOneWidget);
      expect(find.bySemanticsLabel('Khám phá địa điểm'), findsOneWidget);
      expect(find.text('Xem địa điểm →'), findsNWidgets(2));

      final userLeft = tester.getTopLeft(find.text('Bạn')).dx;
      final aiLeft = tester.getTopLeft(find.text('Hỗ trợ TripMate').last).dx;
      expect(userLeft, greaterThan(aiLeft));
      expect(repository.requests.single.history, isEmpty);
    },
  );

  testWidgets(
    'always greets user first on open and after clearing conversation',
    (tester) async {
      await mount(tester);

      const greeting =
          'Xin chào! Mình là trợ lý AI của TripMate. Mình có thể giúp gì cho bạn hôm nay?';
      expect(find.text(greeting), findsOneWidget);
      expect(find.text('Hỗ trợ TripMate'), findsOneWidget);
      expect(find.text('📸 Ảnh địa điểm Đà Nẵng'), findsOneWidget);
      expect(find.text('💳 Chính sách hoàn tiền'), findsNothing);

      await tester.tap(find.text('📸 Ảnh địa điểm Đà Nẵng'));
      await tester.pump();
      repository.complete();
      await tester.pumpAndSettle();

      expect(find.text(greeting), findsOneWidget);
      expect(find.text('📸 Ảnh địa điểm Đà Nẵng'), findsNothing);
      expect(repository.requests.single.history, isEmpty);

      await tester.tap(find.byTooltip('Xóa cuộc trò chuyện'));
      await tester.pumpAndSettle();
      expect(find.text(greeting), findsOneWidget);
      expect(find.text('📸 Ảnh địa điểm Đà Nẵng'), findsOneWidget);
    },
  );

  testWidgets(
    'pairs itinerary and refund actions into unified cards and keeps /itineraries visible',
    (tester) async {
      await mount(tester);
      await tester.enterText(
        find.bySemanticsLabel('Tin nhắn'),
        'Xem lịch trình của tôi',
      );
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      repository.pending.complete(
        const SupportChatReply(
          answer: 'Bạn hiện có các mục sau:',
          sources: [],
          actions: [
            SupportChatAction(
              type: SupportChatActionType.selectContext,
              label: 'Lịch trình 19/12/2026',
              description: '4 điểm · Nháp',
              context: SupportChatContext(kind: 'itinerary', id: '42'),
              prompt: 'Xem lịch trình này',
            ),
            SupportChatAction(
              type: SupportChatActionType.navigate,
              label: 'Mở Lịch trình 19/12/2026',
              url: '/itinerary/42',
            ),
            SupportChatAction(
              type: SupportChatActionType.selectContext,
              label: 'Hoàn tiền Tour Đà Nẵng',
              context: SupportChatContext(kind: 'refund', id: '99'),
              prompt: 'Kiểm tra tiến độ hoàn tiền',
            ),
            SupportChatAction(
              type: SupportChatActionType.navigate,
              label: 'Xem hoàn tiền Tour Đà Nẵng',
              url: '/bookings/99/refund',
            ),
            SupportChatAction(
              type: SupportChatActionType.navigate,
              label: 'Xem tất cả lịch trình',
              url: '/itineraries',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('support-itinerary-42')),
        findsOneWidget,
      );
      expect(find.text('Hỏi về lịch trình'), findsOneWidget);
      expect(find.text('Xem lịch trình'), findsOneWidget);
      expect(find.text('Mở Lịch trình 19/12/2026'), findsNothing);

      expect(find.byKey(const ValueKey('support-refund-99')), findsOneWidget);
      expect(find.text('Kiểm tra hoàn tiền'), findsOneWidget);
      expect(find.text('Xem hoàn tiền'), findsOneWidget);

      expect(find.bySemanticsLabel('Xem tất cả lịch trình'), findsOneWidget);
    },
  );

  testWidgets('formats inline bullet answers onto separate lines', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(
      find.bySemanticsLabel('Tin nhắn'),
      'TripMate có tính năng gì?',
    );
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    repository.pending.complete(
      const SupportChatReply(
        answer: 'Tính năng chính: • Khám phá địa điểm • Lập lịch trình tự động',
        sources: [],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tính năng chính:'), findsOneWidget);
    expect(find.text('Khám phá địa điểm'), findsOneWidget);
    expect(find.text('Lập lịch trình tự động'), findsOneWidget);
    final firstY = tester.getTopLeft(find.text('Khám phá địa điểm')).dy;
    final secondY = tester.getTopLeft(find.text('Lập lịch trình tự động')).dy;
    expect(secondY, greaterThan(firstY));
  });
}
