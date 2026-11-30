import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/storage/preferences_service.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/datasources/offline_sync_local_data_source.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';
import 'package:uuid/uuid.dart';

/// Account-scoped repository wrapping [OfflineSyncLocalDataSource] with
/// Traveler identity isolation and stable per-install `deviceId`.
final class OfflineSyncQueueRepositoryImpl
    implements OfflineSyncQueueRepository {
  OfflineSyncQueueRepositoryImpl({
    required Future<OfflineSyncLocalDataSource> Function() local,
    required Future<int?> Function() ownerId,
    required PreferencesService preferences,
    String Function()? uuidGenerator,
  }) : _createLocal = local,
       _ownerId = ownerId,
       _preferences = preferences,
       _uuid = uuidGenerator ?? const Uuid().v4;

  static const _deviceIdPrefKey = 'offline_sync_device_id';

  final Future<OfflineSyncLocalDataSource> Function() _createLocal;
  final Future<int?> Function() _ownerId;
  final PreferencesService _preferences;
  final String Function() _uuid;
  Future<OfflineSyncLocalDataSource>? _localFuture;

  Future<OfflineSyncLocalDataSource> _local() =>
      _localFuture ??= _createLocal().catchError((Object error) {
        _localFuture = null;
        throw error;
      });

  Future<int> _requireOwner() async {
    final owner = await _ownerId();
    if (owner == null || owner <= 0) {
      throw const AuthenticationFailure(OfflineSyncVi.msg125SessionExpired);
    }
    return owner;
  }

  @override
  Future<OfflineSyncLocalSnapshot> load() async {
    final owner = await _ownerId();
    if (owner == null || owner <= 0) {
      return const OfflineSyncLocalSnapshot();
    }
    return (await _local()).load(owner);
  }

  @override
  Future<OfflineSyncLocalSnapshot> enqueue(OfflineSyncRecord record) async {
    final owner = await _requireOwner();
    return (await _local()).enqueue(owner, record);
  }

  @override
  Future<OfflineSyncLocalSnapshot> saveActiveBatch(
    OfflineSyncPendingBatch batch,
  ) async {
    final owner = await _requireOwner();
    return (await _local()).saveActiveBatch(owner, batch);
  }

  @override
  Future<OfflineSyncLocalSnapshot> clearActiveBatch(int sessionId) async {
    final owner = await _requireOwner();
    return (await _local()).clearActiveBatch(owner, sessionId);
  }

  @override
  Future<OfflineSyncLocalSnapshot> applyBatchOutcomes({
    required int sessionId,
    required Set<String> releasedRecordIds,
    required List<RejectedOfflineRecord> newRejected,
  }) async {
    final owner = await _requireOwner();
    return (await _local()).applyBatchOutcomes(
      ownerId: owner,
      sessionId: sessionId,
      releasedRecordIds: releasedRecordIds,
      newRejected: newRejected,
    );
  }

  @override
  Future<OfflineSyncLocalSnapshot> rejectSessionRecords({
    required int sessionId,
    required String reasonCode,
    required DateTime rejectedAtUtc,
  }) async {
    final owner = await _requireOwner();
    return (await _local()).rejectSessionRecords(
      ownerId: owner,
      sessionId: sessionId,
      reasonCode: reasonCode,
      rejectedAtUtc: rejectedAtUtc,
    );
  }

  @override
  Future<OfflineSyncLocalSnapshot> dismissRejectedRecord(
    String clientRecordId,
  ) async {
    final owner = await _requireOwner();
    return (await _local()).dismissRejectedRecord(owner, clientRecordId);
  }

  @override
  Future<OfflineSyncLocalSnapshot> clearRejectedRecords() async {
    final owner = await _requireOwner();
    return (await _local()).clearRejectedRecords(owner);
  }

  @override
  Future<String> getOrCreateDeviceId() async {
    final existing = _preferences.getString(_deviceIdPrefKey);
    if (existing != null &&
        existing.trim().isNotEmpty &&
        existing.length <= 150) {
      return existing;
    }
    final generated = 'mobile-${_uuid()}';
    await _preferences.setString(_deviceIdPrefKey, generated);
    return generated;
  }
}
