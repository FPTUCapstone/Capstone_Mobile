import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/booking_refund/data/datasources/operator_refund_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_refund/domain/entities/operator_refund.dart';
import 'package:trip_mate_mobile/features/booking_refund/presentation/cubit/operator_refunds_cubit.dart';
import 'package:trip_mate_mobile/features/booking_refund/presentation/pages/operator_refunds_page.dart';

void main() {
  testWidgets(
    'UC-42 Tour Operator confirms booking refund and reports return',
    (tester) async {
      final fake = _FakeOperatorRefundRemoteDataSource();
      final cubit = OperatorRefundsCubit(fake);
      addTearDown(cubit.close);
      await cubit.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: cubit,
            child: const OperatorRefundsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BK-2026-0099'), findsOneWidget);
      expect(find.text('Xác nhận hoàn tiền'), findsWidgets);

      await tester.tap(find.widgetWithText(FilledButton, 'Xác nhận hoàn tiền'));
      await tester.pumpAndSettle();

      expect(fake.confirmedIds, [501]);
      expect(find.textContaining('AwaitingPartnerReturn'), findsWidgets);
      expect(find.text('Báo đã chuyển hoàn'), findsOneWidget);

      await tester.tap(find.text('Báo đã chuyển hoàn'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'VCB-20261210-777');
      await tester.tap(find.text('Gửi xác nhận'));
      await tester.pumpAndSettle();

      expect(fake.reportedReturns[501], 'VCB-20261210-777');
      expect(find.textContaining('VCB-20261210-777'), findsWidgets);
    },
  );
}

final class _FakeOperatorRefundRemoteDataSource
    implements OperatorRefundRemoteDataSource {
  String _status = 'PendingOperatorConfirmation';
  String? _returnRef;
  final confirmedIds = <int>[];
  final reportedReturns = <int, String>{};

  @override
  Future<List<OperatorRefundListItem>> listRefunds({
    String? status,
    int pageNumber = 1,
    int pageSize = 20,
  }) async => [
    OperatorRefundListItem(
      refundId: 501,
      bookingId: 99,
      bookingCode: 'BK-2026-0099',
      amount: 1200000,
      status: _status,
      operatorReturnShare: 720000,
      returnDeadlineAtUtc: DateTime.utc(2026, 12, 15),
      requestedAtUtc: DateTime.utc(2026, 12, 10),
    ),
  ];

  @override
  Future<OperatorRefundDetail> getRefundDetail(int refundId) async =>
      OperatorRefundDetail(
        refundId: refundId,
        bookingId: 99,
        bookingCode: 'BK-2026-0099',
        tourName: 'Hội An 2N1Đ',
        departureDate: '2026-12-20',
        paidAmount: 1500000,
        referenceCode: 'TM-REFUND-501',
        refundAmount: 1200000,
        status: _status,
        operatorReturnShare: 720000,
        returnReference: _returnRef,
        requestedAtUtc: DateTime.utc(2026, 12, 10),
      );

  @override
  Future<ConfirmBookingRefundResult> confirmRefund(int refundId) async {
    confirmedIds.add(refundId);
    _status = 'AwaitingPartnerReturn';
    return ConfirmBookingRefundResult(
      refundId: refundId,
      status: _status,
      operatorReturnShare: 720000,
      returnDeadlineAtUtc: DateTime.utc(2026, 12, 15),
    );
  }

  @override
  Future<ReportBookingRefundReturnResult> reportReturn(
    int refundId, {
    required String returnReference,
  }) async {
    reportedReturns[refundId] = returnReference;
    _returnRef = returnReference;
    _status = 'PartnerReturnReported';
    return ReportBookingRefundReturnResult(
      refundId: refundId,
      status: _status,
      returnReference: returnReference,
      returnReportedAtUtc: DateTime.utc(2026, 12, 10, 12),
    );
  }
}
