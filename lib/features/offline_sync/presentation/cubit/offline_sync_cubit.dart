import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_state.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:uuid/uuid.dart';

/// Shared UC-70 coordinator managing the local offline sync queue, automatic
/// reconnect synchronization, chunked idempotent uploads (<= 500 records/batch),
/// conflict review/acknowledgement, and rejected-record persistence (PC-05).
class OfflineSyncCubit extends Cubit<OfflineSyncState> {
  OfflineSyncCubit({
    required OfflineSyncQueueRepository queueRepository,
    required OfflineSyncRemoteRepository remoteRepository,
    required NetworkInfo networkInfo,
    Future<bool> Function()? renewSession,
    DateTime Function()? clock,
    String Function()? uuidGenerator,
  }) : _queue = queueRepository,
       _remote = remoteRepository,
       _networkInfo = networkInfo,
       _renewSession = renewSession,
       _clock = clock ?? DateTime.now,
       _uuid = uuidGenerator ?? const Uuid().v4,
       super(const OfflineSyncState());

  final OfflineSyncQueueRepository _queue;
  final OfflineSyncRemoteRepository _remote;
  final NetworkInfo _networkInfo;
  final Future<bool> Function()? _renewSession;
  final DateTime Function() _clock;
  final String Function() _uuid;

  final _syncedSessionsController =
      StreamController<NavigationSession>.broadcast();
  StreamSubscription<bool>? _connectivitySub;
  bool _initialized = false;
  bool _cancelRequested = false;
  int _toastCounter = 0;

  /// Broadcasts authoritative [NavigationSession] snapshots returned by
  /// `POST .../offline-sync` so an open [ActiveTripCubit] stays in sync.
  Stream<NavigationSession> get syncedSessions =>
      _syncedSessionsController.stream;

  /// Loads persisted records for the current Traveler and starts watching
  /// connectivity transitions.
  Future<void> initialize() async {
    _watchConnectivity();
    final online = await _safeIsConnected();
    final snapshot = await _safeLoadSnapshot();
    _initialized = true;
    _emit(
      state.copyWith(
        isOnline: online,
        pendingRecords: snapshot.pending,
        rejectedRecords: snapshot.rejected,
        knownSessionIds: snapshot.knownSessionIds,
        storageBytes: snapshot.storageBytes,
        remainingCount: snapshot.pending.length,
        requiresReAuth: false,
      ),
    );
    if (online && snapshot.pending.isNotEmpty && !state.isBannerPostponed) {
      unawaited(syncNow(triggeredAutomatically: true));
    } else if (online && snapshot.knownSessionIds.isNotEmpty) {
      unawaited(refreshConflicts());
    }
  }

  /// Refreshes local snapshot from disk (e.g. when entering `OfflineSyncPage`).
  Future<void> reload() async {
    final online = await _safeIsConnected();
    final snapshot = await _safeLoadSnapshot();
    _emit(
      state.copyWith(
        isOnline: online,
        pendingRecords: snapshot.pending,
        rejectedRecords: snapshot.rejected,
        knownSessionIds: snapshot.knownSessionIds,
        storageBytes: snapshot.storageBytes,
        remainingCount: snapshot.pending.length,
      ),
    );
    if (online && snapshot.knownSessionIds.isNotEmpty) {
      unawaited(refreshConflicts());
    }
  }

  /// Enqueues an offline record with its stable `clientRecordId`.
  ///
  /// Throws [OfflineSyncFailure] (`storageLimitExceeded`) if adding the record
  /// would breach the 150 MB local offline budget (BR-37).
  Future<void> enqueueRecord(OfflineSyncRecord record) async {
    try {
      final snapshot = await _queue.enqueue(record);
      _emit(
        state.copyWith(
          pendingRecords: snapshot.pending,
          rejectedRecords: snapshot.rejected,
          knownSessionIds: snapshot.knownSessionIds,
          storageBytes: snapshot.storageBytes,
          remainingCount: snapshot.pending.length,
          clearErrorMessage: true,
        ),
      );
    } on OfflineSyncFailure catch (failure) {
      _emit(
        state.copyWith(
          errorMessage: failure.message,
          toast: _toast(failure.message, OfflineSyncToastType.error),
        ),
      );
      rethrow;
    }
  }

  /// Alternative flow: Traveler selects `[Later]` to stop/postpone upload
  /// while retaining all pending records and keeping the banner available.
  void postponeSync() {
    _cancelRequested = true;
    _emit(
      state.copyWith(
        status: state.isSyncing ? state.status : OfflineSyncStatus.postponed,
        isBannerPostponed: true,
        toast: _toast(OfflineSyncVi.postponedHint, OfflineSyncToastType.info),
      ),
    );
  }

  /// Starts or resumes chunked synchronization for all pending sessions.
  Future<void> syncNow({bool triggeredAutomatically = false}) async {
    if (state.isSyncing) return;
    _watchConnectivity();

    var snapshot = await _safeLoadSnapshot();
    final online = await _safeIsConnected();

    if (snapshot.pending.isEmpty) {
      _emit(
        state.copyWith(
          isOnline: online,
          pendingRecords: const [],
          rejectedRecords: snapshot.rejected,
          knownSessionIds: snapshot.knownSessionIds,
          storageBytes: snapshot.storageBytes,
          remainingCount: 0,
          clearErrorMessage: true,
          canRetryFailed: false,
          toast: triggeredAutomatically
              ? null
              : _toast(OfflineSyncVi.msg128Empty, OfflineSyncToastType.info),
        ),
      );
      if (online && snapshot.knownSessionIds.isNotEmpty) {
        await refreshConflicts();
      }
      return;
    }

    if (!online) {
      _emit(
        state.copyWith(
          isOnline: false,
          status: OfflineSyncStatus.error,
          pendingRecords: snapshot.pending,
          rejectedRecords: snapshot.rejected,
          storageBytes: snapshot.storageBytes,
          remainingCount: snapshot.pending.length,
          errorMessage: OfflineSyncVi.msg106ConnectionLost,
          canRetryFailed: true,
          toast: triggeredAutomatically
              ? null
              : _toast(
                  OfflineSyncVi.msg106ConnectionLost,
                  OfflineSyncToastType.error,
                ),
        ),
      );
      return;
    }

    _cancelRequested = false;
    final startedAt = _clock();
    final initialTotal = snapshot.pending.length;
    var uploadedCount = 0;
    var aggregateSummary = const OfflineSyncSummary();
    final syncedSessions = Map<int, NavigationSession>.from(
      state.lastSyncedSessions,
    );
    final mergedConflicts = <int, OfflineSyncConflict>{
      for (final item in state.conflicts) item.conflictId: item,
    };
    String? inlineWarning;

    _emit(
      state.copyWith(
        isOnline: true,
        status: OfflineSyncStatus.syncing,
        pendingRecords: snapshot.pending,
        rejectedRecords: snapshot.rejected,
        knownSessionIds: snapshot.knownSessionIds,
        storageBytes: snapshot.storageBytes,
        uploadedCount: 0,
        remainingCount: initialTotal,
        elapsed: Duration.zero,
        clearErrorMessage: true,
        canRetryFailed: false,
        requiresReAuth: false,
        isBannerPostponed: false,
      ),
    );

    final String deviceId;
    try {
      deviceId = await _queue.getOrCreateDeviceId();
    } catch (_) {
      _emitSyncError(OfflineSyncVi.msg127SystemFailure, snapshot: snapshot);
      return;
    }

    // Group sessions by oldest captured record first.
    final sessionOrder = _orderedSessionIds(snapshot.pending);
    for (final sessionId in sessionOrder) {
      while (!_cancelRequested) {
        final sessionPending =
            snapshot.pending
                .where((record) => record.sessionId == sessionId)
                .toList()
              ..sort((a, b) => a.capturedAtUtc.compareTo(b.capturedAtUtc));
        if (sessionPending.isEmpty) break;

        final chunkAndBatch = await _prepareChunk(
          snapshot: snapshot,
          sessionId: sessionId,
          sessionPending: sessionPending,
        );
        snapshot = chunkAndBatch.snapshot;
        var batchId = chunkAndBatch.batchId;
        final chunk = chunkAndBatch.chunk;

        OfflineSyncBatchResponse? response;
        try {
          response = await _submitWithRecovery(
            sessionId: sessionId,
            batchId: batchId,
            deviceId: deviceId,
            chunk: chunk,
            onBatchIdRegenerated: (nextId) async {
              batchId = nextId;
              snapshot = await _queue.saveActiveBatch(
                OfflineSyncPendingBatch(
                  sessionId: sessionId,
                  batchId: nextId,
                  recordIds: [for (final item in chunk) item.clientRecordId],
                ),
              );
            },
          );
        } on AuthenticationFailure catch (failure) {
          // SRS 2.a1: retain every local record until sign-in succeeds.
          _emit(
            state.copyWith(
              status: OfflineSyncStatus.sessionExpired,
              pendingRecords: snapshot.pending,
              rejectedRecords: snapshot.rejected,
              storageBytes: snapshot.storageBytes,
              remainingCount: snapshot.pending.length,
              elapsed: _clock().difference(startedAt),
              errorMessage: failure.message,
              canRetryFailed: true,
              requiresReAuth: true,
              toast: _toast(failure.message, OfflineSyncToastType.error),
            ),
          );
          return;
        } on OfflineSyncFailure catch (failure) {
          if (failure.reason == OfflineSyncFailureReason.accessDenied ||
              failure.reason == OfflineSyncFailureReason.sessionNotFound) {
            // SRS 5.a1: display MSG32, move that session's records to Rejected.
            snapshot = await _queue.rejectSessionRecords(
              sessionId: sessionId,
              reasonCode: OfflineSyncReasonCodes.sessionUnavailable,
              rejectedAtUtc: _clock().toUtc(),
            );
            inlineWarning = OfflineSyncVi.msg32TripUnavailable;
            _emit(
              state.copyWith(
                pendingRecords: snapshot.pending,
                rejectedRecords: snapshot.rejected,
                storageBytes: snapshot.storageBytes,
                remainingCount: snapshot.pending.length,
                errorMessage: OfflineSyncVi.msg32TripUnavailable,
                toast: _toast(
                  OfflineSyncVi.msg32TripUnavailable,
                  OfflineSyncToastType.error,
                ),
              ),
            );
            break;
          }
          _emitSyncError(
            failure.message,
            snapshot: snapshot,
            elapsed: _clock().difference(startedAt),
          );
          return;
        } on NetworkFailure catch (failure) {
          // SRS 4.a1: MSG106, keep active batch & unanswered records intact.
          _emitSyncError(
            failure.message,
            snapshot: snapshot,
            elapsed: _clock().difference(startedAt),
            isOnline: false,
          );
          return;
        } on Failure catch (failure) {
          // SRS 7.a1: MSG127, retain records and offer [Retry Failed Records].
          _emitSyncError(
            failure.message,
            snapshot: snapshot,
            elapsed: _clock().difference(startedAt),
          );
          return;
        }

        // Apply per-record outcomes from the 200 response.
        final byKey = <String, OfflineSyncRecord>{
          for (final item in chunk) item.clientRecordId.toLowerCase(): item,
        };
        final releasedIds = <String>{};
        final newRejected = <RejectedOfflineRecord>[];

        for (final result in response.results) {
          final matched =
              (result.clientRecordId != null
                  ? byKey[result.clientRecordId!.toLowerCase()]
                  : null) ??
              (result.index >= 0 && result.index < chunk.length
                  ? chunk[result.index]
                  : null);

          if (result.outcome.shouldReleaseLocalCopy) {
            if (matched != null) releasedIds.add(matched.clientRecordId);
            if (result.conflict case final conflict?) {
              final enriched = _enrichConflict(
                conflict,
                matchedRecord: matched,
                session: response.session,
                resolvedAtUtc: response.syncedAtUtc,
              );
              mergedConflicts[enriched.conflictId] = enriched;
            }
          } else if (matched != null) {
            newRejected.add(
              RejectedOfflineRecord(
                record: matched,
                reasonCode:
                    result.reasonCode ??
                    OfflineSyncReasonCodes.incompleteRecord,
                rejectedAtUtc: response.syncedAtUtc,
              ),
            );
          }
        }

        snapshot = await _queue.applyBatchOutcomes(
          sessionId: sessionId,
          releasedRecordIds: releasedIds,
          newRejected: newRejected,
        );

        uploadedCount += chunk.length;
        aggregateSummary = aggregateSummary + response.summary;
        if (response.session case final updatedSession?) {
          syncedSessions[sessionId] = updatedSession;
          if (!_syncedSessionsController.isClosed) {
            _syncedSessionsController.add(updatedSession);
          }
        }

        _emit(
          state.copyWith(
            pendingRecords: snapshot.pending,
            rejectedRecords: snapshot.rejected,
            knownSessionIds: snapshot.knownSessionIds,
            conflicts: _sortedConflicts(mergedConflicts.values),
            storageBytes: snapshot.storageBytes,
            uploadedCount: uploadedCount,
            remainingCount: snapshot.pending.length,
            elapsed: _clock().difference(startedAt),
            lastSummary: aggregateSummary,
            lastSyncedSessions: Map.unmodifiable(syncedSessions),
          ),
        );
      }
      if (_cancelRequested) break;
    }

    if (_cancelRequested) {
      _emit(
        state.copyWith(
          status: OfflineSyncStatus.postponed,
          isBannerPostponed: true,
          elapsed: _clock().difference(startedAt),
        ),
      );
      return;
    }

    final completionToast = _buildCompletionToast(
      summary: aggregateSummary,
      inlineWarning: inlineWarning,
    );
    _emit(
      state.copyWith(
        status: OfflineSyncStatus.completed,
        pendingRecords: snapshot.pending,
        rejectedRecords: snapshot.rejected,
        knownSessionIds: snapshot.knownSessionIds,
        conflicts: _sortedConflicts(mergedConflicts.values),
        storageBytes: snapshot.storageBytes,
        uploadedCount: uploadedCount,
        remainingCount: snapshot.pending.length,
        elapsed: _clock().difference(startedAt),
        lastSummary: aggregateSummary,
        lastSyncedAtUtc: _clock().toUtc(),
        lastSyncedSessions: Map.unmodifiable(syncedSessions),
        errorMessage: inlineWarning,
        clearErrorMessage: inlineWarning == null,
        canRetryFailed: false,
        requiresReAuth: false,
        toast: completionToast,
      ),
    );
  }

  Future<OfflineSyncBatchResponse> _submitWithRecovery({
    required int sessionId,
    required String batchId,
    required String deviceId,
    required List<OfflineSyncRecord> chunk,
    required Future<void> Function(String nextBatchId) onBatchIdRegenerated,
  }) async {
    var activeBatchId = batchId;
    var retriedConflict = false;
    var retriedAuth = false;

    while (true) {
      try {
        return await _remote.submitBatch(
          sessionId: sessionId,
          batchId: activeBatchId,
          deviceId: deviceId,
          records: chunk,
        );
      } on OfflineSyncFailure catch (failure) {
        if (failure.reason == OfflineSyncFailureReason.batchIdConflict &&
            !retriedConflict) {
          retriedConflict = true;
          activeBatchId = _uuid();
          await onBatchIdRegenerated(activeBatchId);
          continue;
        }
        rethrow;
      } on AuthenticationFailure {
        if (!retriedAuth && _renewSession != null) {
          retriedAuth = true;
          final renewed = await _renewSession();
          if (renewed) continue;
        }
        rethrow;
      }
    }
  }

  Future<
    ({
      OfflineSyncLocalSnapshot snapshot,
      String batchId,
      List<OfflineSyncRecord> chunk,
    })
  >
  _prepareChunk({
    required OfflineSyncLocalSnapshot snapshot,
    required int sessionId,
    required List<OfflineSyncRecord> sessionPending,
  }) async {
    final existingBatch = snapshot.activeBatches[sessionId];
    if (existingBatch != null) {
      final byId = <String, OfflineSyncRecord>{
        for (final record in sessionPending)
          record.clientRecordId.toLowerCase(): record,
      };
      final resumedChunk = <OfflineSyncRecord>[
        for (final id in existingBatch.recordIds) ?byId[id.toLowerCase()],
      ];
      if (resumedChunk.isNotEmpty) {
        return (
          snapshot: snapshot,
          batchId: existingBatch.batchId,
          chunk: resumedChunk
              .take(OfflineSyncQueueRepository.maxRecordsPerBatch)
              .toList(growable: false),
        );
      }
      snapshot = await _queue.clearActiveBatch(sessionId);
    }

    final count = math.min(
      OfflineSyncQueueRepository.maxRecordsPerBatch,
      sessionPending.length,
    );
    final chunk = sessionPending.take(count).toList(growable: false);
    final batchId = _uuid();
    snapshot = await _queue.saveActiveBatch(
      OfflineSyncPendingBatch(
        sessionId: sessionId,
        batchId: batchId,
        recordIds: [for (final item in chunk) item.clientRecordId],
      ),
    );
    return (snapshot: snapshot, batchId: batchId, chunk: chunk);
  }

  /// Fetches unacknowledged (or all) conflicts from the server for [sessionId]
  /// or every session known on this device.
  Future<void> refreshConflicts({
    int? sessionId,
    bool includeAcknowledged = false,
  }) async {
    final targetSessions = sessionId != null
        ? {sessionId}
        : state.knownSessionIds;
    if (targetSessions.isEmpty || !await _safeIsConnected()) return;

    _emit(state.copyWith(isRefreshingConflicts: true));
    final merged = <int, OfflineSyncConflict>{
      for (final item in state.conflicts) item.conflictId: item,
    };

    for (final id in targetSessions) {
      try {
        final serverList = await _remote.listConflicts(
          sessionId: id,
          includeAcknowledged: includeAcknowledged,
        );
        final knownSession = state.lastSyncedSessions[id];
        for (final conflict in serverList) {
          final existing = merged[conflict.conflictId];
          merged[conflict.conflictId] = conflict.copyWith(
            itineraryId:
                conflict.itineraryId ??
                existing?.itineraryId ??
                knownSession?.itineraryId,
            stopName:
                conflict.stopName ??
                existing?.stopName ??
                knownSession?.itemById(conflict.itemId)?.poiName,
          );
        }
      } on Failure {
        // Best-effort refresh; keep already-known conflicts visible.
      }
    }

    _emit(
      state.copyWith(
        isRefreshingConflicts: false,
        conflicts: _sortedConflicts(merged.values),
      ),
    );
  }

  /// Calls `PUT .../offline-sync/conflicts/{conflictId}/acknowledgement` (204).
  Future<void> acknowledgeConflict(OfflineSyncConflict conflict) async {
    if (state.acknowledgingConflictIds.contains(conflict.conflictId)) return;
    _emit(
      state.copyWith(
        acknowledgingConflictIds: {
          ...state.acknowledgingConflictIds,
          conflict.conflictId,
        },
      ),
    );
    try {
      await _remote.acknowledgeConflict(
        sessionId: conflict.sessionId,
        conflictId: conflict.conflictId,
      );
      final ackTime = _clock().toUtc();
      final updated = state.conflicts
          .map(
            (item) => item.conflictId == conflict.conflictId
                ? item.copyWith(acknowledgedAtUtc: ackTime)
                : item,
          )
          .toList(growable: false);
      _emit(
        state.copyWith(
          conflicts: updated,
          acknowledgingConflictIds: state.acknowledgingConflictIds
              .where((id) => id != conflict.conflictId)
              .toSet(),
        ),
      );
    } on OfflineSyncFailure catch (failure) {
      // Idempotent cleanup if conflict is already gone.
      final nextConflicts =
          failure.reason == OfflineSyncFailureReason.conflictNotFound
          ? state.conflicts
                .where((item) => item.conflictId != conflict.conflictId)
                .toList(growable: false)
          : state.conflicts;
      _emit(
        state.copyWith(
          conflicts: nextConflicts,
          acknowledgingConflictIds: state.acknowledgingConflictIds
              .where((id) => id != conflict.conflictId)
              .toSet(),
          toast: _toast(failure.message, OfflineSyncToastType.error),
        ),
      );
    } on Failure catch (failure) {
      _emit(
        state.copyWith(
          acknowledgingConflictIds: state.acknowledgingConflictIds
              .where((id) => id != conflict.conflictId)
              .toSet(),
          toast: _toast(failure.message, OfflineSyncToastType.error),
        ),
      );
    }
  }

  Future<void> acknowledgeAllConflicts() async {
    for (final conflict in List<OfflineSyncConflict>.of(
      state.unacknowledgedConflicts,
    )) {
      if (isClosed) return;
      await acknowledgeConflict(conflict);
    }
  }

  /// User-initiated dismissal of a reviewed rejected record (PC-05).
  Future<void> dismissRejectedRecord(String clientRecordId) async {
    try {
      final snapshot = await _queue.dismissRejectedRecord(clientRecordId);
      _emit(
        state.copyWith(
          pendingRecords: snapshot.pending,
          rejectedRecords: snapshot.rejected,
          storageBytes: snapshot.storageBytes,
        ),
      );
    } on Failure catch (failure) {
      _emit(
        state.copyWith(
          toast: _toast(failure.message, OfflineSyncToastType.error),
        ),
      );
    }
  }

  Future<void> clearAllRejectedRecords() async {
    try {
      final snapshot = await _queue.clearRejectedRecords();
      _emit(
        state.copyWith(
          pendingRecords: snapshot.pending,
          rejectedRecords: snapshot.rejected,
          storageBytes: snapshot.storageBytes,
        ),
      );
    } on Failure catch (failure) {
      _emit(
        state.copyWith(
          toast: _toast(failure.message, OfflineSyncToastType.error),
        ),
      );
    }
  }

  /// Clears in-memory state on sign-out without deleting the signed-out
  /// account's isolated disk queue (SRS 2.a1: no captured record is lost).
  void reset() {
    _cancelRequested = true;
    _emit(const OfflineSyncState());
  }

  void _watchConnectivity() {
    if (_connectivitySub != null) return;
    _connectivitySub = _networkInfo.onConnectivityChanged.listen((isOnline) {
      final wasOnline = state.isOnline;
      if (wasOnline != isOnline) {
        _emit(
          state.copyWith(
            isOnline: isOnline,
            isBannerPostponed: isOnline ? false : state.isBannerPostponed,
          ),
        );
      }
      if (!wasOnline && isOnline && _initialized) {
        unawaited(_onRegainedConnectivity());
      }
    }, onError: (Object _) {});
  }

  Future<void> _onRegainedConnectivity() async {
    final snapshot = await _safeLoadSnapshot();
    _emit(
      state.copyWith(
        isOnline: true,
        pendingRecords: snapshot.pending,
        rejectedRecords: snapshot.rejected,
        knownSessionIds: snapshot.knownSessionIds,
        storageBytes: snapshot.storageBytes,
        remainingCount: snapshot.pending.length,
        isBannerPostponed: false,
      ),
    );
    if (snapshot.pending.isNotEmpty) {
      await syncNow(triggeredAutomatically: true);
    } else if (snapshot.knownSessionIds.isNotEmpty) {
      await refreshConflicts();
    }
  }

  Future<bool> _safeIsConnected() async {
    try {
      return await _networkInfo.isConnected;
    } catch (_) {
      return state.isOnline;
    }
  }

  Future<OfflineSyncLocalSnapshot> _safeLoadSnapshot() async {
    try {
      return await _queue.load();
    } catch (_) {
      return const OfflineSyncLocalSnapshot();
    }
  }

  void _emitSyncError(
    String message, {
    required OfflineSyncLocalSnapshot snapshot,
    Duration? elapsed,
    bool? isOnline,
  }) {
    _emit(
      state.copyWith(
        status: OfflineSyncStatus.error,
        isOnline: isOnline ?? state.isOnline,
        pendingRecords: snapshot.pending,
        rejectedRecords: snapshot.rejected,
        storageBytes: snapshot.storageBytes,
        remainingCount: snapshot.pending.length,
        elapsed: elapsed ?? state.elapsed,
        errorMessage: message,
        canRetryFailed: true,
        toast: _toast(message, OfflineSyncToastType.error),
      ),
    );
  }

  OfflineSyncToast? _buildCompletionToast({
    required OfflineSyncSummary summary,
    required String? inlineWarning,
  }) {
    if (summary.conflicts > 0) {
      return _toast(
        OfflineSyncVi.msg155Conflicts(summary.conflicts),
        OfflineSyncToastType.warning,
      );
    }
    if (summary.syncedCount > 0) {
      return _toast(
        OfflineSyncVi.msg154Synced(summary.syncedCount),
        OfflineSyncToastType.success,
      );
    }
    if (summary.rejected > 0) {
      return _toast(
        OfflineSyncVi.msg156Rejected(summary.rejected),
        OfflineSyncToastType.warning,
      );
    }
    if (inlineWarning != null) {
      return _toast(inlineWarning, OfflineSyncToastType.error);
    }
    return null;
  }

  static OfflineSyncConflict _enrichConflict(
    OfflineSyncConflict conflict, {
    required OfflineSyncRecord? matchedRecord,
    required NavigationSession? session,
    required DateTime resolvedAtUtc,
  }) {
    final itemId = conflict.itemId ?? matchedRecord?.itemId;
    final stopName =
        conflict.stopName ??
        matchedRecord?.stopName ??
        session?.itemById(itemId)?.poiName;
    return conflict.copyWith(
      itineraryId:
          conflict.itineraryId ??
          matchedRecord?.itineraryId ??
          session?.itineraryId,
      stopName: stopName,
      capturedAtUtc: conflict.capturedAtUtc ?? matchedRecord?.capturedAtUtc,
      resolvedAtUtc: conflict.resolvedAtUtc ?? resolvedAtUtc,
    );
  }

  static List<int> _orderedSessionIds(List<OfflineSyncRecord> pending) {
    final oldestBySession = <int, DateTime>{};
    for (final record in pending) {
      final current = oldestBySession[record.sessionId];
      if (current == null || record.capturedAtUtc.isBefore(current)) {
        oldestBySession[record.sessionId] = record.capturedAtUtc;
      }
    }
    final ids = oldestBySession.keys.toList()
      ..sort((a, b) => oldestBySession[a]!.compareTo(oldestBySession[b]!));
    return ids;
  }

  static List<OfflineSyncConflict> _sortedConflicts(
    Iterable<OfflineSyncConflict> values,
  ) {
    final list = values.toList()
      ..sort((a, b) {
        final left = a.capturedAtUtc ?? a.resolvedAtUtc;
        final right = b.capturedAtUtc ?? b.resolvedAtUtc;
        if (left == null && right == null) {
          return a.conflictId.compareTo(b.conflictId);
        }
        if (left == null) return 1;
        if (right == null) return -1;
        return left.compareTo(right);
      });
    return List.unmodifiable(list);
  }

  OfflineSyncToast _toast(String message, OfflineSyncToastType type) =>
      OfflineSyncToast(id: ++_toastCounter, message: message, type: type);

  void _emit(OfflineSyncState next) {
    if (!isClosed) emit(next);
  }

  @override
  Future<void> close() async {
    await _connectivitySub?.cancel();
    await _syncedSessionsController.close();
    return super.close();
  }
}
