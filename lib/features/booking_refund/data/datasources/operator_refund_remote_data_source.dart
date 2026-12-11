import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/booking_refund/domain/entities/operator_refund.dart';

abstract interface class OperatorRefundRemoteDataSource {
  Future<List<OperatorRefundListItem>> listRefunds({
    String? status,
    int pageNumber = 1,
    int pageSize = 20,
  });
  Future<OperatorRefundDetail> getRefundDetail(int refundId);
  Future<ConfirmBookingRefundResult> confirmRefund(int refundId);
  Future<ReportBookingRefundReturnResult> reportReturn(
    int refundId, {
    required String returnReference,
  });
}

final class DioOperatorRefundRemoteDataSource
    implements OperatorRefundRemoteDataSource {
  const DioOperatorRefundRemoteDataSource(this._client);

  final DioClient _client;
  static const _basePath = '/api/v1/operator/refunds';

  @override
  Future<List<OperatorRefundListItem>> listRefunds({
    String? status,
    int pageNumber = 1,
    int pageSize = 20,
  }) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        _basePath,
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          'pageNumber': pageNumber,
          'pageSize': pageSize,
        },
      );
      final items =
          (response.data?['items'] as List<dynamic>? ?? const <dynamic>[])
              .cast<Map<String, dynamic>>();
      return items.map(OperatorRefundListItem.fromJson).toList(growable: false);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<OperatorRefundDetail> getRefundDetail(int refundId) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '$_basePath/$refundId',
      );
      return OperatorRefundDetail.fromJson(response.data!);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ConfirmBookingRefundResult> confirmRefund(int refundId) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '$_basePath/$refundId/confirm',
      );
      return ConfirmBookingRefundResult.fromJson(response.data!);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ReportBookingRefundReturnResult> reportReturn(
    int refundId, {
    required String returnReference,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '$_basePath/$refundId/return',
        data: {'returnReference': returnReference.trim()},
      );
      return ReportBookingRefundReturnResult.fromJson(response.data!);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }
}
