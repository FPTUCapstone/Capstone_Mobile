import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_services_hub_page.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/messaging_message_tile.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/trip_alert.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/travel_group_details_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_alerts_sheet.dart';

final class _FakeCommercialBookingRepository
    implements CommercialBookingRepository {
  @override
  Future<CommercialServiceCatalogPage> explore({
    required String category,
    String? search,
    int page = 1,
  }) async {
    return (
      items: <CommercialServiceCatalogItem>[
        (
          id: 1,
          category: category,
          name: category == 'Vehicle'
              ? 'Xe 7 chỗ có tài xế'
              : 'Hải sản Biển Xanh',
          providerName: 'Miền Trung Rental',
          priceAmount: 850000,
          priceUnit: 'PerDay',
          refundableDepositAmount: category == 'Vehicle' ? 3000000 : null,
          fulfilmentLocationLabel: 'Miền Trung Car Rental - sân bay Đà Nẵng',
          poiId: 12,
          coverImageUrl: null,
        ),
      ],
      totalPages: 1,
    );
  }

  @override
  Future<CommercialServiceDetail> detail(int serviceId) =>
      throw UnimplementedError();
  @override
  Future<List<CommercialOption>> options(int poiId) =>
      throw UnimplementedError();
  @override
  Future<List<CommercialSlot>> availability(int serviceId) =>
      throw UnimplementedError();
  @override
  Future<CommercialBookingReceipt> submit(
    CommercialBookingRequest request,
    String key,
  ) => throw UnimplementedError();
  @override
  Future<List<TravelerServiceRequest>> requests({
    int? beforeId,
    int? itineraryId,
  }) => throw UnimplementedError();
  @override
  Future<TravelerServiceRequest> requestById(int id) =>
      throw UnimplementedError();
  @override
  Future<num> cancel(int id, {required num expectedRefund}) =>
      throw UnimplementedError();
  @override
  Future<ServiceCheckout> createPayment(int id) => throw UnimplementedError();
  @override
  Future<ServicePaymentOutcome> syncPayment(int id) =>
      throw UnimplementedError();
  @override
  Future<ServicePaymentOutcome> completeMockPayment(int id) =>
      throw UnimplementedError();
}

void main() {
  test('ChatThreadDto parses createdAtUtc and avatarUrl for travel groups', () {
    final dto = ChatThreadDto.fromJson({
      'groupId': 42,
      'groupName': 'Đà Nẵng Squad',
      'itineraryId': 11,
      'itineraryTitle': 'Trip 11',
      'itinerarySourceType': 'Manual',
      'hostUserId': 3,
      'memberCount': 2,
      'status': 'Active',
      'lastMessage': null,
      'lastMessageAtUtc': null,
      'unreadCount': 0,
      'createdAtUtc': '2026-12-13T15:00:00Z',
      'avatarUrl':
          '/api/v1/travel-groups/42/avatar/00000000-0000-0000-0000-000000000001',
    }, ChatKind.group);

    final thread = dto.toDomain();
    expect(thread.createdAtUtc, DateTime.utc(2026, 12, 13, 15, 0, 0));
    expect(
      thread.avatarUrl,
      '/api/v1/travel-groups/42/avatar/00000000-0000-0000-0000-000000000001',
    );
  });

  testWidgets('MessagingMessageTile aligns own structured card to right', (
    tester,
  ) async {
    final thread = ChatThread(
      ref: const ChatThreadRef(kind: ChatKind.group, id: 1),
      title: 'ABc',
      unreadCount: 0,
      hostUserId: 3,
      memberCount: 3,
    );
    final notice = ChatMessage(
      id: 99,
      thread: thread.ref,
      senderUserId: 3,
      senderName: 'Nguyễn Văn Linh',
      type: ChatMessageType.broadcast,
      content: 'Mai đi thể dục',
      createdAtUtc: DateTime.utc(2026, 12, 13, 15, 40),
      metadata: ChatMetadata(title: 'Mai đi thể dục', content: 'mai 7h'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessagingMessageTile(
            message: notice,
            thread: thread,
            userId: 3,
            busy: false,
            onInteract: (_, _) async => null,
          ),
        ),
      ),
    );

    final col = tester.widget<Column>(
      find
          .descendant(
            of: find.byType(MessagingMessageTile),
            matching: find.byType(Column),
          )
          .first,
    );
    expect(col.crossAxisAlignment, CrossAxisAlignment.end);
  });

  testWidgets(
    'CommercialServicesHubPage renders Vehicle card without overflow at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final cubit = CommercialBookingCubit(_FakeCommercialBookingRepository());
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<CommercialBookingCubit>.value(
            value: cubit,
            child: CommercialServicesHubPage(
              initialTab: 1,
              staysTabBuilder: (_) => const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Xe 7 chỗ có tài xế'), findsOneWidget);
      expect(find.textContaining('850.000 ₫'), findsOneWidget);
      expect(find.textContaining('Cọc hoàn lại: 3.000.000 ₫'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TripAlertsSheet dismisses itself when Confirm Arrival is tapped',
    (tester) async {
      TripAlert? tapped;
      final alert = TripAlert(
        id: 'd1',
        title: 'Trễ lịch trình',
        description: 'Bạn đang trễ 15 phút',
        severity: AlertSeverity.warning,
        type: TripAlertType.delay,
        affectedStopName: 'Cầu Rồng',
        affectedItemId: 101,
        timestamp: DateTime.utc(2026, 12, 13, 12),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => TripAlertsSheet(
                    alerts: [alert],
                    onConfirmArrival: (a) => tapped = a,
                  ),
                ),
                child: const Text('Mở'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận đã đến'), findsOneWidget);

      await tester.tap(find.text('Xác nhận đã đến'));
      await tester.pumpAndSettle();

      expect(tapped, alert);
      expect(find.byType(TripAlertsSheet), findsNothing);
    },
  );

  testWidgets(
    'TravelGroupDetailsPage back button returns to itinerary when stack cannot pop',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/groups/1',
        routes: [
          GoRoute(
            path: '/groups/:groupId',
            builder: (_, _) => const TravelGroupDetailsPage(
              groupId: 1,
              group: TravelGroup(id: 1, name: 'acb', itineraryId: 1732),
              isHost: true,
              currentUserId: 3,
            ),
          ),
          GoRoute(
            path: '/traveler/itineraries/:itineraryId',
            builder: (_, state) => Scaffold(
              body: Text('Itinerary ${state.pathParameters['itineraryId']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('travel_group_back_button')));
      await tester.pumpAndSettle();

      expect(find.text('Itinerary 1732'), findsOneWidget);
    },
  );

  testWidgets(
    'TravelGroupDetailsPage tapping avatar opens change/remove action sheet',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: TravelGroupDetailsPage(
            groupId: 1,
            group: TravelGroup(
              id: 1,
              name: 'acb',
              itineraryId: 1732,
              avatarUrl: 'https://example.com/group.png',
            ),
            isHost: true,
            currentUserId: 3,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('travel_group_avatar_button')));
      await tester.pumpAndSettle();

      expect(find.text('Ảnh đại diện nhóm'), findsOneWidget);
      expect(find.text('Chọn ảnh mới từ thư viện'), findsOneWidget);
      expect(find.text('Xóa ảnh nhóm hiện tại'), findsOneWidget);
    },
  );

  testWidgets(
    'TravelGroupDetailsPage hides remove option in avatar sheet when avatarUrl is null',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: TravelGroupDetailsPage(
            groupId: 1,
            group: TravelGroup(id: 1, name: 'acb', itineraryId: 1732),
            isHost: true,
            currentUserId: 3,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('travel_group_edit_avatar_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ảnh đại diện nhóm'), findsOneWidget);
      expect(find.text('Chọn ảnh mới từ thư viện'), findsOneWidget);
      expect(find.text('Xóa ảnh nhóm hiện tại'), findsNothing);
    },
  );
}
