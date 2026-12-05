import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/domain/entities/partial_refund_proposal.dart';

abstract interface class PartialRefundProposalRemoteDataSource {
  Future<PartialRefundProposal> getProposal(int complaintId);

  Future<PartialRefundResponseResult> respond(
    int complaintId,
    PartialRefundDecision decision, {
    String? reason,
    int? requestedAmount,
  });
}

/// UC-75 Backend contract (`TravelerComplaintsController`).
final class DioPartialRefundProposalRemoteDataSource
    implements PartialRefundProposalRemoteDataSource {
  DioPartialRefundProposalRemoteDataSource(DioClient client)
    : _dio = client.dio;
  final Dio _dio;

  @override
  Future<PartialRefundProposal> getProposal(int complaintId) async {
    final response = await _dio.get<Map<String, dynamic>>(_path(complaintId));
    final raw = _body(response.data);
    final id = _int(raw['complaintId']);
    final bookingId = _int(raw['bookingId']);
    final bookingCode = raw['bookingCode']?.toString().trim();
    final amount = _int(raw['proposedAmount']);
    final deadline = _date(raw['responseDeadlineUtc']);
    final status = PartialRefundProposalStatus.tryFromWire(
      raw['status']?.toString(),
    );
    final canRespond = raw['canRespond'];
    final round = raw.containsKey('round') && raw['round'] != null
        ? _int(raw['round'])
        : 1;
    final canCounterOffer =
        raw.containsKey('canCounterOffer') && raw['canCounterOffer'] != null
        ? raw['canCounterOffer']
        : false;
    final canDeclineFinally =
        raw.containsKey('canDeclineFinally') && raw['canDeclineFinally'] != null
        ? raw['canDeclineFinally']
        : false;
    final refundableAmount =
        raw.containsKey('refundableAmount') && raw['refundableAmount'] != null
        ? _int(raw['refundableAmount'])
        : 0;
    final rawReason = raw['proposalReason']?.toString().trim();
    final proposalReason = rawReason == null || rawReason.isEmpty
        ? null
        : rawReason;

    if (id == null ||
        bookingId == null ||
        bookingCode == null ||
        bookingCode.isEmpty ||
        amount == null ||
        amount < 0 ||
        deadline == null ||
        status == null ||
        canRespond is! bool ||
        round == null ||
        round < 1 ||
        canCounterOffer is! bool ||
        canDeclineFinally is! bool ||
        refundableAmount == null ||
        refundableAmount < 0) {
      throw const FormatException('The partial refund proposal is invalid.');
    }
    return PartialRefundProposal(
      complaintId: id,
      bookingId: bookingId,
      bookingCode: bookingCode,
      proposedAmount: amount,
      responseDeadlineUtc: deadline,
      status: status,
      canRespond: canRespond,
      proposalReason: proposalReason,
      round: round,
      canCounterOffer: canCounterOffer,
      canDeclineFinally: canDeclineFinally,
      refundableAmount: refundableAmount,
    );
  }

  @override
  Future<PartialRefundResponseResult> respond(
    int complaintId,
    PartialRefundDecision decision, {
    String? reason,
    int? requestedAmount,
  }) async {
    final trimmedReason = reason?.trim();
    final payload = <String, Object?>{
      'decision': decision.wireValue,
      if (trimmedReason != null && trimmedReason.isNotEmpty)
        'reason': trimmedReason,
      'requestedAmount': ?requestedAmount,
    };
    final response = await _dio.post<Map<String, dynamic>>(
      '${_path(complaintId)}/response',
      data: payload,
    );
    final raw = _body(response.data);
    final id = _int(raw['complaintId']);
    final status = PartialRefundProposalStatus.tryFromWire(
      raw['status']?.toString(),
    );
    final respondedAt = _date(raw['respondedAtUtc']);
    if (id == null || status == null || respondedAt == null) {
      throw const FormatException('The partial refund response is invalid.');
    }
    return PartialRefundResponseResult(
      complaintId: id,
      status: status,
      approvedAmount: _int(raw['approvedAmount']),
      counterOfferAmount: _int(raw['counterOfferAmount']),
      respondedAtUtc: respondedAt,
    );
  }

  static String _path(int complaintId) {
    if (complaintId <= 0) {
      throw const FormatException('The complaint id is invalid.');
    }
    return '/api/v1/traveler/complaints/$complaintId/partial-refund-proposal';
  }

  static Map<String, dynamic> _body(Map<String, dynamic>? envelope) {
    final raw = envelope?['data'] is Map<String, dynamic>
        ? envelope!['data'] as Map<String, dynamic>
        : envelope;
    if (raw == null) {
      throw const FormatException('The partial refund response is empty.');
    }
    return raw;
  }

  static int? _int(Object? value) => switch (value) {
    int value => value,
    num value => value.round(),
    String value => num.tryParse(value)?.round(),
    _ => null,
  };

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toUtc() : null;
}
