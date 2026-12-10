final class OperatorRefundListItem {
  const OperatorRefundListItem({
    required this.refundId,
    required this.bookingId,
    required this.bookingCode,
    required this.amount,
    required this.status,
    this.operatorReturnShare,
    this.returnDeadlineAtUtc,
    required this.requestedAtUtc,
  });

  factory OperatorRefundListItem.fromJson(Map<String, dynamic> json) =>
      OperatorRefundListItem(
        refundId: (json['refundId'] as num).toInt(),
        bookingId: (json['bookingId'] as num).toInt(),
        bookingCode: (json['bookingCode'] as String?) ?? '',
        amount: (json['amount'] as num?) ?? 0,
        status: (json['status'] as String?) ?? '',
        operatorReturnShare: json['operatorReturnShare'] as num?,
        returnDeadlineAtUtc: json['returnDeadlineAtUtc'] is String
            ? DateTime.tryParse(json['returnDeadlineAtUtc'] as String)
            : null,
        requestedAtUtc:
            DateTime.tryParse((json['requestedAtUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
      );

  final int refundId;
  final int bookingId;
  final String bookingCode;
  final num amount;
  final String status;
  final num? operatorReturnShare;
  final DateTime? returnDeadlineAtUtc;
  final DateTime requestedAtUtc;

  bool get canConfirm => status == 'PendingOperatorConfirmation';
  bool get canReportReturn => status == 'AwaitingPartnerReturn';
}

final class OperatorRefundDetail {
  const OperatorRefundDetail({
    required this.refundId,
    required this.bookingId,
    required this.bookingCode,
    required this.tourName,
    required this.departureDate,
    required this.paidAmount,
    required this.referenceCode,
    required this.refundAmount,
    required this.status,
    required this.operatorReturnShare,
    this.operatorConfirmedAtUtc,
    this.returnDeadlineAtUtc,
    this.returnReference,
    this.returnReportedAtUtc,
    this.returnReceivedAtUtc,
    required this.requestedAtUtc,
  });

  factory OperatorRefundDetail.fromJson(Map<String, dynamic> json) =>
      OperatorRefundDetail(
        refundId: (json['refundId'] as num).toInt(),
        bookingId: (json['bookingId'] as num).toInt(),
        bookingCode: (json['bookingCode'] as String?) ?? '',
        tourName: (json['tourName'] as String?) ?? '',
        departureDate: (json['departureDate'] as String?) ?? '',
        paidAmount: (json['paidAmount'] as num?) ?? 0,
        referenceCode: (json['referenceCode'] as String?) ?? '',
        refundAmount: (json['refundAmount'] as num?) ?? 0,
        status: (json['status'] as String?) ?? '',
        operatorReturnShare: (json['operatorReturnShare'] as num?) ?? 0,
        operatorConfirmedAtUtc: json['operatorConfirmedAtUtc'] is String
            ? DateTime.tryParse(json['operatorConfirmedAtUtc'] as String)
            : null,
        returnDeadlineAtUtc: json['returnDeadlineAtUtc'] is String
            ? DateTime.tryParse(json['returnDeadlineAtUtc'] as String)
            : null,
        returnReference: json['returnReference'] as String?,
        returnReportedAtUtc: json['returnReportedAtUtc'] is String
            ? DateTime.tryParse(json['returnReportedAtUtc'] as String)
            : null,
        returnReceivedAtUtc: json['returnReceivedAtUtc'] is String
            ? DateTime.tryParse(json['returnReceivedAtUtc'] as String)
            : null,
        requestedAtUtc:
            DateTime.tryParse((json['requestedAtUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
      );

  final int refundId;
  final int bookingId;
  final String bookingCode;
  final String tourName;
  final String departureDate;
  final num paidAmount;
  final String referenceCode;
  final num refundAmount;
  final String status;
  final num operatorReturnShare;
  final DateTime? operatorConfirmedAtUtc;
  final DateTime? returnDeadlineAtUtc;
  final String? returnReference;
  final DateTime? returnReportedAtUtc;
  final DateTime? returnReceivedAtUtc;
  final DateTime requestedAtUtc;

  bool get canConfirm => status == 'PendingOperatorConfirmation';
  bool get canReportReturn => status == 'AwaitingPartnerReturn';
}

final class ConfirmBookingRefundResult {
  const ConfirmBookingRefundResult({
    required this.refundId,
    required this.status,
    required this.operatorReturnShare,
    this.returnDeadlineAtUtc,
  });

  factory ConfirmBookingRefundResult.fromJson(Map<String, dynamic> json) =>
      ConfirmBookingRefundResult(
        refundId: (json['refundId'] as num).toInt(),
        status: (json['status'] as String?) ?? '',
        operatorReturnShare: (json['operatorReturnShare'] as num?) ?? 0,
        returnDeadlineAtUtc: json['returnDeadlineAtUtc'] is String
            ? DateTime.tryParse(json['returnDeadlineAtUtc'] as String)
            : null,
      );

  final int refundId;
  final String status;
  final num operatorReturnShare;
  final DateTime? returnDeadlineAtUtc;
}

final class ReportBookingRefundReturnResult {
  const ReportBookingRefundReturnResult({
    required this.refundId,
    required this.status,
    required this.returnReference,
    required this.returnReportedAtUtc,
  });

  factory ReportBookingRefundReturnResult.fromJson(Map<String, dynamic> json) =>
      ReportBookingRefundReturnResult(
        refundId: (json['refundId'] as num).toInt(),
        status: (json['status'] as String?) ?? '',
        returnReference: (json['returnReference'] as String?) ?? '',
        returnReportedAtUtc:
            DateTime.tryParse((json['returnReportedAtUtc'] as String?) ?? '') ??
            DateTime.now().toUtc(),
      );

  final int refundId;
  final String status;
  final String returnReference;
  final DateTime returnReportedAtUtc;
}
