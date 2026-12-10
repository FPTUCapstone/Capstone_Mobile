import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/operator_finance/domain/entities/revenue_query.dart';

abstract interface class OperatorFinanceRemoteDataSource {
  Future<Object?> loadReport(RevenueQuery query);
  Future<Object?> loadTourOptions();
  Future<Object?> loadSettlementHistory({int page = 1, int pageSize = 10});
}

abstract interface class OperatorRevenueExportRemoteDataSource {
  Future<Object?> createExport(
    RevenueQuery query, {
    required String format,
    required String scope,
  });
  Future<Object?> loadExportHistory({int page = 1, int pageSize = 20});
  Future<Object?> getExportDownload(int exportId);
}

final class DioOperatorFinanceRemoteDataSource
    implements
        OperatorFinanceRemoteDataSource,
        OperatorRevenueExportRemoteDataSource {
  const DioOperatorFinanceRemoteDataSource(this._client);
  final DioClient _client;

  @override
  Future<Object?> loadReport(RevenueQuery query) =>
      _get('/api/v1/operator/revenue/report', {
        'startDate': _day(query.startDate),
        'endDate': _day(query.endDate),
        'granularity': query.granularity,
        'tourId': ?query.tourId,
        'page': query.page,
        'pageSize': query.pageSize,
      });

  @override
  Future<Object?> loadTourOptions() =>
      _get('/api/v1/operator/revenue/tours', null);

  @override
  Future<Object?> loadSettlementHistory({int page = 1, int pageSize = 10}) =>
      _get('/api/v1/operator/payout-settlements', {
        'page': page,
        'pageSize': pageSize,
      });

  @override
  Future<Object?> createExport(
    RevenueQuery query, {
    required String format,
    required String scope,
  }) => _post('/api/v1/operator/revenue/exports', {
    'startDate': _day(query.startDate),
    'endDate': _day(query.endDate),
    'granularity': query.granularity,
    'tourId': query.tourId,
    'format': format,
    'scope': scope,
  });

  @override
  Future<Object?> loadExportHistory({int page = 1, int pageSize = 20}) =>
      _get('/api/v1/operator/revenue/exports', {
        'page': page,
        'pageSize': pageSize,
      });

  @override
  Future<Object?> getExportDownload(int exportId) =>
      _get('/api/v1/operator/revenue/exports/$exportId/download', null);

  Future<Object?> _post(String path, Map<String, Object?> data) async {
    try {
      final response = await _client.dio.post<dynamic>(path, data: data);
      final body = response.data;
      return body is String ? jsonDecode(body) : body;
    } on DioException catch (error) {
      _rethrowDio(error);
    } on FormatException {
      throw const ServerFailure();
    }
  }

  Never _rethrowDio(DioException error) {
    final status = error.response?.statusCode;
    if (status == 401) throw const AuthenticationFailure();
    if (status == 403) throw const PermissionFailure();
    if (status == 400 || status == 422) {
      final data = error.response?.data;
      final detail = data is Map ? (data['detail'] ?? data['title']) : null;
      throw ValidationFailure(
        detail is String && detail.isNotEmpty
            ? detail
            : 'Không thể xuất báo cáo với bộ lọc hiện tại.',
      );
    }
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      throw const NetworkFailure();
    }
    throw const ServerFailure();
  }

  Future<Object?> _get(String path, Map<String, Object?>? parameters) async {
    try {
      final response = await _client.dio.get<dynamic>(
        path,
        queryParameters: parameters,
      );
      final body = response.data;
      return body is String ? jsonDecode(body) : body;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401) throw const AuthenticationFailure();
      if (status == 403) throw const PermissionFailure();
      if (status == 400) {
        throw const ValidationFailure('Vui lòng kiểm tra bộ lọc báo cáo.');
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        throw const NetworkFailure();
      }
      throw const ServerFailure();
    } on FormatException {
      throw const ServerFailure();
    }
  }

  static String _day(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}
