import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_requests_page.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';

void main() {
  late _Repository repository;
  late List<Uri> opened;

  setUp(() {
    repository = _Repository(_request());
    opened = [];
  });

  Future<void> pump(WidgetTester tester, {bool opens = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => CommercialBookingCubit(repository),
          child: CommercialBookingRequestsPage(
            openCheckout: (url) async {
              opened.add(url);
              return opens;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void resume(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('pays at payOS and confirms only after the app comes back', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('CHỜ THANH TOÁN'), findsOneWidget);
    expect(
      find.text('Cần thanh toán 300.000 ₫ trước 11/12/2026 17:00 để giữ chỗ.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Thanh toán ngay'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://pay.payos.vn/web/abc')]);
    expect(repository.synced, isEmpty);

    repository.current = _request(
      status: 'Confirmed',
      amountPaid: 300000,
      canCancel: true,
    );
    resume(tester);
    await tester.pumpAndSettle();
    expect(repository.synced, [42]);
    expect(find.textContaining('Thanh toán thành công'), findsOneWidget);
    expect(find.text('Thanh toán ngay'), findsNothing);
    expect(find.text('Đã thanh toán 300.000 ₫ qua payOS.'), findsOneWidget);

    resume(tester);
    await tester.pumpAndSettle();
    expect(repository.synced, [42]);
  });

  testWidgets('does not claim a payment that payOS has not confirmed', (
    tester,
  ) async {
    repository.outcome = ServicePaymentOutcome.unpaid;
    await pump(tester);
    await tester.tap(find.text('Kiểm tra thanh toán'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Chưa nhận được xác nhận thanh toán'),
      findsOneWidget,
    );
    expect(find.text('Thanh toán ngay'), findsOneWidget);
  });

  testWidgets('says so when the payment page cannot be opened', (tester) async {
    await pump(tester, opens: false);
    await tester.tap(find.text('Thanh toán ngay'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Không thể mở trang thanh toán'),
      findsOneWidget,
    );
    resume(tester);
    await tester.pumpAndSettle();
    expect(repository.synced, isEmpty);
  });

  testWidgets('shows why a link was refused and reloads the request', (
    tester,
  ) async {
    await pump(tester);
    repository
      ..refusal = const ConflictFailure('Đã quá hạn thanh toán.')
      ..current = _request(status: 'PaymentExpired', canCancel: false);
    await tester.tap(find.text('Thanh toán ngay'));
    await tester.pumpAndSettle();
    expect(find.text('Đã quá hạn thanh toán.'), findsOneWidget);
    expect(find.text('HẾT HẠN THANH TOÁN'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets('quotes the refund before cancelling a paid booking', (
    tester,
  ) async {
    repository.current = _request(
      status: 'Confirmed',
      amountPaid: 300000,
      cancelRefundAmount: 150000,
      canCancel: true,
    );
    await pump(tester);
    await tester.tap(find.text('Hủy yêu cầu'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Hủy lúc này bạn được hoàn 150.000 ₫.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Xác nhận hủy'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Nhà cung cấp sẽ hoàn 150.000 ₫ cho bạn'),
      findsOneWidget,
    );
  });

  testWidgets('fits a narrow phone with the larger system font', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester);
    expect(tester.takeException(), isNull);
  });

  test('formats the decimal amounts the API sends', () {
    expect(formatServiceVnd(1200000.0), '1.200.000 ₫');
    expect(formatServiceVnd(0), '0 ₫');
  });
}

TravelerServiceRequest _request({
  String status = 'AwaitingPayment',
  num amountPaid = 0,
  num cancelRefundAmount = 0,
  bool canCancel = true,
}) => (
  id: 42,
  requestCode: 'SR-42',
  serviceName: 'Honda Vision',
  serviceCategory: 'Vehicle',
  status: status,
  startsAt: DateTime.utc(2026, 12, 20, 1),
  endsAt: null,
  quantity: 1,
  estimatedAmount: 300000,
  rejectionReason: null,
  responseDeadlineUtc: null,
  amountDueOnline: 300000,
  amountPaid: amountPaid,
  paymentDeadline: DateTime.utc(2026, 12, 11, 10),
  refundStatus: 'None',
  refundAmount: 0,
  refundReference: null,
  canCancel: canCancel,
  cancelRefundAmount: cancelRefundAmount,
  cancelledBy: null,
  cancellationReason: null,
);

final class _Repository implements CommercialBookingRepository {
  _Repository(this.current);

  TravelerServiceRequest current;
  ServicePaymentOutcome outcome = ServicePaymentOutcome.paid;
  Failure? refusal;
  final synced = <int>[];

  @override
  Future<List<TravelerServiceRequest>> requests({
    int? beforeId,
    int? itineraryId,
  }) async => [current];

  @override
  Future<ServiceCheckout> createPayment(int id) async {
    if (refusal case final failure?) throw failure;
    return (url: Uri.parse('https://pay.payos.vn/web/abc'), isMock: false);
  }

  @override
  Future<ServicePaymentOutcome> syncPayment(int id) async {
    synced.add(id);
    return outcome;
  }

  @override
  Future<num> cancel(int id) async => current.cancelRefundAmount;

  @override
  Never noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call to ${invocation.memberName}');
}
