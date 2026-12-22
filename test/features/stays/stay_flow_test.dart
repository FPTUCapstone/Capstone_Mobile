import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_cubits.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_pages.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_widgets.dart';

void main() {
  for (final failure in [
    const NotFoundFailure(),
    const PermissionFailure(),
    const AuthenticationFailure(),
    const NetworkFailure(),
  ]) {
    test(
      'retains warm request data only for a retryable failure ($failure)',
      () async {
        var requestCount = 0;
        final cubit = StayLoadCubit(() async {
          if (++requestCount == 2) throw failure;
          return _inquiry(29, StayInquiryStatus.replied);
        });
        addTearDown(cubit.close);
        await cubit.load();
        expect(cubit.state.data?.id, 29);

        await cubit.load();

        expect(cubit.state.error, failure.message);
        expect(cubit.state.data?.id, failure is NetworkFailure ? 29 : null);
      },
    );
  }

  test(
    'a terminal pagination failure removes previously loaded requests',
    () async {
      final cursors = <int?>[];
      final cubit = StayListCubit<int>((_, cursor) async {
        cursors.add(cursor);
        if (cursor != null) throw const PermissionFailure();
        return List.generate(30, (index) => 33 - index);
      }, idOf: (id) => id);
      addTearDown(cubit.close);
      await cubit.refresh();

      await cubit.loadMore();

      expect(cubit.state.items, isEmpty);
      expect(cubit.state.hasMore, isFalse);
      await cubit.retry();
      expect(cursors, [null, 4, null]);
    },
  );

  testWidgets('placeholder coordinates hide the option to start at a stay', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StayStartingPointButton(
            facility: StayFacility(
              poiId: 14,
              name: 'Cơ sở chưa có vị trí',
              latitude: 0,
              longitude: 0,
              acceptingRequests: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Dùng làm điểm xuất phát'), findsNothing);
  });

  test(
    'retry keeps the submission key and blocks simultaneous sends',
    () async {
      final repository = _Repository();
      final cubit = StayDetailCubit(repository, 14);
      addTearDown(cubit.close);

      final draft = _draft();
      final first = cubit.submit(draft);
      await cubit.submit(draft);
      expect(repository.submissions, hasLength(1));
      repository.result.completeError(const NetworkFailure());
      await first;

      repository.result = Completer<StayInquiry>();
      final retry = cubit.submit(_draft());
      expect(repository.submissions, hasLength(2));
      expect(repository.submissions.last, repository.submissions.first);
      repository.result.complete(_inquiry(29, StayInquiryStatus.sent));
      await retry;
      expect(cubit.state.receipt?.id, 29);
    },
  );

  testWidgets('a closed facility remains available as a starting point', (
    tester,
  ) async {
    final repository = _Repository();
    StayFacility? candidate;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => StayDetailPage(repository: repository, poiId: 14),
        ),
        GoRoute(
          path: Uri.parse(AppRoutes.planFromStay(14)).path,
          builder: (_, state) {
            candidate = state.extra as StayFacility;
            return const Scaffold(body: Text('Mở form lập lịch'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Gửi yêu cầu lưu trú'), findsNothing);
    await tester.tap(find.text('Dùng làm điểm xuất phát'));
    await tester.pumpAndSettle();
    expect(find.text('Mở form lập lịch'), findsOneWidget);
    expect(candidate?.poiId, 14);
    expect(candidate?.latitude, 16.05);
  });

  testWidgets('notification detail loads the request and shows a response', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: StayRequestsPage(repository: repository, inquiryId: 29),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.openedInquiry, 29);
    expect(find.text('Hãy liên hệ lễ tân.'), findsOneWidget);
    expect(find.text('CƠ SỞ ĐÃ PHẢN HỒI'), findsOneWidget);
    expect(find.textContaining('thanh toán trực tiếp'), findsOneWidget);
  });

  testWidgets('accepting an offer books the room and leads to the payment', (
    tester,
  ) async {
    final repository = _Repository()..offerStatus = StayOfferStatus.open;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              StayRequestsPage(repository: repository, inquiryId: 29),
        ),
        GoRoute(
          path: AppRoutes.serviceRequest(89),
          builder: (_, _) => const Scaffold(body: Text('Yêu cầu dịch vụ')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Tổng giá: 2.400.000 ₫'), findsOneWidget);
    expect(
      find.text(
        'Địa điểm nhận phòng: Quầy lễ tân tầng 1 · 123 Võ Nguyên Giáp, Đà Nẵng',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Hướng dẫn khi đến: Nhận phòng từ 14:00, mang CCCD.'),
      findsOneWidget,
    );
    expect(find.text('Xem trên bản đồ'), findsNWidgets(2));
    expect(find.textContaining('600.000 ₫'), findsOneWidget);
    expect(find.textContaining('50.000 ₫/giờ'), findsOneWidget);
    expect(find.textContaining('thanh toán trực tiếp'), findsNothing);

    await tester.ensureVisible(find.text('Chấp nhận báo giá'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chấp nhận báo giá'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Địa điểm nhận phòng: Quầy lễ tân tầng 1 · 123 Võ Nguyên Giáp, Đà Nẵng.',
      ),
      findsOneWidget,
    );
    expect(repository.acceptedOffers, isEmpty);
    await tester.tap(find.text('Chấp nhận'));
    await tester.pumpAndSettle();
    expect(repository.acceptedOffers, [7]);
    expect(find.text('Chấp nhận báo giá'), findsNothing);

    await tester.ensureVisible(find.text('Xem đặt phòng và thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem đặt phòng và thanh toán'));
    await tester.pumpAndSettle();
    expect(find.text('Yêu cầu dịch vụ'), findsOneWidget);
  });

  testWidgets('a withdrawn offer explains itself and can no longer be taken', (
    tester,
  ) async {
    final repository = _Repository()
      ..offerStatus = StayOfferStatus.open
      ..withdrawOnAccept = true;
    await tester.pumpWidget(
      MaterialApp(
        home: StayRequestsPage(repository: repository, inquiryId: 29),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chấp nhận báo giá'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chấp nhận báo giá'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chấp nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Cơ sở đã rút báo giá.'), findsOneWidget);
    expect(find.text('Chấp nhận báo giá'), findsNothing);
  });

  testWidgets('submits a linked inquiry even if the stay has no coordinates', (
    tester,
  ) async {
    final repository = _Repository(
      acceptingRequests: true,
      hasCoordinates: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: StayDetailPage(repository: repository, poiId: 14, itineraryId: 9),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dùng làm điểm xuất phát'), findsNothing);

    for (final label in ['Ngày nhận phòng dự kiến', 'Ngày trả phòng dự kiến']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    final name = find.widgetWithText(TextFormField, 'Tên người liên hệ');
    final contact = find.widgetWithText(
      TextFormField,
      'Email hoặc số điện thoại',
    );
    await tester.enterText(name, 'Traveler');
    await tester.enterText(contact, 'không hợp lệ');
    await tester.pumpAndSettle();
    final send = find.text('Gửi yêu cầu lưu trú');
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(send.hitTestable(), findsOneWidget);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(repository.lastDraft, isNull);
    expect(find.text('Nhập email hoặc số điện thoại hợp lệ.'), findsOneWidget);

    await tester.enterText(contact, 'traveler@example.test');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(send.hitTestable(), findsOneWidget);
    await tester.tap(send);
    await tester.pump();
    final draft = repository.lastDraft!;
    expect(draft.itineraryId, 9);
    expect(draft.poiId, 14);
    expect(draft.departure.isAfter(draft.arrival), isTrue);
    expect(draft.contact, 'traveler@example.test');

    repository.result.complete(_inquiry(29, StayInquiryStatus.sent));
    await tester.pumpAndSettle();
    expect(find.text('Yêu cầu #29'), findsOneWidget);
    expect(find.text('ĐÃ GỬI'), findsOneWidget);
  });

  test('refresh with a new query discards an older response', () async {
    final older = Completer<List<int>>();
    final cubit = StayListCubit<int>(
      (query, _) => query == 'cũ' ? older.future : Future.value([14]),
      idOf: (id) => id,
    );
    addTearDown(cubit.close);
    final pending = cubit.refresh(query: 'cũ');
    await cubit.refresh(query: 'mới');
    older.complete([99]);
    await pending;
    expect(cubit.state.items, [14]);
  });

  test('loads older history when the first page has 30 records', () async {
    final cursors = <int?>[];
    final cubit = StayListCubit<int>((_, cursor) async {
      cursors.add(cursor);
      return cursor == null ? List.generate(30, (index) => 33 - index) : [3];
    }, idOf: (id) => id);
    addTearDown(cubit.close);

    await cubit.refresh();
    expect(cubit.state.hasMore, isTrue);
    await cubit.loadMore();
    expect(cursors, [null, 4]);
    expect(cubit.state.items.last, 3);
    expect(cubit.state.hasMore, isFalse);
  });

  testWidgets('itinerary suggestions preserve context and refresh on return', (
    tester,
  ) async {
    final repository = _Repository(withSuggestion: true);
    String? openedItinerary;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: ItineraryStays(repository: repository, itineraryId: 9),
          ),
        ),
        GoRoute(
          path: AppRoutes.stayDetailPattern,
          builder: (context, state) {
            openedItinerary = state.uri.queryParameters['itineraryId'];
            return Scaffold(
              body: TextButton(
                onPressed: () {
                  repository.linkedInquiries = [
                    _inquiry(29, StayInquiryStatus.replied),
                  ];
                  context.pop();
                },
                child: const Text('Về lịch trình'),
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhà nghỉ ven sông'));
    await tester.pumpAndSettle();
    expect(openedItinerary, '9');
    await tester.tap(find.text('Về lịch trình'));
    await tester.pumpAndSettle();
    expect(repository.queriedItineraries, [9, 9]);
    expect(find.text('Cơ sở đã phản hồi'), findsOneWidget);
  });
}

StayInquiryDraft _draft() => StayInquiryDraft(
  poiId: 14,
  itineraryId: 9,
  arrival: DateTime(2030, 12, 5),
  departure: DateTime(2030, 12, 7),
  guests: 2,
  contactName: 'Traveler',
  contact: 'traveler@example.test',
);

StayInquiry _inquiry(int id, StayInquiryStatus status, {StayOffer? offer}) =>
    StayInquiry(
      offer: offer,
      id: id,
      poiId: 14,
      facilityName: 'Nhà nghỉ ven sông',
      facilityAddress: '123 Võ Nguyên Giáp, Đà Nẵng',
      facilityLatitude: 16.0544,
      facilityLongitude: 108.2422,
      itineraryId: 9,
      arrival: DateTime(2030, 12, 5),
      departure: DateTime(2030, 12, 7),
      guests: 2,
      status: status,
      reply: status == StayInquiryStatus.replied ? 'Hãy liên hệ lễ tân.' : null,
    );

final class _Repository implements StayRepository {
  _Repository({
    this.acceptingRequests = false,
    this.withSuggestion = false,
    this.hasCoordinates = true,
  });

  final bool acceptingRequests;
  final bool withSuggestion;
  final bool hasCoordinates;
  final submissions = <String>[];
  final queriedItineraries = <int?>[];
  Completer<StayInquiry> result = Completer<StayInquiry>();
  List<StayInquiry> linkedInquiries = [];
  StayInquiryDraft? lastDraft;
  int? openedInquiry;
  StayOfferStatus? offerStatus;
  bool withdrawOnAccept = false;
  final acceptedOffers = <int>[];

  @override
  Future<List<StayFacility>> catalog({String? query, int? beforeId}) async =>
      [];

  @override
  Future<StayFacility> facility(int poiId) async => StayFacility(
    poiId: poiId,
    name: 'Nhà nghỉ ven sông',
    latitude: hasCoordinates ? 16.05 : null,
    longitude: hasCoordinates ? 108.2 : null,
    acceptingRequests: acceptingRequests,
  );

  @override
  Future<List<StayFacility>> suggestions(int itineraryId) async =>
      withSuggestion ? [await facility(14)] : [];

  @override
  Future<List<StayInquiry>> inquiries({int? itineraryId, int? beforeId}) async {
    queriedItineraries.add(itineraryId);
    return linkedInquiries;
  }

  @override
  Future<StayInquiry> inquiry(int id) async {
    openedInquiry = id;
    final status = offerStatus;
    return _inquiry(
      id,
      StayInquiryStatus.replied,
      offer: status == null
          ? null
          : StayOffer(
              id: 7,
              serviceName: 'Deluxe',
              bookingId: status == StayOfferStatus.accepted ? 89 : null,
              terms: (
                code: '300000-50000-15-150000',
                securityPerRoom: 300000,
                perHour: 50000,
                graceMinutes: 15,
                cap: 150000,
              ),
              quantity: 2,
              totalPrice: 2400000,
              amountDueOnline: 2400000,
              status: status,
              expiresAt: DateTime.utc(2030, 12, 1),
              fulfilmentLocationLabel: 'Quầy lễ tân tầng 1',
              pickupOrArrivalInstructions: 'Nhận phòng từ 14:00, mang CCCD.',
            ),
    );
  }

  @override
  Future<void> acceptOffer(int offerId, {String? terms}) async {
    expect(terms, '300000-50000-15-150000');
    if (withdrawOnAccept) {
      offerStatus = StayOfferStatus.withdrawn;
      throw const ConflictFailure('Cơ sở đã rút báo giá.');
    }
    acceptedOffers.add(offerId);
    offerStatus = StayOfferStatus.accepted;
  }

  @override
  Future<StayInquiry> submit(StayInquiryDraft draft, String key) {
    lastDraft = draft;
    submissions.add(key);
    return result.future;
  }
}
