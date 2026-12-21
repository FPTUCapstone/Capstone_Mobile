import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_service_detail_page.dart';

void main() {
  testWidgets(
    'UC-30 renders all disclosure fields on CommercialServiceDetailPage',
    (tester) async {
      final cubit = CommercialBookingCubit(_FakeRepo());
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: cubit,
            child: const CommercialServiceDetailPage(
              serviceId: 77,
              itineraryId: 12,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Honda Vision 110cc'), findsWidgets);
      expect(find.text('Da Nang Bikes'), findsOneWidget);
      expect(find.textContaining('150000 VND'), findsOneWidget);
      expect(find.text('Giá đã bao gồm thuế'), findsOneWidget);
      expect(find.textContaining('Cọc hoàn lại: 500000 VND'), findsOneWidget);
      expect(find.textContaining('miễn 15 phút'), findsOneWidget);
      expect(find.textContaining('50.000 ₫'), findsOneWidget);
      expect(find.textContaining('lateFeePerHour'), findsNothing);
      expect(
        find.textContaining('Xe ga mới, bảo dưỡng định kỳ.'),
        findsOneWidget,
      );
      expect(find.textContaining('Sân bay Đà Nẵng'), findsOneWidget);
      expect(find.textContaining('Miễn phí hủy trước 24 giờ.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Tiếp tục thuê xe'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Tiếp tục thuê xe'), findsOneWidget);
    },
  );
}

final class _FakeRepo implements CommercialBookingRepository {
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
    attributes: const {
      'helmetIncluded': '2 mũ bảo hiểm',
      'lateFeePerHour': 50000,
      'lateGraceMinutes': 15,
    },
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
  Future<CommercialServiceCatalogPage> explore({
    required String category,
    String? search,
    int page = 1,
  }) async => (items: <CommercialServiceCatalogItem>[], totalPages: 0);

  @override
  Future<List<CommercialOption>> options(int poiId) async => const [];

  @override
  Future<List<CommercialSlot>> availability(int serviceId) async => const [];

  @override
  Future<CommercialBookingReceipt> submit(
    CommercialBookingRequest request,
    String key,
  ) => throw UnimplementedError();

  @override
  Future<List<TravelerServiceRequest>> requests({
    int? beforeId,
    int? itineraryId,
  }) async => const [];

  @override
  Future<TravelerServiceRequest> requestById(int id) =>
      throw UnimplementedError();
  @override
  Future<num> cancel(int id, {required num expectedRefund}) async => 0;

  @override
  Future<ServiceCheckout> createPayment(int id) => throw UnimplementedError();

  @override
  Future<ServicePaymentOutcome> syncPayment(int id) =>
      throw UnimplementedError();

  @override
  Future<ServicePaymentOutcome> completeMockPayment(int id) =>
      throw UnimplementedError();
}
