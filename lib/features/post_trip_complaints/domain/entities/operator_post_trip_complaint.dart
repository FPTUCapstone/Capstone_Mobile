enum OperatorComplaintResponseAction {
  acceptFullRefund('AcceptFullRefund'),
  proposePartialRefund('ProposePartialRefund'),
  reject('Reject');

  const OperatorComplaintResponseAction(this.wireName);

  final String wireName;
}

final class OperatorPostTripComplaintItem {
  const OperatorPostTripComplaintItem({
    required this.complaintId,
    required this.bookingId,
    required this.bookingCode,
    required this.tourTitle,
    required this.status,
    required this.reasonCategory,
    required this.submittedAtUtc,
    required this.responseDeadlineUtc,
    required this.refundableAmount,
    required this.evidenceCount,
  });

  factory OperatorPostTripComplaintItem.fromJson(Map<String, dynamic> json) =>
      OperatorPostTripComplaintItem(
        complaintId: (json['complaintId'] as num).toInt(),
        bookingId: (json['bookingId'] as num).toInt(),
        bookingCode: (json['bookingCode'] as String?) ?? '',
        tourTitle: (json['tourTitle'] as String?) ?? '',
        status: (json['status'] as String?) ?? '',
        reasonCategory: (json['reasonCategory'] as String?) ?? '',
        submittedAtUtc:
            DateTime.tryParse((json['submittedAtUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
        responseDeadlineUtc:
            DateTime.tryParse((json['responseDeadlineUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
        refundableAmount: (json['refundableAmount'] as num?) ?? 0,
        evidenceCount: (json['evidenceCount'] as num?)?.toInt() ?? 0,
      );

  final int complaintId;
  final int bookingId;
  final String bookingCode;
  final String tourTitle;
  final String status;
  final String reasonCategory;
  final DateTime submittedAtUtc;
  final DateTime responseDeadlineUtc;
  final num refundableAmount;
  final int evidenceCount;
}

final class OperatorComplaintEvidence {
  const OperatorComplaintEvidence({
    required this.evidenceId,
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    this.temporaryDownloadUrl,
  });

  factory OperatorComplaintEvidence.fromJson(Map<String, dynamic> json) =>
      OperatorComplaintEvidence(
        evidenceId: (json['evidenceId'] as num).toInt(),
        fileName: (json['fileName'] as String?) ?? '',
        contentType: (json['contentType'] as String?) ?? '',
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        temporaryDownloadUrl: json['temporaryDownloadUrl'] as String?,
      );

  final int evidenceId;
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final String? temporaryDownloadUrl;
}

final class OperatorPostTripComplaintDetail {
  const OperatorPostTripComplaintDetail({
    required this.complaintId,
    required this.bookingId,
    required this.bookingCode,
    required this.tourTitle,
    required this.status,
    required this.reasonCategory,
    required this.reasonDetail,
    required this.submittedAtUtc,
    required this.responseDeadlineUtc,
    required this.refundableAmount,
    required this.availableActions,
    required this.evidence,
    this.proposedRefundAmount,
    this.partialRefundProposalReason,
    this.rejectionReason,
    this.refundId,
  });

  factory OperatorPostTripComplaintDetail.fromJson(Map<String, dynamic> json) =>
      OperatorPostTripComplaintDetail(
        complaintId: (json['complaintId'] as num).toInt(),
        bookingId: (json['bookingId'] as num).toInt(),
        bookingCode: (json['bookingCode'] as String?) ?? '',
        tourTitle: (json['tourTitle'] as String?) ?? '',
        status: (json['status'] as String?) ?? '',
        reasonCategory: (json['reasonCategory'] as String?) ?? '',
        reasonDetail: (json['reasonDetail'] as String?) ?? '',
        submittedAtUtc:
            DateTime.tryParse((json['submittedAtUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
        responseDeadlineUtc:
            DateTime.tryParse((json['responseDeadlineUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
        refundableAmount: (json['refundableAmount'] as num?) ?? 0,
        availableActions:
            (json['availableActions'] as List<dynamic>? ?? const <dynamic>[])
                .map((e) => e.toString())
                .toList(growable: false),
        evidence:
            (json['evidence'] as List<dynamic>? ?? const <dynamic>[])
                .cast<Map<String, dynamic>>()
                .map(OperatorComplaintEvidence.fromJson)
                .toList(growable: false),
        proposedRefundAmount: json['proposedRefundAmount'] as num?,
        partialRefundProposalReason:
            json['partialRefundProposalReason'] as String?,
        rejectionReason: json['rejectionReason'] as String?,
        refundId: (json['refundId'] as num?)?.toInt(),
      );

  final int complaintId;
  final int bookingId;
  final String bookingCode;
  final String tourTitle;
  final String status;
  final String reasonCategory;
  final String reasonDetail;
  final DateTime submittedAtUtc;
  final DateTime responseDeadlineUtc;
  final num refundableAmount;
  final List<String> availableActions;
  final List<OperatorComplaintEvidence> evidence;
  final num? proposedRefundAmount;
  final String? partialRefundProposalReason;
  final String? rejectionReason;
  final int? refundId;

  bool canPerform(OperatorComplaintResponseAction action) =>
      availableActions.contains(action.wireName);
}

final class RespondToPostTripComplaintResult {
  const RespondToPostTripComplaintResult({
    required this.complaintId,
    required this.status,
    required this.refundableAmount,
    this.proposedRefundAmount,
    this.refundId,
    required this.isReplay,
  });

  factory RespondToPostTripComplaintResult.fromJson(
    Map<String, dynamic> json,
  ) => RespondToPostTripComplaintResult(
    complaintId: (json['complaintId'] as num).toInt(),
    status: (json['status'] as String?) ?? '',
    refundableAmount: (json['refundableAmount'] as num?) ?? 0,
    proposedRefundAmount: json['proposedRefundAmount'] as num?,
    refundId: (json['refundId'] as num?)?.toInt(),
    isReplay: (json['isReplay'] as bool?) ?? false,
  );

  final int complaintId;
  final String status;
  final num refundableAmount;
  final num? proposedRefundAmount;
  final int? refundId;
  final bool isReplay;
}
