import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/core/storage/preferences_service.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/datasources/offline_sync_local_data_source.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/repositories/offline_sync_queue_repository_impl.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/repositories/offline_sync_repository.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_cubit.dart';
import 'package:trip_mate_mobile/features/offline_sync/presentation/cubit/offline_sync_state.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/demo/active_trip_demo_fixtures.dart';

void main() {
  late Directory tempDir;
  late OfflineSyncQueueRepositoryImpl queueRepo;
  late _FakeRemoteRepository remoteRepo;
  late _FakeNetworkInfo networkInfo;
  late DateTime now;
  late int uuidCounter;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('offline_sync_cubit_test_');
    now = DateTime.utc(2026, 11, 29, 9, 0, 0);
    uuidCounter = 0;
    queueRepo = OfflineSyncQueueRepositoryImpl(
      local: () async => OfflineSyncLocalDataSource(tempDir),
      ownerId: () async => 42,
      preferences: _MemoryPreferencesService(),
      uuidGenerator: () => 'uuid-${++uuidCounter}',
    );
    remoteRepo = _FakeRemoteRepository();
    networkInfo = _FakeNetworkInfo(online: true);
  });

  tearDown(() async {
    await networkInfo.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  OfflineSyncCubit createCubit({Future<bool> Function()? renewSession}) =>
      OfflineSyncCubit(
        queueRepository: queueRepo,
        remoteRepository: remoteRepo,
        networkInfo: networkInfo,
        renewSession: renewSession,
        clock: () => now,
        uuidGenerator: () => 'batch-${++uuidCounter}',
      );

  test(
    'syncs mixed Applied/Replayed/Conflict/Rejected records, releases applied/conflict, keeps rejected (PC-05), and emits synced session',
    () async {
      final cubit = createCubit();
      await cubit.initialize();

      await cubit.enqueueRecord(
        OfflineSyncRecord.gpsPoint(
          clientRecordId: 'r-1',
          sessionId: 9001,
          itineraryId: 101,
          capturedAtUtc: now.subtract(const Duration(minutes: 20)),
          latitude: 16.0544,
          longitude: 108.2022,
        ),
      );
      await cubit.enqueueRecord(
        OfflineSyncRecord.itemSkipped(
          clientRecordId: 'r-2',
          sessionId: 9001,
          itineraryId: 101,
          capturedAtUtc: now.subtract(const Duration(minutes: 10)),
          itemId: 1001,
          stopName: 'Cầu Rồng',
        ),
      );
      await cubit.enqueueRecord(
        OfflineSyncRecord.itemReached(
          clientRecordId: 'r-3',
          sessionId: 9001,
          itineraryId: 101,
          capturedAtUtc: now.subtract(const Duration(minutes: 5)),
          itemId: 9999,
          stopName: 'Điểm cũ',
        ),
      );

      final returnedSession = ActiveTripDemoFixtures.createDemoSession();
      remoteRepo.nextBatchResponse = OfflineSyncBatchResponse(
        batchId: 'batch-1',
        status: 'Completed',
        syncedAtUtc: now,
        summary: const OfflineSyncSummary(
          total: 3,
          applied: 1,
          replayed: 0,
          conflicts: 1,
          rejected: 1,
        ),
        results: [
          const OfflineSyncRecordResult(
            index: 0,
            clientRecordId: 'r-1',
            rawType: 'GpsPoint',
            type: OfflineSyncRecordType.gpsPoint,
            outcome: OfflineSyncOutcome.applied,
          ),
          const OfflineSyncRecordResult(
            index: 1,
            clientRecordId: 'r-2',
            rawType: 'ItemSkipped',
            type: OfflineSyncRecordType.itemSkipped,
            outcome: OfflineSyncOutcome.conflict,
            conflict: OfflineSyncConflict(
              conflictId: 991,
              sessionId: 9001,
              clientRecordId: 'r-2',
              type: OfflineSyncRecordType.itemSkipped,
              rawType: 'ItemSkipped',
              itemId: 1001,
              field: 'ItemStatus',
              localValue: 'Skipped',
              serverValue: 'Reached',
              appliedValue: 'Reached',
            ),
          ),
          const OfflineSyncRecordResult(
            index: 2,
            clientRecordId: 'r-3',
            rawType: 'ItemReached',
            type: OfflineSyncRecordType.itemReached,
            outcome: OfflineSyncOutcome.rejected,
            reasonCode: OfflineSyncReasonCodes.itemNotInSnapshot,
          ),
        ],
        session: returnedSession,
      );

      final syncedSessions = <NavigationSession>[];
      final sub = cubit.syncedSessions.listen(syncedSessions.add);

      await cubit.syncNow();
      await pumpEventQueue();

      expect(cubit.state.status, OfflineSyncStatus.completed);
      expect(cubit.state.pendingRecords, isEmpty);
      expect(cubit.state.rejectedRecords.length, 1);
      expect(cubit.state.rejectedRecords.single.record.clientRecordId, 'r-3');
      expect(cubit.state.unacknowledgedConflicts.length, 1);
      expect(cubit.state.unacknowledgedConflicts.single.stopName, 'Cầu Rồng');
      expect(cubit.state.lastSummary?.applied, 1);
      expect(cubit.state.lastSummary?.conflicts, 1);
      expect(cubit.state.lastSummary?.rejected, 1);
      expect(cubit.state.toast?.message, OfflineSyncVi.msg155Conflicts(1));
      expect(syncedSessions.length, 1);
      expect(syncedSessions.single.sessionId, 9001);

      // Acknowledge the conflict -> calls PUT .../acknowledgement and clears it
      await cubit.acknowledgeConflict(
        cubit.state.unacknowledgedConflicts.single,
      );
      expect(remoteRepo.acknowledgedConflicts, [(9001, 991)]);
      expect(cubit.state.unacknowledgedConflicts, isEmpty);

      await sub.cancel();
      await cubit.close();
    },
  );

  test(
    'chunks >500 records and reuses the exact same batchId when retrying after MSG106 network failure (BR-166)',
    () async {
      final cubit = createCubit();
      await cubit.initialize();

      for (var i = 0; i < 502; i++) {
        await cubit.enqueueRecord(
          OfflineSyncRecord.gpsPoint(
            clientRecordId: 'gps-$i',
            sessionId: 9001,
            itineraryId: 101,
            capturedAtUtc: now.subtract(Duration(seconds: 600 - i)),
            latitude: 16.05 + i * 0.00001,
            longitude: 108.20,
          ),
        );
      }
      expect(cubit.state.pendingCount, 502);

      // First attempt fails with MSG106 network loss
      remoteRepo.nextSubmitError = const NetworkFailure(
        OfflineSyncVi.msg106ConnectionLost,
      );
      await cubit.syncNow();

      expect(cubit.state.status, OfflineSyncStatus.error);
      expect(cubit.state.canRetryFailed, isTrue);
      expect(cubit.state.pendingCount, 502);
      expect(remoteRepo.submittedBatches.length, 1);
      expect(remoteRepo.submittedBatches.first.records.length, 500);
      final firstBatchId = remoteRepo.submittedBatches.first.batchId;

      // Retry succeeds for both chunks (500 + 2); chunk 1 MUST reuse firstBatchId
      remoteRepo.nextSubmitError = null;
      await cubit.syncNow();

      expect(cubit.state.status, OfflineSyncStatus.completed);
      expect(cubit.state.pendingCount, 0);
      expect(remoteRepo.submittedBatches.length, 3);
      expect(remoteRepo.submittedBatches[1].batchId, firstBatchId);
      expect(remoteRepo.submittedBatches[1].records.length, 500);
      expect(remoteRepo.submittedBatches[2].records.length, 2);
      expect(remoteRepo.submittedBatches[2].batchId, isNot(firstBatchId));

      await cubit.close();
    },
  );

  test(
    'retains all pending records on 401 when session refresh fails (SRS 2.a1)',
    () async {
      final cubit = createCubit(renewSession: () async => false);
      await cubit.initialize();
      await cubit.enqueueRecord(
        OfflineSyncRecord.departed(
          clientRecordId: 'dep-1',
          sessionId: 9001,
          itineraryId: 101,
          capturedAtUtc: now,
        ),
      );
      remoteRepo.nextSubmitError = const AuthenticationFailure(
        OfflineSyncVi.msg125SessionExpired,
      );

      await cubit.syncNow();

      expect(cubit.state.status, OfflineSyncStatus.sessionExpired);
      expect(cubit.state.requiresReAuth, isTrue);
      expect(cubit.state.pendingCount, 1);
      expect(cubit.state.rejectedRecords, isEmpty);

      await cubit.close();
    },
  );

  test(
    'moves session records to Rejected Records on 403/404 MSG32 (SRS 5.a1)',
    () async {
      final cubit = createCubit();
      await cubit.initialize();
      await cubit.enqueueRecord(
        OfflineSyncRecord.departed(
          clientRecordId: 'dep-32',
          sessionId: 9001,
          itineraryId: 101,
          capturedAtUtc: now,
        ),
      );
      remoteRepo.nextSubmitError = const OfflineSyncFailure(
        OfflineSyncVi.msg32TripUnavailable,
        reason: OfflineSyncFailureReason.accessDenied,
      );

      await cubit.syncNow();

      expect(cubit.state.pendingCount, 0);
      expect(cubit.state.rejectedRecords.length, 1);
      expect(
        cubit.state.rejectedRecords.single.reasonCode,
        OfflineSyncReasonCodes.sessionUnavailable,
      );
      expect(cubit.state.errorMessage, OfflineSyncVi.msg32TripUnavailable);

      await cubit.close();
    },
  );

  test(
    'shows MSG128 when manually syncing an empty queue and auto-syncs on reconnect after postpone',
    () async {
      networkInfo.setOnline(false);
      final cubit = createCubit();
      await cubit.initialize();

      await cubit.syncNow();
      expect(cubit.state.toast?.message, OfflineSyncVi.msg128Empty);
      expect(remoteRepo.submittedBatches, isEmpty);

      // Enqueue while offline, postpone, then regain connectivity -> auto syncs
      await cubit.enqueueRecord(
        OfflineSyncRecord.departed(
          clientRecordId: 'dep-offline',
          sessionId: 9001,
          itineraryId: 101,
          capturedAtUtc: now,
        ),
      );
      cubit.postponeSync();
      expect(cubit.state.isBannerPostponed, isTrue);

      final synced = cubit.stream.firstWhere(
        (s) => s.status == OfflineSyncStatus.completed && s.pendingCount == 0,
      );
      networkInfo.setOnline(true);
      await synced.timeout(const Duration(seconds: 5));

      expect(cubit.state.isBannerPostponed, isFalse);
      expect(cubit.state.pendingCount, 0);
      expect(remoteRepo.submittedBatches.length, 1);

      await cubit.close();
    },
  );
}

final class _FakeRemoteRepository implements OfflineSyncRemoteRepository {
  final List<
    ({
      int sessionId,
      String batchId,
      String deviceId,
      List<OfflineSyncRecord> records,
    })
  >
  submittedBatches = [];
  final List<(int, int)> acknowledgedConflicts = [];
  OfflineSyncBatchResponse? nextBatchResponse;
  Object? nextSubmitError;
  List<OfflineSyncConflict> conflicts = const [];

  @override
  Future<OfflineSyncBatchResponse> submitBatch({
    required int sessionId,
    required String batchId,
    required String deviceId,
    required List<OfflineSyncRecord> records,
  }) async {
    submittedBatches.add((
      sessionId: sessionId,
      batchId: batchId,
      deviceId: deviceId,
      records: records,
    ));
    if (nextSubmitError != null) throw nextSubmitError!;
    final preset = nextBatchResponse;
    if (preset != null) {
      nextBatchResponse = null;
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
  }) async => conflicts;

  @override
  Future<void> acknowledgeConflict({
    required int sessionId,
    required int conflictId,
  }) async {
    acknowledgedConflicts.add((sessionId, conflictId));
  }
}

final class _FakeNetworkInfo implements NetworkInfo {
  _FakeNetworkInfo({required bool online}) : _online = online;

  bool _online;
  final _controller = StreamController<bool>.broadcast();

  void setOnline(bool value) {
    _online = value;
    _controller.add(value);
  }

  @override
  Future<bool> get isConnected async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<void> dispose() => _controller.close();
}

final class _MemoryPreferencesService implements PreferencesService {
  final _map = <String, Object>{};

  @override
  bool? getBool(String key) => _map[key] as bool?;

  @override
  String? getString(String key) => _map[key] as String?;

  @override
  Future<bool> remove(String key) async {
    _map.remove(key);
    return true;
  }

  @override
  Future<bool> setBool(String key, bool value) async {
    _map[key] = value;
    return true;
  }

  @override
  Future<bool> setString(String key, String value) async {
    _map[key] = value;
    return true;
  }
}
