import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_page.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_requests_page.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_services_hub_page.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';

void main() {
  for (final (tab, category) in [(1, 'Vehicle'), (2, 'Restaurant')]) {
    testWidgets('loads page two for $category and retries failed pagination', (
      tester,
    ) async {
      final calls = <(String, String?, int)>[];
      final repository = _Repository(
        fetchCatalog: (category, query, page) async {
          calls.add((category, query, page));
          if (page == 2 && calls.length == 2) throw StateError('offline');
          return (
            items: [
              _catalogItem(category, page == 1 ? 1 : 21),
              if (page == 2) _catalogItem(category, 1),
            ],
            totalPages: 2,
          );
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => CommercialBookingCubit(repository),
            child: CommercialServicesHubPage(
              initialTab: tab,
              staysTabBuilder: (_) => const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem thêm dịch vụ'));
      await tester.pumpAndSettle();
      expect(find.text('$category 1'), findsOneWidget);
      await tester.tap(find.text('Không tải được trang tiếp theo · Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('$category 1'), findsOneWidget);
      expect(find.text('$category 21'), findsOneWidget);
      expect(find.text('Xem thêm dịch vụ'), findsNothing);
      expect(calls, [(category, '', 1), (category, '', 2), (category, '', 2)]);
    });
  }

  testWidgets('ignores a pending catalog page when the traveler searches', (
    tester,
  ) async {
    final pending = Completer<CommercialServiceCatalogPage>();
    final repository = _Repository(
      fetchCatalog: (category, query, page) async {
        if (page == 2) return pending.future;
        final isSearch = query == 'search term';
        return (
          items: [_catalogItem(category, isSearch ? 90 : 1)],
          totalPages: isSearch ? 1 : 2,
        );
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => CommercialBookingCubit(repository),
          child: CommercialServicesHubPage(
            staysTabBuilder: (_) => const SizedBox(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem thêm dịch vụ'));
    await tester.enterText(find.byType(TextField), 'search term');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Vehicle 90'), findsOneWidget);
    pending.complete((items: [_catalogItem('Vehicle', 21)], totalPages: 2));
    await tester.pumpAndSettle();

    expect(find.text('Vehicle 90'), findsOneWidget);
    expect(find.text('Vehicle 21'), findsNothing);
    expect(find.text('Xem thêm dịch vụ'), findsNothing);
  });

  testWidgets('cancels a pending request and refreshes the history', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => CommercialBookingCubit(repository),
          child: const CommercialBookingRequestsPage(itineraryId: 11),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy yêu cầu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận hủy'));
    await tester.pumpAndSettle();
    expect(repository.cancelledId, 42);
    expect(repository.historyTripIds, [11, 11]);
    expect(find.textContaining('Đã hủy'), findsWidgets);
    expect(find.text('Hủy yêu cầu'), findsNothing);
  });

  testWidgets('submits only the selected service at a shared POI', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => CommercialBookingCubit(repository),
          child: const CommercialBookingPage(
            poiId: 352,
            itineraryId: 11,
            serviceId: 3,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<CommercialOption>));
    await tester.pumpAndSettle();
    expect(find.text('Private dining'), findsNothing);
    await tester.tap(find.text('Double room').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<CommercialSlot>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('27/11/2026 · 14:00').last);
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Traveler Contact');
    await tester.enterText(fields.at(1), '0901234567');
    await tester.enterText(fields.at(2), 'traveler@example.test');
    final send = find.text('Gửi yêu cầu');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận gửi'));
    await tester.pumpAndSettle();

    expect(repository.request?.serviceId, 3);
    expect(repository.request?.expectedTerms, isNull);
    expect(repository.request?.itineraryId, 11);
    expect(repository.request?.startsAt, DateTime.utc(2026, 11, 27, 7));
    expect(repository.key, isNotEmpty);
    expect(find.text('Yêu cầu SR-42'), findsOneWidget);
    expect(find.text('Chờ nhà cung cấp xác nhận'), findsOneWidget);
  });

  for (final conflict in [false, true]) {
    testWidgets(
      conflict
          ? 'vehicle refreshes options and drops stale terms after conflict'
          : 'vehicle displays late fees before confirming and sends the reviewed terms',
      (tester) async {
        final repository = _Repository(termsConflict: conflict);
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => CommercialBookingCubit(repository),
              child: const CommercialBookingPage(poiId: 352, serviceId: 5),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButton<CommercialOption>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vision').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButton<CommercialSlot>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('27/11/2026 · 14:00').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('miễn 15 phút'), findsOneWidget);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Traveler Contact');
        await tester.enterText(fields.at(1), '0901234567');
        await tester.enterText(fields.at(2), 'traveler@example.test');
        final send = find.text('Gửi yêu cầu');
        await tester.ensureVisible(send);
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('150.000 ₫ mỗi xe'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Xác nhận gửi'));
        await tester.pumpAndSettle();
        expect(repository.request?.expectedTerms, '500000-50000-15-150000');
        if (conflict) {
          expect(find.text('Điều khoản đã đổi'), findsOneWidget);
          expect(find.text('Chọn dịch vụ'), findsOneWidget);
          expect(find.textContaining('miễn 15 phút'), findsNothing);
          await tester.tap(find.byType(DropdownButton<CommercialOption>));
          await tester.pumpAndSettle();
          expect(find.text('Vision mới'), findsWidgets);
        }
      },
    );
  }

  for (final contactOnly in [false, true]) {
    testWidgets(
      contactOnly
          ? 'a service that cannot be paid online yet only shows the contact notice'
          : 'a prepaid service announces the online payment before the request',
      (tester) async {
        final repository = _Repository(prepaid: true, contactOnly: contactOnly);
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => CommercialBookingCubit(repository),
              child: const CommercialBookingPage(poiId: 352, serviceId: 3),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButton<CommercialOption>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Double room').last);
        await tester.pumpAndSettle();

        expect(
          find.text(contactOnly ? contactOnlyNotice : prepaidNotice),
          findsOneWidget,
        );
        expect(
          find.byType(DropdownButton<CommercialSlot>),
          contactOnly ? findsNothing : findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'TM-77 P2-TM77-3: a 404 availability error shows an unavailable notice, '
    'not a generic retry',
    (tester) async {
      final repository = _Repository(
        fetchAvailability: (_) => Future<List<CommercialSlot>>.delayed(
          const Duration(milliseconds: 1),
          () => throw const NotFoundFailure(),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => CommercialBookingCubit(repository),
            child: const CommercialBookingPage(poiId: 352, serviceId: 3),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<CommercialOption>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Double room').last);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(
        find.text('Dịch vụ hiện không khả dụng. Vui lòng chọn dịch vụ khác.'),
        findsOneWidget,
      );
      expect(find.text('Không tải được lịch · Thử lại'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Gửi yêu cầu'), findsNothing);
    },
  );

  testWidgets(
    'a transient availability failure still offers the generic retry',
    (tester) async {
      final repository = _Repository(
        fetchAvailability: (_) => Future<List<CommercialSlot>>.delayed(
          const Duration(milliseconds: 1),
          () => throw const NetworkFailure(),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => CommercialBookingCubit(repository),
            child: const CommercialBookingPage(poiId: 352, serviceId: 3),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<CommercialOption>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Double room').last);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Không tải được lịch · Thử lại'), findsOneWidget);
      expect(
        find.text('Dịch vụ hiện không khả dụng. Vui lòng chọn dịch vụ khác.'),
        findsNothing,
      );
    },
  );
}

CommercialServiceCatalogItem _catalogItem(String category, int id) => (
  id: id,
  category: category,
  name: '$category $id',
  providerName: 'Da Nang Partner',
  priceAmount: 150000,
  priceUnit: category == 'Vehicle' ? 'PerDay' : 'PerPerson',
  refundableDepositAmount: null,
  fulfilmentLocationLabel: 'Đà Nẵng',
  poiId: 352,
  coverImageUrl: null,
);

final class _Repository implements CommercialBookingRepository {
  _Repository({
    this.termsConflict = false,
    this.fetchCatalog,
    this.fetchAvailability,
    this.prepaid = false,
    this.contactOnly = false,
  });

  final bool termsConflict;
  final bool prepaid;
  final bool contactOnly;

  final Future<CommercialServiceCatalogPage> Function(String, String?, int)?
  fetchCatalog;
  final Future<List<CommercialSlot>> Function(int)? fetchAvailability;
  CommercialBookingRequest? request;
  String? key;
  int? cancelledId;
  final historyTripIds = <int?>[];

  @override
  Future<TravelerServiceRequest> requestById(int id) async =>
      (await requests()).single;
  @override
  Future<num> cancel(int id, {required num expectedRefund}) async {
    cancelledId = id;
    return 0;
  }

  @override
  Future<ServiceCheckout> createPayment(int id) => throw UnimplementedError();

  @override
  Future<ServicePaymentOutcome> syncPayment(int id) =>
      throw UnimplementedError();

  @override
  Future<ServicePaymentOutcome> completeMockPayment(int id) =>
      throw UnimplementedError();

  @override
  Future<CommercialServiceCatalogPage> explore({
    required String category,
    String? search,
    int page = 1,
  }) async =>
      await fetchCatalog?.call(category, search, page) ??
      (items: <CommercialServiceCatalogItem>[], totalPages: 0);

  @override
  Future<CommercialServiceDetail> detail(int serviceId) async => (
    id: serviceId,
    providerId: 10,
    category: 'Vehicle',
    name: 'Honda Vision 110cc',
    providerName: 'Da Nang Bikes',
    providerContactEmail: 'bikes@danang.vn',
    providerContactPhone: '0901234567',
    description: 'Xe ga mới, bảo dưỡng định kỳ.',
    priceAmount: 150000,
    currencyCode: 'VND',
    priceUnit: 'PerDay',
    priceIncludesTax: true,
    refundableDepositAmount: 500000,
    capacity: 2,
    attributes: const {'helmetIncluded': true},
    coverImageUrl: null,
    poiId: 352,
    fulfilmentLocationLabel: 'Sân bay Đà Nẵng',
    pickupOrArrivalInstructions: 'Nhận xe tại cổng ga đến quốc nội.',
    cancellationPolicySummary: 'Miễn phí hủy trước 24 giờ.',
    lastUpdatedAtUtc: DateTime.utc(2026, 12, 10),
    prepaid: false,
    contactOnly: false,
  );

  @override
  Future<List<TravelerServiceRequest>> requests({
    int? beforeId,
    int? itineraryId,
  }) async {
    historyTripIds.add(itineraryId);
    return [
      (
        id: 42,
        requestCode: 'SR-42',
        serviceName: 'Double room',
        serviceCategory: 'Restaurant',
        status: cancelledId == null ? 'PendingConfirmation' : 'Cancelled',
        startsAt: DateTime.utc(2026, 11, 27, 7),
        endsAt: null,
        quantity: 1,
        estimatedAmount: 120000,
        rejectionReason: null,
        responseDeadlineUtc: DateTime.utc(2026, 11, 28, 7),
        amountDueOnline: 0,
        amountPaid: 0,
        paymentDeadline: null,
        refundStatus: 'None',
        refundAmount: 0,
        refundReference: null,
        canCancel: cancelledId == null,
        cancelRefundAmount: 0,
        hasServiceUse: false,
        slip: null,
        followup: null,
        cancelledBy: cancelledId == null ? null : 'Traveler',
        cancellationReason: null,
      ),
    ];
  }

  @override
  Future<List<CommercialOption>> options(int poiId) async => [
    (
      id: 3,
      name: 'Double room',
      attributes: const {},
      category: 'Restaurant',
      priceAmount: 120000,
      priceUnit: 'PerPerson',
      refundableDepositAmount: null,
      fulfilmentLocationLabel: 'Đà Nẵng',
      pickupOrArrivalInstructions: null,
      cancellationPolicySummary: null,
      prepaid: prepaid,
      contactOnly: contactOnly,
    ),
    (
      id: 4,
      name: 'Private dining',
      attributes: const {},
      category: 'Restaurant',
      priceAmount: 150000,
      priceUnit: 'PerPerson',
      refundableDepositAmount: null,
      fulfilmentLocationLabel: 'Đà Nẵng',
      pickupOrArrivalInstructions: null,
      cancellationPolicySummary: null,
      prepaid: prepaid,
      contactOnly: contactOnly,
    ),
    (
      id: 5,
      name: request != null && termsConflict ? 'Vision mới' : 'Vision',
      category: 'Vehicle',
      priceAmount: 200000,
      priceUnit: 'PerDay',
      attributes: const {
        'lateFeePerHour': 50000.0,
        'lateGraceMinutes': 15,
        'lateFeeCap': 150000,
      },
      refundableDepositAmount: 500000.0,
      fulfilmentLocationLabel: null,
      pickupOrArrivalInstructions: null,
      cancellationPolicySummary: null,
      prepaid: false,
      contactOnly: false,
    ),
  ];

  @override
  Future<List<CommercialSlot>> availability(int serviceId) async =>
      await fetchAvailability?.call(serviceId) ??
      [(startsAt: DateTime.utc(2026, 11, 27, 7), remainingQuantity: 2)];

  @override
  Future<CommercialBookingReceipt> submit(
    CommercialBookingRequest request,
    String key,
  ) async {
    this.request = request;
    this.key = key;
    if (termsConflict) throw const ConflictFailure('Điều khoản đã đổi');
    return (
      id: 42,
      requestCode: 'SR-42',
      status: 'PendingConfirmation',
      estimatedAmount: 120000,
    );
  }
}
