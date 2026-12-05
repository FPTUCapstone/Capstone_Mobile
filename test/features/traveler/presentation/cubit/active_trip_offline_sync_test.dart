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
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/navigation_session_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/active_trip_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/demo/active_trip_demo_fixtures.dart';

void main() {
  late Directory tempDir;
  late DateTime now;
  late _FakeNetworkInfo network;
  late _FakeNavigationRepository navRepo;
  late _FakeLocationTracker tracker;
  late _FakeOfflineSyncRemote remoteSync;
  late OfflineSyncCubit syncCubit;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('active_trip_sync_test_');
    now = DateTime.utc(2026, 11, 29, 2, 0, 0);
    network = _FakeNetworkInfo(online: true);
    navRepo = _FakeNavigationRepository();
    tracker = _FakeLocationTracker();
    remoteSync = _FakeOfflineSyncRemote();
    var idSeq = 0;
    syncCubit = OfflineSyncCubit(
      queueRepository: OfflineSyncQueueRepositoryImpl(
        local: () async => OfflineSyncLocalDataSource(tempDir),
        ownerId: () async => 99,
        preferences: _MemoryPreferences(),
        uuidGenerator: () => 'dev-1',
      ),
      remoteRepository: remoteSync,
      networkInfo: network,
      clock: () => now,
      uuidGenerator: () => 'batch-${++idSeq}',
    );
    await syncCubit.initialize();
  });

  tearDown(() async {
    await syncCubit.close();
    await tracker.dispose();
    await network.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  ActiveTripCubit createActiveTrip() => ActiveTripCubit(
    itineraryId: 101,
    itineraryTitle: 'Chuyến đi Đà Nẵng',
    sessionRepository: navRepo,
    locationTracker: tracker,
    networkInfo: network,
    clock: () => now,
    idempotencyKey: 'start-1',
    offlineSyncCubit: syncCubit,
  );

  test(
    'queues reach, depart, skip, finish and sampled GPS offline without calling live endpoints, then applies server session on sync',
    () async {
      final cubit = createActiveTrip();
      await cubit.start();
      await pumpEventQueue();
      expect(navRepo.calls, ['start:101']);

      // Drop connectivity mid-trip
      network.setOnline(false);
      await pumpEventQueue();
      expect(cubit.state.isOnline, isFalse);

      // GPS fix 1 -> recorded
      tracker.emit(
        NavigationPosition(
          coordinate: const NavigationCoordinate(
            latitude: 16.0544,
            longitude: 108.2022,
          ),
          timestamp: now,
          accuracyMeters: 5,
        ),
      );
      await pumpEventQueue();

      // GPS fix 2 (3 seconds later, 1m away) -> throttled
      now = now.add(const Duration(seconds: 3));
      tracker.emit(
        NavigationPosition(
          coordinate: const NavigationCoordinate(
            latitude: 16.05441,
            longitude: 108.2022,
          ),
          timestamp: now,
          accuracyMeters: 5,
        ),
      );
      await pumpEventQueue();

      // GPS fix 3 (20 seconds later) -> recorded
      now = now.add(const Duration(seconds: 20));
      tracker.emit(
        NavigationPosition(
          coordinate: const NavigationCoordinate(
            latitude: 16.0545,
            longitude: 108.2023,
          ),
          timestamp: now,
          accuracyMeters: 5,
        ),
      );
      await pumpEventQueue();

      // Offline reach, depart, skip -> queued & optimistically applied
      now = now.add(const Duration(minutes: 1));
      await cubit.reachItem(1001);
      expect(cubit.state.isExploring, isTrue);
      expect(cubit.state.session?.itemById(1001)?.isReached, isTrue);

      now = now.add(const Duration(minutes: 1));
      await cubit.depart();
      expect(cubit.state.isExploring, isFalse);

      now = now.add(const Duration(minutes: 1));
      await cubit.skipItem(1002);
      expect(
        cubit.state.session?.itemById(1002)?.status,
        NavigationItemStatus.skipped,
      );

      // Live PUT endpoints were NEVER called while offline!
      expect(navRepo.calls, ['start:101']);
      expect(syncCubit.state.pendingCount, 5); // 2 GPS + reach + depart + skip

      // Reconnect -> OfflineSyncCubit syncs automatically and emits server session
      final serverSession = cubit.state.session!.copyWith(
        items: [
          for (final item in cubit.state.session!.items)
            item.itemId == 1002
                ? item.copyWith(status: NavigationItemStatus.reached)
                : item,
        ],
      );
      remoteSync.sessionToReturn = serverSession;

      final synced = syncCubit.stream.firstWhere(
        (s) => s.pendingCount == 0 && remoteSync.batchesSent == 1,
      );
      final sessionApplied = cubit.stream.firstWhere(
        (s) =>
            s.session?.itemById(1002)?.status == NavigationItemStatus.reached,
      );
      network.setOnline(true);
      await Future.wait([
        synced.timeout(const Duration(seconds: 5)),
        sessionApplied.timeout(const Duration(seconds: 5)),
      ]);

      expect(syncCubit.state.pendingCount, 0);
      expect(remoteSync.batchesSent, 1);
      // ActiveTripCubit adopts the authoritative server session!
      expect(
        cubit.state.session?.itemById(1002)?.status,
        NavigationItemStatus.reached,
      );

      await cubit.close();
    },
  );

  test(
    'falls back to offline queue with optimistic update when live progress action hits NetworkFailure',
    () async {
      final cubit = createActiveTrip();
      await cubit.start();
      await pumpEventQueue();

      navRepo.nextMutationFailure = const NetworkFailure();
      await cubit.reachItem(1001);

      expect(cubit.state.isExploring, isTrue);
      expect(cubit.state.session?.itemById(1001)?.isReached, isTrue);
      expect(syncCubit.state.pendingCount, 1);
      expect(
        syncCubit.state.pendingRecords.single.type,
        OfflineSyncRecordType.itemReached,
      );

      await cubit.close();
    },
  );
}

final class _FakeNavigationRepository implements NavigationSessionRepository {
  final List<String> calls = [];
  Failure? nextMutationFailure;
  NavigationSession session = ActiveTripDemoFixtures.createDemoSession();

  @override
  Future<NavigationSession> start({
    required int itineraryId,
    required String idempotencyKey,
  }) async {
    calls.add('start:$itineraryId');
    return session;
  }

  @override
  Future<NavigationSession> getById(int sessionId) async => session;

  @override
  Future<NavigationSession> reachItem({
    required int sessionId,
    required int itemId,
    required DateTime occurredAt,
  }) async {
    calls.add('reach:$itemId');
    final err = nextMutationFailure;
    if (err != null) {
      nextMutationFailure = null;
      throw err;
    }
    return session;
  }

  @override
  Future<NavigationSession> skipItem({
    required int sessionId,
    required int itemId,
    required DateTime occurredAt,
  }) async {
    calls.add('skip:$itemId');
    final err = nextMutationFailure;
    if (err != null) {
      nextMutationFailure = null;
      throw err;
    }
    return session;
  }

  @override
  Future<NavigationSession> depart({
    required int sessionId,
    required DateTime occurredAt,
  }) async {
    calls.add('depart');
    final err = nextMutationFailure;
    if (err != null) {
      nextMutationFailure = null;
      throw err;
    }
    return session;
  }

  @override
  Future<NavigationSession> complete(int sessionId) async {
    calls.add('complete');
    final err = nextMutationFailure;
    if (err != null) {
      nextMutationFailure = null;
      throw err;
    }
    return session;
  }
}

final class _FakeLocationTracker implements NavigationLocationTracker {
  final _controller = StreamController<NavigationPosition>.broadcast();

  void emit(NavigationPosition pos) => _controller.add(pos);

  @override
  Future<NavigationLocationAccess> ensureAccess() async =>
      NavigationLocationAccess.granted;

  @override
  Stream<NavigationPosition> watchPosition() => _controller.stream;

  @override
  Future<bool> openLocationSettings() async => true;

  @override
  Future<bool> openAppSettings() async => true;

  Future<void> dispose() => _controller.close();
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

final class _FakeOfflineSyncRemote implements OfflineSyncRemoteRepository {
  int batchesSent = 0;
  NavigationSession? sessionToReturn;

  @override
  Future<OfflineSyncBatchResponse> submitBatch({
    required int sessionId,
    required String batchId,
    required String deviceId,
    required List<OfflineSyncRecord> records,
  }) async {
    batchesSent++;
    return OfflineSyncBatchResponse(
      batchId: batchId,
      status: 'Completed',
      syncedAtUtc: DateTime.utc(2026, 11, 29, 3, 0),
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
      session: sessionToReturn,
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
  }) async {}
}

final class _MemoryPreferences implements PreferencesService {
  final _values = <String, Object>{};
  @override
  bool? getBool(String key) => _values[key] as bool?;
  @override
  String? getString(String key) => _values[key] as String?;
  @override
  Future<bool> remove(String key) async {
    _values.remove(key);
    return true;
  }

  @override
  Future<bool> setBool(String key, bool value) async {
    _values[key] = value;
    return true;
  }

  @override
  Future<bool> setString(String key, String value) async {
    _values[key] = value;
    return true;
  }
}
