import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_page.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_requests_page.dart';

void main() {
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
    expect(repository.request?.itineraryId, 11);
    expect(repository.request?.startsAt, DateTime.utc(2026, 11, 27, 7));
    expect(repository.key, isNotEmpty);
    expect(find.text('Yêu cầu SR-42'), findsOneWidget);
    expect(find.text('Chờ nhà cung cấp xác nhận'), findsOneWidget);
  });
}

final class _Repository implements CommercialBookingRepository {
  CommercialBookingRequest? request;
  String? key;
  int? cancelledId;
  final historyTripIds = <int?>[];

  @override
  Future<void> cancel(int id) async => cancelledId = id;

  @override
  Future<List<CommercialServiceCatalogItem>> explore({
    required String category,
    String? search,
    int page = 1,
  }) async => [
    (
      id: 3,
      category: category,
      name: category == 'Vehicle' ? 'Honda Vision' : 'Seafront Bistro',
      providerName: 'Da Nang Partner',
      priceAmount: 150000,
      priceUnit: category == 'Vehicle' ? 'PerDay' : 'PerPerson',
      refundableDepositAmount: category == 'Vehicle' ? 500000 : null,
      fulfilmentLocationLabel: 'Đà Nẵng',
      poiId: 352,
      coverImageUrl: null,
    ),
  ];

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
      ),
    ];
  }

  @override
  Future<List<CommercialOption>> options(int poiId) async => [
    (
      id: 3,
      name: 'Double room',
      category: 'Restaurant',
      priceAmount: 120000,
      priceUnit: 'PerPerson',
      refundableDepositAmount: null,
      fulfilmentLocationLabel: 'Đà Nẵng',
      pickupOrArrivalInstructions: null,
      cancellationPolicySummary: null,
    ),
    (
      id: 4,
      name: 'Private dining',
      category: 'Restaurant',
      priceAmount: 150000,
      priceUnit: 'PerPerson',
      refundableDepositAmount: null,
      fulfilmentLocationLabel: 'Đà Nẵng',
      pickupOrArrivalInstructions: null,
      cancellationPolicySummary: null,
    ),
  ];

  @override
  Future<List<CommercialSlot>> availability(int serviceId) async => [
    (startsAt: DateTime.utc(2026, 11, 27, 7), remainingQuantity: 2),
  ];

  @override
  Future<CommercialBookingReceipt> submit(
    CommercialBookingRequest request,
    String key,
  ) async {
    this.request = request;
    this.key = key;
    return (
      requestCode: 'SR-42',
      status: 'PendingConfirmation',
      estimatedAmount: 120000,
    );
  }
}
