import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_cubit.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/pages/offline_sync_page.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/widgets/offline_sync_banner.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';

void main() {
  late _InMemoryQueueRepository queueRepo;
  late _FakeRemote remote;
  late _FakeNetwork network;
  late OfflineSyncCubit cubit;
  final now = DateTime.utc(2026, 11, 29, 9, 0);

  setUp(() async {
    queueRepo = _InMemoryQueueRepository();
    remote = _FakeRemote();
    network = _FakeNetwork(online: true);
    var idSeq = 0;
    cubit = OfflineSyncCubit(
      queueRepository: queueRepo,
      remoteRepository: remote,
      networkInfo: network,
      clock: () => now,
      uuidGenerator: () => 'batch-${++idSeq}',
    );
    await cubit.initialize();
  });

  tearDown(() async {
    await cubit.close();
    await network.dispose();
  });

  Widget wrap(Widget child) => MaterialApp(theme: AppTheme.light, home: child);

  testWidgets(
    'OfflineSyncBanner shows pending count, Sync Now, Later, and opens details',
    (tester) async {
      await cubit.enqueueRecord(
        OfflineSyncRecord.itemReached(
          clientRecordId: 'ui-1',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: now,
          itemId: 8812,
          stopName: 'Cầu Rồng',
        ),
      );
      var opened = false;

      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: OfflineSyncBanner(
              cubit: cubit,
              onOpenDetails: () => opened = true,
            ),
          ),
        ),
      );

      expect(find.text(OfflineSyncVi.bannerPendingOnline(1)), findsOneWidget);
      expect(find.text(OfflineSyncVi.syncNow), findsOneWidget);
      expect(find.text(OfflineSyncVi.later), findsOneWidget);

      await tester.tap(find.text(OfflineSyncVi.later));
      await tester.pump();
      expect(cubit.state.isBannerPostponed, isTrue);

      await tester.tap(find.byKey(const Key('offline_sync_banner_card')));
      await tester.pump();
      expect(opened, isTrue);
    },
  );

  testWidgets(
    'OfflineSyncPage renders MSG128 empty state when no pending/conflict/rejected records exist',
    (tester) async {
      await tester.pumpWidget(wrap(OfflineSyncPage(cubit: cubit)));
      await tester.pumpAndSettle();

      expect(find.text(OfflineSyncVi.screenTitle), findsOneWidget);
      expect(find.text(OfflineSyncVi.msg128Empty), findsOneWidget);
    },
  );

  testWidgets(
    'OfflineSyncPage renders summary, conflict review with acknowledge, and rejected records (PC-05)',
    (tester) async {
      await cubit.enqueueRecord(
        OfflineSyncRecord.itemSkipped(
          clientRecordId: 'c-1',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: now,
          itemId: 8813,
          stopName: 'Bãi biển Mỹ Khê',
        ),
      );
      await cubit.enqueueRecord(
        OfflineSyncRecord.itemReached(
          clientRecordId: 'rej-1',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: now,
          itemId: 9999,
          stopName: 'Điểm đã xóa',
        ),
      );

      remote.nextResponse = OfflineSyncBatchResponse(
        batchId: 'b-1',
        status: 'Completed',
        syncedAtUtc: now,
        summary: const OfflineSyncSummary(
          total: 2,
          applied: 0,
          replayed: 0,
          conflicts: 1,
          rejected: 1,
        ),
        results: [
          const OfflineSyncRecordResult(
            index: 0,
            clientRecordId: 'c-1',
            rawType: 'ItemSkipped',
            type: OfflineSyncRecordType.itemSkipped,
            outcome: OfflineSyncOutcome.conflict,
            conflict: OfflineSyncConflict(
              conflictId: 991,
              sessionId: 501,
              clientRecordId: 'c-1',
              type: OfflineSyncRecordType.itemSkipped,
              rawType: 'ItemSkipped',
              itemId: 8813,
              field: 'ItemStatus',
              localValue: 'Skipped',
              serverValue: 'Reached',
              appliedValue: 'Reached',
            ),
          ),
          const OfflineSyncRecordResult(
            index: 1,
            clientRecordId: 'rej-1',
            rawType: 'ItemReached',
            type: OfflineSyncRecordType.itemReached,
            outcome: OfflineSyncOutcome.rejected,
            reasonCode: OfflineSyncReasonCodes.itemNotInSnapshot,
          ),
        ],
      );

      await cubit.syncNow();

      int? viewedItineraryId;
      await tester.pumpWidget(
        wrap(
          OfflineSyncPage(
            cubit: cubit,
            onViewTrip: (id) => viewedItineraryId = id,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Conflict card & MSG156 rejected section visible
      expect(find.text('Bãi biển Mỹ Khê'), findsOneWidget);
      expect(find.text(OfflineSyncVi.msg156Rejected(1)), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Điểm đã xóa'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Điểm đã xóa'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text(OfflineSyncVi.acknowledge),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(OfflineSyncVi.acknowledge));
      await tester.pumpAndSettle();
      expect(remote.acked, [(501, 991)]);
      expect(cubit.state.unacknowledgedConflicts, isEmpty);

      // View Trip button navigates to itinerary 91
      await tester.tap(find.text(OfflineSyncVi.viewTrip));
      await tester.pump();
      expect(viewedItineraryId, 91);
    },
  );

  testWidgets(
    'OfflineSyncPage shows Retry Failed Records button after MSG127 system failure',
    (tester) async {
      await cubit.enqueueRecord(
        OfflineSyncRecord.departed(
          clientRecordId: 'err-1',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: now,
        ),
      );
      remote.nextError = const ServerFailure(OfflineSyncVi.msg127SystemFailure);
      await cubit.syncNow();

      await tester.pumpWidget(wrap(OfflineSyncPage(cubit: cubit)));
      await tester.pumpAndSettle();

      expect(find.text(OfflineSyncVi.msg127SystemFailure), findsOneWidget);
      expect(find.text(OfflineSyncVi.retryFailed), findsWidgets);

      remote.nextError = null;
      await tester.tap(find.text(OfflineSyncVi.retryFailed).first);
      await tester.pumpAndSettle();
      expect(cubit.state.pendingCount, 0);
    },
  );
}

final class _InMemoryQueueRepository implements OfflineSyncQueueRepository {
  OfflineSyncLocalSnapshot _snapshot = const OfflineSyncLocalSnapshot();

  @override
  Future<OfflineSyncLocalSnapshot> load() async => _snapshot;

  @override
  Future<OfflineSyncLocalSnapshot> enqueue(OfflineSyncRecord record) async {
    _snapshot = OfflineSyncLocalSnapshot(
      pending: [..._snapshot.pending, record],
      rejected: _snapshot.rejected,
      activeBatches: _snapshot.activeBatches,
      storageBytes: (_snapshot.pending.length + 1) * 128,
      knownSessionIds: {..._snapshot.knownSessionIds, record.sessionId},
    );
    return _snapshot;
  }

  @override
  Future<OfflineSyncLocalSnapshot> saveActiveBatch(
    OfflineSyncPendingBatch batch,
  ) async {
    _snapshot = OfflineSyncLocalSnapshot(
      pending: _snapshot.pending,
      rejected: _snapshot.rejected,
      activeBatches: {..._snapshot.activeBatches, batch.sessionId: batch},
      storageBytes: _snapshot.storageBytes,
      knownSessionIds: {..._snapshot.knownSessionIds, batch.sessionId},
    );
    return _snapshot;
  }

  @override
  Future<OfflineSyncLocalSnapshot> clearActiveBatch(int sessionId) async {
    final next = Map<int, OfflineSyncPendingBatch>.from(_snapshot.activeBatches)
      ..remove(sessionId);
    _snapshot = OfflineSyncLocalSnapshot(
      pending: _snapshot.pending,
      rejected: _snapshot.rejected,
      activeBatches: next,
      storageBytes: _snapshot.storageBytes,
      knownSessionIds: _snapshot.knownSessionIds,
    );
    return _snapshot;
  }

  @override
  Future<OfflineSyncLocalSnapshot> applyBatchOutcomes({
    required int sessionId,
    required Set<String> releasedRecordIds,
    required List<RejectedOfflineRecord> newRejected,
  }) async {
    final removed = {
      ...releasedRecordIds.map((e) => e.toLowerCase()),
      ...newRejected.map((e) => e.record.clientRecordId.toLowerCase()),
    };
    final nextPending = _snapshot.pending
        .where((item) => !removed.contains(item.clientRecordId.toLowerCase()))
        .toList();
    final nextRejected = [..._snapshot.rejected, ...newRejected];
    final nextBatches = Map<int, OfflineSyncPendingBatch>.from(
      _snapshot.activeBatches,
    )..remove(sessionId);
    _snapshot = OfflineSyncLocalSnapshot(
      pending: nextPending,
      rejected: nextRejected,
      activeBatches: nextBatches,
      storageBytes: (nextPending.length + nextRejected.length) * 128,
      knownSessionIds: {..._snapshot.knownSessionIds, sessionId},
    );
    return _snapshot;
  }

  @override
  Future<OfflineSyncLocalSnapshot> rejectSessionRecords({
    required int sessionId,
    required String reasonCode,
    required DateTime rejectedAtUtc,
  }) async => _snapshot;

  @override
  Future<OfflineSyncLocalSnapshot> dismissRejectedRecord(
    String clientRecordId,
  ) async {
    _snapshot = OfflineSyncLocalSnapshot(
      pending: _snapshot.pending,
      rejected: _snapshot.rejected
          .where((e) => e.record.clientRecordId != clientRecordId)
          .toList(),
      activeBatches: _snapshot.activeBatches,
      storageBytes: _snapshot.storageBytes,
      knownSessionIds: _snapshot.knownSessionIds,
    );
    return _snapshot;
  }

  @override
  Future<OfflineSyncLocalSnapshot> clearRejectedRecords() async {
    _snapshot = OfflineSyncLocalSnapshot(
      pending: _snapshot.pending,
      rejected: const [],
      activeBatches: _snapshot.activeBatches,
      storageBytes: _snapshot.storageBytes,
      knownSessionIds: _snapshot.knownSessionIds,
    );
    return _snapshot;
  }

  @override
  Future<String> getOrCreateDeviceId() async => 'dev-ui';
}

final class _FakeRemote implements OfflineSyncRemoteRepository {
  OfflineSyncBatchResponse? nextResponse;
  Object? nextError;
  final List<(int, int)> acked = [];

  @override
  Future<OfflineSyncBatchResponse> submitBatch({
    required int sessionId,
    required String batchId,
    required String deviceId,
    required List<OfflineSyncRecord> records,
  }) async {
    if (nextError != null) throw nextError!;
    final preset = nextResponse;
    if (preset != null) {
      nextResponse = null;
      return preset;
    }
    return OfflineSyncBatchResponse(
      batchId: batchId,
      status: 'Completed',
      syncedAtUtc: DateTime.utc(2026, 11, 29, 9, 0),
      summary: OfflineSyncSummary(
        total: records.length,
        applied: records.length,
      ),
      results: [
        for (var i = 0; i < records.length; i++)
          OfflineSyncRecordResult(
            index: i,
            clientRecordId: records[i].clientRecordId,
            rawType: records[i].type.wireName,
            type: records[i].type,
            outcome: OfflineSyncOutcome.applied,
          ),
      ],
    );
  }

  @override
  Future<List<OfflineSyncConflict>> listConflicts({
    required int sessionId,
    bool includeAcknowledged = false,
  }) async => const [];

  @override
  Future<void> acknowledgeConflict({
    required int sessionId,
    required int conflictId,
  }) async {
    acked.add((sessionId, conflictId));
  }
}

final class _FakeNetwork implements NetworkInfo {
  _FakeNetwork({required bool online}) : _online = online;
  final bool _online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> get isConnected async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<void> dispose() => _controller.close();
}
