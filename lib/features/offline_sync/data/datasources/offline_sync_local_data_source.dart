import 'dart:async';
import 'dart:io';

import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/models/offline_sync_dto.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';

/// Account-scoped, crash-safe JSON file store for UC-70 offline sync records.
///
/// Uses serialized atomic writes (`tmp` + `rename`) and enforces the local
/// 150 MB offline budget (BR-37), immediately freeing disk space when synced
/// records are released.
class OfflineSyncLocalDataSource {
  OfflineSyncLocalDataSource(
    this.root, {
    this.maxBudgetBytes = OfflineSyncQueueRepository.maxOfflineBudgetBytes,
    Future<int> Function()? externalOfflineBytes,
  }) : _externalOfflineBytes = externalOfflineBytes;

  final Directory root;
  final int maxBudgetBytes;
  final Future<int> Function()? _externalOfflineBytes;
  Future<void> _pending = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() operation) async {
    final previous = _pending;
    final completed = Completer<void>();
    _pending = completed.future;
    await previous;
    try {
      return await operation();
    } finally {
      completed.complete();
    }
  }

  Future<OfflineSyncLocalSnapshot> load(int ownerId) =>
      _serialized(() => _readUnlocked(ownerId));

  Future<OfflineSyncLocalSnapshot> enqueue(
    int ownerId,
    OfflineSyncRecord record,
  ) => _serialized(() async {
    final current = await _readUnlocked(ownerId);
    final normalizedKey = record.clientRecordId.toLowerCase();
    final alreadyExists =
        current.pending.any(
          (item) => item.clientRecordId.toLowerCase() == normalizedKey,
        ) ||
        current.rejected.any(
          (item) => item.record.clientRecordId.toLowerCase() == normalizedKey,
        );
    if (alreadyExists) return current;

    final nextPending = [...current.pending, record]
      ..sort((a, b) => a.capturedAtUtc.compareTo(b.capturedAtUtc));
    final next = OfflineSyncLocalSnapshot(
      pending: List.unmodifiable(nextPending),
      rejected: current.rejected,
      activeBatches: current.activeBatches,
      storageBytes: current.storageBytes,
      knownSessionIds: Set.unmodifiable({
        ...current.knownSessionIds,
        record.sessionId,
      }),
    );
    return _writeUnlocked(ownerId, next, enforceBudget: true);
  });

  Future<OfflineSyncLocalSnapshot> saveActiveBatch(
    int ownerId,
    OfflineSyncPendingBatch batch,
  ) => _serialized(() async {
    final current = await _readUnlocked(ownerId);
    final nextBatches = Map<int, OfflineSyncPendingBatch>.from(
      current.activeBatches,
    )..[batch.sessionId] = batch;
    final next = OfflineSyncLocalSnapshot(
      pending: current.pending,
      rejected: current.rejected,
      activeBatches: Map.unmodifiable(nextBatches),
      storageBytes: current.storageBytes,
      knownSessionIds: Set.unmodifiable({
        ...current.knownSessionIds,
        batch.sessionId,
      }),
    );
    return _writeUnlocked(ownerId, next);
  });

  Future<OfflineSyncLocalSnapshot> clearActiveBatch(
    int ownerId,
    int sessionId,
  ) => _serialized(() async {
    final current = await _readUnlocked(ownerId);
    if (!current.activeBatches.containsKey(sessionId)) return current;
    final nextBatches = Map<int, OfflineSyncPendingBatch>.from(
      current.activeBatches,
    )..remove(sessionId);
    final next = OfflineSyncLocalSnapshot(
      pending: current.pending,
      rejected: current.rejected,
      activeBatches: Map.unmodifiable(nextBatches),
      storageBytes: current.storageBytes,
      knownSessionIds: current.knownSessionIds,
    );
    return _writeUnlocked(ownerId, next);
  });

  Future<OfflineSyncLocalSnapshot> applyBatchOutcomes({
    required int ownerId,
    required int sessionId,
    required Set<String> releasedRecordIds,
    required List<RejectedOfflineRecord> newRejected,
  }) => _serialized(() async {
    final current = await _readUnlocked(ownerId);
    final releasedKeys = {for (final id in releasedRecordIds) id.toLowerCase()};
    final newRejectedKeys = {
      for (final item in newRejected) item.record.clientRecordId.toLowerCase(),
    };
    final removedFromPending = {...releasedKeys, ...newRejectedKeys};

    final nextPending = current.pending
        .where(
          (item) =>
              !removedFromPending.contains(item.clientRecordId.toLowerCase()),
        )
        .toList(growable: false);

    final rejectedByKey = <String, RejectedOfflineRecord>{
      for (final item in current.rejected)
        item.record.clientRecordId.toLowerCase(): item,
    };
    for (final item in newRejected) {
      rejectedByKey[item.record.clientRecordId.toLowerCase()] = item;
    }
    final nextRejected = rejectedByKey.values.toList()
      ..sort((a, b) => b.rejectedAtUtc.compareTo(a.rejectedAtUtc));

    final nextBatches = Map<int, OfflineSyncPendingBatch>.from(
      current.activeBatches,
    )..remove(sessionId);

    final next = OfflineSyncLocalSnapshot(
      pending: List.unmodifiable(nextPending),
      rejected: List.unmodifiable(nextRejected),
      activeBatches: Map.unmodifiable(nextBatches),
      storageBytes: current.storageBytes,
      knownSessionIds: Set.unmodifiable({
        ...current.knownSessionIds,
        sessionId,
      }),
    );
    return _writeUnlocked(ownerId, next);
  });

  Future<OfflineSyncLocalSnapshot> rejectSessionRecords({
    required int ownerId,
    required int sessionId,
    required String reasonCode,
    required DateTime rejectedAtUtc,
  }) => _serialized(() async {
    final current = await _readUnlocked(ownerId);
    final sessionRecords = current.pending
        .where((item) => item.sessionId == sessionId)
        .toList(growable: false);
    if (sessionRecords.isEmpty &&
        !current.activeBatches.containsKey(sessionId)) {
      return current;
    }
    final newRejected = sessionRecords
        .map(
          (record) => RejectedOfflineRecord(
            record: record,
            reasonCode: reasonCode,
            rejectedAtUtc: rejectedAtUtc,
          ),
        )
        .toList(growable: false);
    final nextPending = current.pending
        .where((item) => item.sessionId != sessionId)
        .toList(growable: false);
    final rejectedByKey = <String, RejectedOfflineRecord>{
      for (final item in current.rejected)
        item.record.clientRecordId.toLowerCase(): item,
    };
    for (final item in newRejected) {
      rejectedByKey[item.record.clientRecordId.toLowerCase()] = item;
    }
    final nextRejected = rejectedByKey.values.toList()
      ..sort((a, b) => b.rejectedAtUtc.compareTo(a.rejectedAtUtc));
    final nextBatches = Map<int, OfflineSyncPendingBatch>.from(
      current.activeBatches,
    )..remove(sessionId);

    final next = OfflineSyncLocalSnapshot(
      pending: List.unmodifiable(nextPending),
      rejected: List.unmodifiable(nextRejected),
      activeBatches: Map.unmodifiable(nextBatches),
      storageBytes: current.storageBytes,
      knownSessionIds: current.knownSessionIds,
    );
    return _writeUnlocked(ownerId, next);
  });

  Future<OfflineSyncLocalSnapshot> dismissRejectedRecord(
    int ownerId,
    String clientRecordId,
  ) => _serialized(() async {
    final current = await _readUnlocked(ownerId);
    final key = clientRecordId.toLowerCase();
    final nextRejected = current.rejected
        .where((item) => item.record.clientRecordId.toLowerCase() != key)
        .toList(growable: false);
    final next = OfflineSyncLocalSnapshot(
      pending: current.pending,
      rejected: List.unmodifiable(nextRejected),
      activeBatches: current.activeBatches,
      storageBytes: current.storageBytes,
      knownSessionIds: current.knownSessionIds,
    );
    return _writeUnlocked(ownerId, next);
  });

  Future<OfflineSyncLocalSnapshot> clearRejectedRecords(int ownerId) =>
      _serialized(() async {
        final current = await _readUnlocked(ownerId);
        if (current.rejected.isEmpty) return current;
        final next = OfflineSyncLocalSnapshot(
          pending: current.pending,
          rejected: const [],
          activeBatches: current.activeBatches,
          storageBytes: current.storageBytes,
          knownSessionIds: current.knownSessionIds,
        );
        return _writeUnlocked(ownerId, next);
      });

  Future<OfflineSyncLocalSnapshot> _readUnlocked(int ownerId) async {
    _positive(ownerId);
    final file = _queueFile(ownerId);
    if (!await file.exists()) {
      return const OfflineSyncLocalSnapshot();
    }
    try {
      final bytes = await file.readAsBytes();
      return OfflineSyncDto.decodeLocalSnapshot(
        bytes,
        storageBytes: bytes.length,
      );
    } on FormatException {
      return const OfflineSyncLocalSnapshot();
    } on TypeError {
      return const OfflineSyncLocalSnapshot();
    } on FileSystemException {
      return const OfflineSyncLocalSnapshot();
    }
  }

  Future<OfflineSyncLocalSnapshot> _writeUnlocked(
    int ownerId,
    OfflineSyncLocalSnapshot snapshot, {
    bool enforceBudget = false,
  }) async {
    _positive(ownerId);
    final file = _queueFile(ownerId);
    if (snapshot.pending.isEmpty &&
        snapshot.rejected.isEmpty &&
        snapshot.activeBatches.isEmpty &&
        snapshot.knownSessionIds.isEmpty) {
      if (await file.exists()) await file.delete();
      return const OfflineSyncLocalSnapshot();
    }

    final bytes = OfflineSyncDto.encodeLocalSnapshot(snapshot);
    if (enforceBudget) {
      var externalBytes = 0;
      if (_externalOfflineBytes != null) {
        try {
          externalBytes = await _externalOfflineBytes();
        } catch (_) {
          externalBytes = 0;
        }
      }
      if (bytes.length + externalBytes > maxBudgetBytes) {
        throw const OfflineSyncFailure(
          OfflineSyncVi.storageLimitExceeded,
          reason: OfflineSyncFailureReason.storageLimitExceeded,
        );
      }
    }

    final dir = file.parent;
    if (!await dir.exists()) await dir.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);

    return OfflineSyncLocalSnapshot(
      pending: snapshot.pending,
      rejected: snapshot.rejected,
      activeBatches: snapshot.activeBatches,
      storageBytes: bytes.length,
      knownSessionIds: snapshot.knownSessionIds,
    );
  }

  File _queueFile(int ownerId) => File('${root.path}/$ownerId/queue.json');

  static void _positive(int ownerId) {
    if (ownerId <= 0) {
      throw ArgumentError.value(ownerId, 'ownerId', 'Must be positive.');
    }
  }
}
