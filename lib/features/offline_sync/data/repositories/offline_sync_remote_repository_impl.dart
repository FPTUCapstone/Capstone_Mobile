import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/models/offline_sync_dto.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';

final class OfflineSyncRemoteRepositoryImpl
    implements OfflineSyncRemoteRepository {
  const OfflineSyncRemoteRepositoryImpl({required DioClient dioClient})
    : _dioClient = dioClient;

  static const _sessionPath = '/api/v1/navigation-sessions';
  final DioClient _dioClient;

  @override
  Future<OfflineSyncBatchResponse> submitBatch({
    required int sessionId,
    required String batchId,
    required String deviceId,
    required List<OfflineSyncRecord> records,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        '$_sessionPath/$sessionId/offline-sync',
        data: {
          'batchId': batchId,
          'deviceId': deviceId,
          'records': records.map(OfflineSyncDto.recordToApiJson).toList(),
        },
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty offline sync response.');
      }
      return OfflineSyncDto.batchResponseFromJson(data, sessionId: sessionId);
    } catch (error) {
      throw _toFailure(error);
    }
  }

  @override
  Future<List<OfflineSyncConflict>> listConflicts({
    required int sessionId,
    bool includeAcknowledged = false,
  }) async {
    try {
      final response = await _dioClient.dio.get<List<dynamic>>(
        '$_sessionPath/$sessionId/offline-sync/conflicts',
        queryParameters: {'includeAcknowledged': includeAcknowledged},
      );
      final items = response.data ?? const <dynamic>[];
      return items
          .map((item) {
            if (item is! Map) {
              throw const FormatException('Invalid conflict list item.');
            }
            return OfflineSyncDto.conflictFromJson(
              Map<String, dynamic>.from(item),
              sessionId: sessionId,
            );
          })
          .toList(growable: false);
    } catch (error) {
      throw _toFailure(error);
    }
  }

  @override
  Future<void> acknowledgeConflict({
    required int sessionId,
    required int conflictId,
  }) async {
    try {
      await _dioClient.dio.put<void>(
        '$_sessionPath/$sessionId/offline-sync/conflicts/$conflictId/acknowledgement',
      );
    } catch (error) {
      throw _toFailure(error);
    }
  }

  static Failure _toFailure(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      final code = ErrorMapper.extractErrorCode(error.response?.data);
      if (code == 'offline_sync.batch_too_large') {
        return const OfflineSyncFailure(
          OfflineSyncVi.batchTooLarge,
          reason: OfflineSyncFailureReason.batchTooLarge,
        );
      }
      if (code == 'offline_sync.batch_id_conflict') {
        return const OfflineSyncFailure(
          OfflineSyncVi.batchIdConflict,
          reason: OfflineSyncFailureReason.batchIdConflict,
        );
      }
      if (code == 'offline_sync.conflict_not_found') {
        return const OfflineSyncFailure(
          OfflineSyncVi.conflictNotFound,
          reason: OfflineSyncFailureReason.conflictNotFound,
        );
      }
      if (code == 'navigation.access_denied' || status == 403) {
        return const OfflineSyncFailure(
          OfflineSyncVi.msg32TripUnavailable,
          reason: OfflineSyncFailureReason.accessDenied,
        );
      }
      if (code == 'navigation.session_not_found' || status == 404) {
        return const OfflineSyncFailure(
          OfflineSyncVi.msg32TripUnavailable,
          reason: OfflineSyncFailureReason.sessionNotFound,
        );
      }
      if (status == 401) {
        return const AuthenticationFailure(OfflineSyncVi.msg125SessionExpired);
      }
    }
    return switch (ErrorMapper.toFailure(error)) {
      NetworkFailure() => const NetworkFailure(
        OfflineSyncVi.msg106ConnectionLost,
      ),
      ServerFailure() => const ServerFailure(OfflineSyncVi.msg127SystemFailure),
      AuthenticationFailure() => const AuthenticationFailure(
        OfflineSyncVi.msg125SessionExpired,
      ),
      final failure => failure,
    };
  }
}
