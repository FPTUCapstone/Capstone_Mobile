import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/post_trip_complaint.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/selected_evidence.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/repositories/post_trip_complaint_repository.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/usecases/post_trip_complaint_use_cases.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/post_trip_complaint_cubit.dart';

void main() {
  test(
    'uses a new amendment idempotency key when selected evidence changes',
    () async {
      final repository = _Repository();
      final cubit = PostTripComplaintCubit(
        bookingId: 7,
        getContext: GetPostTripComplaintContext(repository),
        submit: SubmitPostTripComplaint(repository),
        amend: AmendPostTripComplaintEvidence(repository),
        download: DownloadPostTripComplaintEvidence(repository),
      );
      await cubit.load();

      final first = _evidence('one.png', [1]);
      final second = _evidence('two.png', [2]);
      await cubit.amend([first]);
      await cubit.amend([second]);
      await cubit.amend([second]);

      expect(repository.amendmentKeys, hasLength(3));
      expect(repository.amendmentKeys[0], isNot(repository.amendmentKeys[1]));
      expect(repository.amendmentKeys[1], repository.amendmentKeys[2]);
      await cubit.close();
    },
  );

  test('escalates a rejected complaint with a non-empty reason', () async {
    final repository = _Repository(
      status: 'Rejected',
      canEscalateToStaff: true,
      rejectionReason: 'Khong du can cu',
    );
    final cubit = PostTripComplaintCubit(
      bookingId: 7,
      getContext: GetPostTripComplaintContext(repository),
      submit: SubmitPostTripComplaint(repository),
      amend: AmendPostTripComplaintEvidence(repository),
      download: DownloadPostTripComplaintEvidence(repository),
      escalate: EscalateRejectedComplaint(repository),
    );
    await cubit.load();

    await cubit.escalate('   ');
    expect(repository.escalations, isEmpty);

    await cubit.escalate('Co bang chung moi');
    expect(repository.escalations, ['Co bang chung moi']);
    expect(cubit.state.context?.complaint?.status, 'AwaitingStaffReview');
    await cubit.close();
  });
}

SelectedEvidence _evidence(String name, List<int> bytes) => SelectedEvidence(
  name: name,
  sizeBytes: bytes.length,
  contentType: 'image/png',
  bytes: Uint8List.fromList(bytes),
);

final class _Repository implements PostTripComplaintRepository {
  _Repository({
    this.status = 'AwaitingOperatorResponse',
    this.canEscalateToStaff = false,
    this.rejectionReason,
  });
  String status;
  bool canEscalateToStaff;
  final String? rejectionReason;
  final amendmentKeys = <String>[];
  final escalations = <String>[];

  @override
  Future<PostTripComplaintContext> getContext(int bookingId) async =>
      PostTripComplaintContext(
        bookingId: bookingId,
        bookingCode: 'BK-7',
        tourTitle: 'Tour',
        endAtUtc: DateTime.utc(2026, 11, 1),
        submissionDeadlineUtc: DateTime.utc(2026, 11, 4),
        canSubmit: false,
        canAmendEvidence: true,
        complaint: ExistingPostTripComplaint(
          id: 1,
          status: status,
          reasonCategory: PostTripComplaintReasonCategory.other,
          reasonDetail: 'Detail',
          submittedAtUtc: DateTime.utc(2026, 11, 1),
          responseDeadlineUtc: DateTime.utc(2026, 11, 8),
          evidence: const [],
          canEscalateToStaff: canEscalateToStaff,
          rejectionReason: rejectionReason,
        ),
      );

  @override
  Future<PostTripComplaintEvidenceAmendment> amendEvidence({
    required int bookingId,
    required String idempotencyKey,
    required List<SelectedEvidence> evidence,
  }) async {
    amendmentKeys.add(idempotencyKey);
    throw const ServerFailure();
  }

  @override
  Future<PostTripComplaintSubmission> submit({
    required int bookingId,
    required String idempotencyKey,
    required PostTripComplaintReasonCategory category,
    required String detail,
    required List<SelectedEvidence> evidence,
  }) => throw UnimplementedError();
  @override
  Future<List<MyPostTripComplaint>> listMine() => throw UnimplementedError();
  @override
  Future<ComplaintEvidenceDownload> downloadEvidence({
    required int bookingId,
    required int evidenceId,
  }) => throw UnimplementedError();
  @override
  Future<void> escalate({
    required int complaintId,
    required String reason,
  }) async {
    escalations.add(reason);
    status = 'AwaitingStaffReview';
    canEscalateToStaff = false;
  }
}
