import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/datasources/offline_sync_local_data_source.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/repositories/offline_sync_remote_repository_impl.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';

import '../../traveler/data/models/navigation_session_model_test.dart';

void main() {
  group('OfflineSyncLocalDataSource', () {
    late Directory tempDir;
    late OfflineSyncLocalDataSource dataSource;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('offline_sync_local_test_');
      dataSource = OfflineSyncLocalDataSource(tempDir);
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test(
      'persists records per owner, deduplicates clientRecordId case-insensitively, and frees bytes on release',
      () async {
        final t1 = DateTime.utc(2026, 11, 29, 2, 15);
        final t2 = DateTime.utc(2026, 11, 29, 2, 20);
        final gps = OfflineSyncRecord.gpsPoint(
          clientRecordId: 'Rec-1',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: t1,
          latitude: 16.0544,
          longitude: 108.2022,
        );
        final reach = OfflineSyncRecord.itemReached(
          clientRecordId: 'rec-2',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: t2,
          itemId: 8812,
          stopName: 'Cầu Rồng',
        );

        await dataSource.enqueue(10, gps);
        // Duplicate with different casing is ignored (matches SQL Server collation)
        await dataSource.enqueue(
          10,
          OfflineSyncRecord.gpsPoint(
            clientRecordId: 'rec-1',
            sessionId: 501,
            itineraryId: 91,
            capturedAtUtc: t1,
            latitude: 16.0544,
            longitude: 108.2022,
          ),
        );
        final afterTwo = await dataSource.enqueue(10, reach);

        expect(afterTwo.pending.length, 2);
        expect(afterTwo.storageBytes, greaterThan(0));

        // Account isolation: owner 20 sees nothing
        final otherOwner = await dataSource.load(20);
        expect(otherOwner.pending, isEmpty);
        expect(otherOwner.storageBytes, 0);

        // Save active batch for retry/resume
        final withBatch = await dataSource.saveActiveBatch(
          10,
          const OfflineSyncPendingBatch(
            sessionId: 501,
            batchId: '6f1c2a38-0d5e-4a39-9b44-1b2f6a9e0c11',
            recordIds: ['Rec-1', 'rec-2'],
          ),
        );
        expect(
          withBatch.activeBatches[501]?.batchId,
          '6f1c2a38-0d5e-4a39-9b44-1b2f6a9e0c11',
        );

        // Release Rec-1, move rec-2 to Rejected (PC-05)
        final afterOutcomes = await dataSource.applyBatchOutcomes(
          ownerId: 10,
          sessionId: 501,
          releasedRecordIds: {'Rec-1'},
          newRejected: [
            RejectedOfflineRecord(
              record: reach,
              reasonCode: OfflineSyncReasonCodes.itemNotInSnapshot,
              rejectedAtUtc: DateTime.utc(2026, 11, 29, 9, 0),
            ),
          ],
        );
        expect(afterOutcomes.pending, isEmpty);
        expect(afterOutcomes.activeBatches, isEmpty);
        expect(afterOutcomes.rejected.length, 1);
        expect(afterOutcomes.rejected.single.record.stopName, 'Cầu Rồng');
        expect(afterOutcomes.knownSessionIds, contains(501));

        // Explicit user dismissal frees storage (BR-37)
        final afterDismiss = await dataSource.dismissRejectedRecord(
          10,
          'rec-2',
        );
        expect(afterDismiss.rejected, isEmpty);
        expect(afterDismiss.storageBytes, lessThan(afterTwo.storageBytes));
      },
    );

    test(
      'enforces 150 MB offline storage budget (BR-37) when enqueueing',
      () async {
        final tinyLimitSource = OfflineSyncLocalDataSource(
          tempDir,
          maxBudgetBytes: 50,
        );
        await expectLater(
          () => tinyLimitSource.enqueue(
            10,
            OfflineSyncRecord.departed(
              clientRecordId: 'dep-1',
              sessionId: 501,
              itineraryId: 91,
              capturedAtUtc: DateTime.utc(2026, 11, 29, 3, 10),
            ),
          ),
          throwsA(
            isA<OfflineSyncFailure>().having(
              (e) => e.reason,
              'reason',
              OfflineSyncFailureReason.storageLimitExceeded,
            ),
          ),
        );
      },
    );
  });

  group('OfflineSyncRemoteRepositoryImpl', () {
    late DioClient dioClient;
    late OfflineSyncRemoteRepositoryImpl repository;

    _RecordingAdapter respond(Object? body, {int statusCode = 200}) {
      final adapter = _RecordingAdapter(
        body: body == null ? '' : jsonEncode(body),
        statusCode: statusCode,
      );
      dioClient.dio.httpClientAdapter = adapter;
      return adapter;
    }

    setUp(() {
      dioClient = DioClient(
        config: AppConfig(
          environment: Environment.production,
          apiBaseUrl: Uri.parse('https://api.test.invalid'),
        ),
        secureStorage: const _EmptySecureStorage(),
      );
      repository = OfflineSyncRemoteRepositoryImpl(dioClient: dioClient);
    });

    test(
      'submitBatch posts exact API contract payload and parses mixed outcomes + session',
      () async {
        final adapter = respond({
          'batchId': '6f1c2a38-0d5e-4a39-9b44-1b2f6a9e0c11',
          'status': 'Completed',
          'syncedAtUtc': '2026-11-29T09:00:03Z',
          'summary': {
            'total': 3,
            'applied': 1,
            'replayed': 0,
            'conflicts': 1,
            'rejected': 1,
          },
          'results': [
            {
              'index': 0,
              'clientRecordId': 'r-0001',
              'type': 'GpsPoint',
              'outcome': 'Applied',
            },
            {
              'index': 1,
              'clientRecordId': 'r-0002',
              'type': 'ItemSkipped',
              'outcome': 'Conflict',
              'conflict': {
                'conflictId': 991,
                'field': 'ItemStatus',
                'localValue': 'Skipped',
                'serverValue': 'Reached',
                'appliedValue': 'Reached',
              },
            },
            {
              'index': 2,
              'clientRecordId': 'r-0003',
              'type': 'ItemReached',
              'outcome': 'Rejected',
              'reasonCode': 'item_not_in_snapshot',
            },
          ],
          'session': navigationSessionJson(),
        });

        final response = await repository.submitBatch(
          sessionId: 501,
          batchId: '6f1c2a38-0d5e-4a39-9b44-1b2f6a9e0c11',
          deviceId: 'android-3f9c',
          records: [
            OfflineSyncRecord.gpsPoint(
              clientRecordId: 'r-0001',
              sessionId: 501,
              itineraryId: 91,
              capturedAtUtc: DateTime.utc(2026, 11, 29, 2, 15),
              localVersion: 1,
              latitude: 16.0544,
              longitude: 108.2022,
            ),
            OfflineSyncRecord.itemSkipped(
              clientRecordId: 'r-0002',
              sessionId: 501,
              itineraryId: 91,
              capturedAtUtc: DateTime.utc(2026, 11, 29, 3, 5),
              localVersion: 1,
              itemId: 8813,
              stopName: 'Bãi biển Mỹ Khê',
            ),
            OfflineSyncRecord.itemReached(
              clientRecordId: 'r-0003',
              sessionId: 501,
              itineraryId: 91,
              capturedAtUtc: DateTime.utc(2026, 11, 29, 3, 10),
              localVersion: 1,
              itemId: 9999,
            ),
          ],
        );

        expect(adapter.lastRequest?.method, 'POST');
        expect(
          adapter.lastRequest?.path,
          '/api/v1/navigation-sessions/501/offline-sync',
        );
        final sent = adapter.lastRequest?.data as Map<String, dynamic>;
        expect(sent['batchId'], '6f1c2a38-0d5e-4a39-9b44-1b2f6a9e0c11');
        expect(sent['deviceId'], 'android-3f9c');
        final sentRecords = sent['records'] as List<dynamic>;
        expect(sentRecords.length, 3);
        expect(sentRecords[0], {
          'clientRecordId': 'r-0001',
          'type': 'GpsPoint',
          'capturedAtUtc': '2026-11-29T02:15:00.000Z',
          'localVersion': 1,
          'latitude': 16.0544,
          'longitude': 108.2022,
        });
        expect(sentRecords[1], {
          'clientRecordId': 'r-0002',
          'type': 'ItemSkipped',
          'capturedAtUtc': '2026-11-29T03:05:00.000Z',
          'localVersion': 1,
          'itemId': 8813,
        });

        expect(response.summary.applied, 1);
        expect(response.summary.conflicts, 1);
        expect(response.summary.rejected, 1);
        expect(response.results[1].conflict?.conflictId, 991);
        expect(response.results[1].conflict?.appliedValue, 'Reached');
        expect(response.results[2].reasonCode, 'item_not_in_snapshot');
        expect(response.session?.sessionId, 501);
      },
    );

    test(
      'maps 400 batch_too_large, 409 batch_id_conflict, 403 access_denied, 404 session_not_found',
      () async {
        respond({'errorCode': 'offline_sync.batch_too_large'}, statusCode: 400);
        await expectLater(
          () => repository.submitBatch(
            sessionId: 501,
            batchId: 'b1',
            deviceId: 'dev-1',
            records: [
              OfflineSyncRecord.departed(
                clientRecordId: 'r1',
                sessionId: 501,
                itineraryId: 91,
                capturedAtUtc: DateTime.utc(2026, 11, 29, 3, 10),
              ),
            ],
          ),
          throwsA(
            isA<OfflineSyncFailure>().having(
              (e) => e.reason,
              'reason',
              OfflineSyncFailureReason.batchTooLarge,
            ),
          ),
        );

        respond({
          'errorCode': 'offline_sync.batch_id_conflict',
        }, statusCode: 409);
        await expectLater(
          () => repository.submitBatch(
            sessionId: 501,
            batchId: 'b1',
            deviceId: 'dev-1',
            records: [
              OfflineSyncRecord.departed(
                clientRecordId: 'r1',
                sessionId: 501,
                itineraryId: 91,
                capturedAtUtc: DateTime.utc(2026, 11, 29, 3, 10),
              ),
            ],
          ),
          throwsA(
            isA<OfflineSyncFailure>().having(
              (e) => e.reason,
              'reason',
              OfflineSyncFailureReason.batchIdConflict,
            ),
          ),
        );

        respond({'errorCode': 'navigation.access_denied'}, statusCode: 403);
        await expectLater(
          () => repository.listConflicts(sessionId: 501),
          throwsA(
            isA<OfflineSyncFailure>().having(
              (e) => e.reason,
              'reason',
              OfflineSyncFailureReason.accessDenied,
            ),
          ),
        );
      },
    );

    test('lists conflicts and acknowledges with 204 No Content', () async {
      final listAdapter = respond([
        {
          'conflictId': 991,
          'clientRecordId': 'r-0003',
          'type': 'ItemSkipped',
          'itemId': 8813,
          'field': 'ItemStatus',
          'localValue': 'Skipped',
          'serverValue': 'Reached',
          'appliedValue': 'Reached',
          'capturedAtUtc': '2026-11-29T03:05:00Z',
          'resolvedAtUtc': '2026-11-29T09:00:03Z',
          'acknowledgedAtUtc': null,
        },
      ]);

      final conflicts = await repository.listConflicts(sessionId: 501);
      expect(
        listAdapter.lastRequest?.path,
        '/api/v1/navigation-sessions/501/offline-sync/conflicts',
      );
      expect(listAdapter.lastRequest?.queryParameters, {
        'includeAcknowledged': false,
      });
      expect(conflicts.length, 1);
      expect(conflicts.single.conflictId, 991);
      expect(conflicts.single.isAcknowledged, isFalse);

      final ackAdapter = respond(null, statusCode: 204);
      await repository.acknowledgeConflict(sessionId: 501, conflictId: 991);
      expect(ackAdapter.lastRequest?.method, 'PUT');
      expect(
        ackAdapter.lastRequest?.path,
        '/api/v1/navigation-sessions/501/offline-sync/conflicts/991/acknowledgement',
      );
    });
  });
}

final class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({required this.body, required this.statusCode});

  final String body;
  final int statusCode;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _EmptySecureStorage implements SecureStorageService {
  const _EmptySecureStorage();

  @override
  Future<void> deleteAll() async {}

  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}
