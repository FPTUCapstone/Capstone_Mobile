import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';

/// Remote API contract for UC-70 Synchronize Offline Trip Data.
abstract interface class OfflineSyncRemoteRepository {
  Future<OfflineSyncBatchResponse> submitBatch({
    required int sessionId,
    required String batchId,
    required String deviceId,
    required List<OfflineSyncRecord> records,
  });

  Future<List<OfflineSyncConflict>> listConflicts({
    required int sessionId,
    bool includeAcknowledged = false,
  });

  Future<void> acknowledgeConflict({
    required int sessionId,
    required int conflictId,
  });
}

/// Account-scoped local persistence contract for the UC-70 offline sync queue.
abstract interface class OfflineSyncQueueRepository {
  /// Maximum records sent in a single `POST .../offline-sync` request (D2).
  static const maxRecordsPerBatch = 500;

  /// Offline storage ceiling shared with UC-16 packages (BR-37: 150 MB).
  static const maxOfflineBudgetBytes = 150000000;

  Future<OfflineSyncLocalSnapshot> load();

  Future<OfflineSyncLocalSnapshot> enqueue(OfflineSyncRecord record);

  Future<OfflineSyncLocalSnapshot> saveActiveBatch(
    OfflineSyncPendingBatch batch,
  );

  Future<OfflineSyncLocalSnapshot> clearActiveBatch(int sessionId);

  /// Releases [releasedRecordIds] from the pending queue, moves [newRejected]
  /// into persistent rejected storage (PC-05), clears the active batch for
  /// [sessionId], and returns disk space to the 150 MB budget (BR-37).
  Future<OfflineSyncLocalSnapshot> applyBatchOutcomes({
    required int sessionId,
    required Set<String> releasedRecordIds,
    required List<RejectedOfflineRecord> newRejected,
  });

  /// Moves all pending records of [sessionId] to rejected (e.g. MSG32 403/404).
  Future<OfflineSyncLocalSnapshot> rejectSessionRecords({
    required int sessionId,
    required String reasonCode,
    required DateTime rejectedAtUtc,
  });

  /// Explicit user dismissal of a reviewed rejected record.
  Future<OfflineSyncLocalSnapshot> dismissRejectedRecord(String clientRecordId);

  /// Explicit user dismissal of all reviewed rejected records.
  Future<OfflineSyncLocalSnapshot> clearRejectedRecords();

  /// Returns a stable per-installation device identifier (1..150 chars).
  Future<String> getOrCreateDeviceId();
}
