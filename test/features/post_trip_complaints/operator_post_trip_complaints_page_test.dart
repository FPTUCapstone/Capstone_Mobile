import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/data/datasources/operator_post_trip_complaint_remote_data_source.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/operator_post_trip_complaint.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/operator_post_trip_complaints_cubit.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/pages/operator_post_trip_complaints_page.dart';

void main() {
  testWidgets(
    'UC-69 Tour Operator reviews post-trip complaint and responds with AcceptFullRefund',
    (tester) async {
      final fake = _FakeOperatorComplaintRemote();
      final cubit = OperatorPostTripComplaintsCubit(
        fake,
        uuidGenerator: () => '11111111-1111-4111-8111-111111111111',
      );
      addTearDown(cubit.close);
      await cubit.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: cubit,
            child: const OperatorPostTripComplaintsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BK-2026-0888'), findsOneWidget);
      await tester.tap(find.text('Xem & Phản hồi'));
      await tester.pumpAndSettle();

      expect(find.text('Chấp nhận hoàn 100%'), findsOneWidget);
      expect(find.text('Đề xuất hoàn một phần'), findsOneWidget);
      expect(find.text('Từ chối khiếu nại'), findsOneWidget);

      await tester.tap(find.text('Chấp nhận hoàn 100%'));
      await tester.pumpAndSettle();

      expect(fake.lastAction, OperatorComplaintResponseAction.acceptFullRefund);
      expect(fake.lastIdempotencyKey, '11111111-1111-4111-8111-111111111111');
      expect(find.textContaining('AcceptedFullRefund'), findsWidgets);
    },
  );
}

final class _FakeOperatorComplaintRemote
    implements OperatorPostTripComplaintRemoteDataSource {
  String _status = 'PendingOperatorResponse';
  OperatorComplaintResponseAction? lastAction;
  String? lastIdempotencyKey;

  @override
  Future<List<OperatorPostTripComplaintItem>> listComplaints({
    String? status,
    int page = 1,
    int pageSize = 20,
  }) async => [
    OperatorPostTripComplaintItem(
      complaintId: 701,
      bookingId: 888,
      bookingCode: 'BK-2026-0888',
      tourTitle: 'Phú Quốc 3N2Đ',
      status: _status,
      reasonCategory: 'ServiceQuality',
      submittedAtUtc: DateTime.utc(2026, 12, 9),
      responseDeadlineUtc: DateTime.utc(2026, 12, 12),
      refundableAmount: 2500000,
      evidenceCount: 2,
    ),
  ];

  @override
  Future<OperatorPostTripComplaintDetail> getDetail(int complaintId) async =>
      OperatorPostTripComplaintDetail(
        complaintId: complaintId,
        bookingId: 888,
        bookingCode: 'BK-2026-0888',
        tourTitle: 'Phú Quốc 3N2Đ',
        status: _status,
        reasonCategory: 'ServiceQuality',
        reasonDetail: 'Xe đón trễ 2 tiếng so với lịch trình.',
        submittedAtUtc: DateTime.utc(2026, 12, 9),
        responseDeadlineUtc: DateTime.utc(2026, 12, 12),
        refundableAmount: 2500000,
        availableActions: const [
          'AcceptFullRefund',
          'ProposePartialRefund',
          'Reject',
        ],
        evidence: const [
          OperatorComplaintEvidence(
            evidenceId: 1,
            fileName: 'receipt.jpg',
            contentType: 'image/jpeg',
            sizeBytes: 20480,
          ),
        ],
      );

  @override
  Future<RespondToPostTripComplaintResult> respond({
    required int complaintId,
    required String idempotencyKey,
    required OperatorComplaintResponseAction action,
    num? proposedRefundAmount,
    String? proposalReason,
    String? rejectionReason,
  }) async {
    lastAction = action;
    lastIdempotencyKey = idempotencyKey;
    _status = 'AcceptedFullRefund';
    return RespondToPostTripComplaintResult(
      complaintId: complaintId,
      status: _status,
      refundableAmount: 2500000,
      refundId: 9001,
      isReplay: false,
    );
  }
}
