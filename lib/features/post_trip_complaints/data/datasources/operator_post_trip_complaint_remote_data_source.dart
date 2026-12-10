import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/operator_post_trip_complaint.dart';

abstract interface class OperatorPostTripComplaintRemoteDataSource {
  Future<List<OperatorPostTripComplaintItem>> listComplaints({
    String? status,
    int page = 1,
    int pageSize = 20,
  });
  Future<OperatorPostTripComplaintDetail> getDetail(int complaintId);
  Future<RespondToPostTripComplaintResult> respond({
    required int complaintId,
    required String idempotencyKey,
    required OperatorComplaintResponseAction action,
    num? proposedRefundAmount,
    String? proposalReason,
    String? rejectionReason,
  });
}

final class DioOperatorPostTripComplaintRemoteDataSource
    implements OperatorPostTripComplaintRemoteDataSource {
  const DioOperatorPostTripComplaintRemoteDataSource(this._client);

  final DioClient _client;
  static const _basePath = '/api/v1/operator/post-trip-complaints';

  @override
  Future<List<OperatorPostTripComplaintItem>> listComplaints({
    String? status,
    int page = 1,
    int pageSize = 20,
  }) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        _basePath,
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          'page': page,
          'pageSize': pageSize,
        },
      );
      final items =
          (response.data?['items'] as List<dynamic>? ?? const <dynamic>[])
              .cast<Map<String, dynamic>>();
      return items
          .map(OperatorPostTripComplaintItem.fromJson)
          .toList(growable: false);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<OperatorPostTripComplaintDetail> getDetail(int complaintId) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '$_basePath/$complaintId',
      );
      return OperatorPostTripComplaintDetail.fromJson(response.data!);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<RespondToPostTripComplaintResult> respond({
    required int complaintId,
    required String idempotencyKey,
    required OperatorComplaintResponseAction action,
    num? proposedRefundAmount,
    String? proposalReason,
    String? rejectionReason,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '$_basePath/$complaintId/response',
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        data: {
          'action': action.wireName,
          'proposedRefundAmount': ?proposedRefundAmount,
          if (proposalReason != null && proposalReason.trim().isNotEmpty)
            'proposalReason': proposalReason.trim(),
          if (rejectionReason != null && rejectionReason.trim().isNotEmpty)
            'rejectionReason': rejectionReason.trim(),
        },
      );
      return RespondToPostTripComplaintResult.fromJson(response.data!);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }
}
