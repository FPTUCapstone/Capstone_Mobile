import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/services/offline_gps_sampler.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/services/offline_session_optimistic_updater.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';

void main() {
  group('OfflineSyncRecordType & OfflineSyncOutcome wire mapping', () {
    test('maps all seven supported record types with exact case', () {
      expect(OfflineSyncRecordType.gpsPoint.wireName, 'GpsPoint');
      expect(OfflineSyncRecordType.itemReached.wireName, 'ItemReached');
      expect(OfflineSyncRecordType.itemSkipped.wireName, 'ItemSkipped');
      expect(OfflineSyncRecordType.departed.wireName, 'Departed');
      expect(OfflineSyncRecordType.finished.wireName, 'Finished');
      expect(OfflineSyncRecordType.note.wireName, 'Note');
      expect(OfflineSyncRecordType.photo.wireName, 'Photo');

      for (final type in OfflineSyncRecordType.values) {
        expect(OfflineSyncRecordType.fromWire(type.wireName), type);
      }
      expect(OfflineSyncRecordType.fromWire('CheckIn'), isNull);
      expect(OfflineSyncRecordType.fromWire('Unknown'), isNull);
    });

    test('maps all four outcomes with exact case', () {
      expect(OfflineSyncOutcome.applied.wireName, 'Applied');
      expect(OfflineSyncOutcome.replayed.wireName, 'Replayed');
      expect(OfflineSyncOutcome.conflict.wireName, 'Conflict');
      expect(OfflineSyncOutcome.rejected.wireName, 'Rejected');

      for (final outcome in OfflineSyncOutcome.values) {
        expect(OfflineSyncOutcome.fromWire(outcome.wireName), outcome);
      }
      expect(OfflineSyncOutcome.fromWire('Unknown'), isNull);
    });
  });

  group('OfflineSyncRecord validation and invariants', () {
    test('rounds GPS coordinates to 6 decimal places and enforces UTC', () {
      final localTime = DateTime(2026, 11, 29, 9, 15, 0);
      final record = OfflineSyncRecord.gpsPoint(
        clientRecordId: 'gps-1',
        sessionId: 501,
        itineraryId: 91,
        capturedAtUtc: localTime,
        localVersion: 2,
        latitude: 16.0544123456,
        longitude: 108.2022987654,
      );

      expect(record.capturedAtUtc.isUtc, isTrue);
      expect(record.latitude, 16.054412);
      expect(record.longitude, 108.202299);
      expect(record.type, OfflineSyncRecordType.gpsPoint);
      expect(record.localVersion, 2);
    });

    test('rejects invalid GPS ranges or non-positive localVersion', () {
      expect(
        () => OfflineSyncRecord.gpsPoint(
          clientRecordId: 'gps-bad',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: DateTime.utc(2026, 11, 29, 2, 15),
          localVersion: 1,
          latitude: 95.0,
          longitude: 108.2,
        ),
        throwsArgumentError,
      );

      expect(
        () => OfflineSyncRecord.departed(
          clientRecordId: 'dep-bad',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: DateTime.utc(2026, 11, 29, 2, 15),
          localVersion: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('OfflineGpsSampler', () {
    test(
      'accepts first point, throttles nearby/recent fixes, accepts >=15s or >=25m',
      () {
        final sampler = OfflineGpsSampler();
        final t0 = DateTime.utc(2026, 11, 29, 2, 0, 0);
        const origin = NavigationCoordinate(
          latitude: 16.0544,
          longitude: 108.2022,
        );

        expect(
          sampler.shouldRecord(
            sessionId: 501,
            coordinate: origin,
            timestampUtc: t0,
          ),
          isTrue,
        );
        sampler.markRecorded(
          sessionId: 501,
          coordinate: origin,
          timestampUtc: t0,
        );

        // 5 seconds later, 2 meters away -> skipped
        expect(
          sampler.shouldRecord(
            sessionId: 501,
            coordinate: const NavigationCoordinate(
              latitude: 16.05441,
              longitude: 108.2022,
            ),
            timestampUtc: t0.add(const Duration(seconds: 5)),
          ),
          isFalse,
        );

        // 15 seconds later, same spot -> accepted
        expect(
          sampler.shouldRecord(
            sessionId: 501,
            coordinate: origin,
            timestampUtc: t0.add(const Duration(seconds: 15)),
          ),
          isTrue,
        );

        // 3 seconds later, ~111m away -> accepted
        expect(
          sampler.shouldRecord(
            sessionId: 501,
            coordinate: const NavigationCoordinate(
              latitude: 16.0554,
              longitude: 108.2022,
            ),
            timestampUtc: t0.add(const Duration(seconds: 3)),
          ),
          isTrue,
        );

        // Different session -> accepted immediately
        expect(
          sampler.shouldRecord(
            sessionId: 502,
            coordinate: origin,
            timestampUtc: t0.add(const Duration(seconds: 1)),
          ),
          isTrue,
        );
      },
    );
  });

  group('OfflineSessionOptimisticUpdater', () {
    NavigationSession buildSession() {
      final start = DateTime.utc(2026, 11, 29, 1, 0);
      return NavigationSession(
        sessionId: 501,
        itineraryId: 91,
        itineraryVersion: 2,
        state: NavigationSessionState.navigating,
        completionReason: null,
        startedAt: start,
        expiresAt: start.add(const Duration(hours: 12)),
        endedAt: null,
        exploringItemId: null,
        nextItemId: 1001,
        bookingId: 77,
        items: [
          NavigationSessionItem(
            itemId: 1001,
            sequenceNo: 1,
            stopNumber: 1,
            poiId: 10,
            poiName: 'Cầu Rồng',
            latitude: 16.061,
            longitude: 108.227,
            plannedArrival: start.add(const Duration(hours: 1)),
            plannedDeparture: start.add(const Duration(hours: 2)),
            isMandatory: true,
            status: NavigationItemStatus.pending,
            reachedAt: null,
            skippedAt: null,
          ),
          NavigationSessionItem(
            itemId: 1002,
            sequenceNo: 2,
            stopNumber: 2,
            poiId: 11,
            poiName: 'Bà Nà Hills',
            latitude: 15.995,
            longitude: 107.988,
            plannedArrival: start.add(const Duration(hours: 3)),
            plannedDeparture: start.add(const Duration(hours: 4)),
            isMandatory: false,
            status: NavigationItemStatus.pending,
            reachedAt: null,
            skippedAt: null,
          ),
        ],
      );
    }

    test('applies reach, depart, skip, and finish optimistically', () {
      final t1 = DateTime.utc(2026, 11, 29, 2, 0);
      final t2 = DateTime.utc(2026, 11, 29, 2, 30);
      final t3 = DateTime.utc(2026, 11, 29, 3, 0);
      final t4 = DateTime.utc(2026, 11, 29, 4, 0);

      final s0 = buildSession();
      final s1 = OfflineSessionOptimisticUpdater.apply(
        s0,
        OfflineSyncRecord.itemReached(
          clientRecordId: 'r1',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: t1,
          localVersion: 2,
          itemId: 1001,
        ),
      );
      expect(s1.state, NavigationSessionState.exploring);
      expect(s1.exploringItemId, 1001);
      expect(s1.itemById(1001)?.status, NavigationItemStatus.reached);
      expect(s1.itemById(1001)?.reachedAt, t1);
      expect(s1.nextItemId, 1002);
      expect(s1.bookingId, 77);

      final s2 = OfflineSessionOptimisticUpdater.apply(
        s1,
        OfflineSyncRecord.departed(
          clientRecordId: 'r2',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: t2,
          localVersion: 2,
        ),
      );
      expect(s2.state, NavigationSessionState.navigating);
      expect(s2.exploringItemId, isNull);
      expect(s2.nextItemId, 1002);

      final s3 = OfflineSessionOptimisticUpdater.apply(
        s2,
        OfflineSyncRecord.itemSkipped(
          clientRecordId: 'r3',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: t3,
          localVersion: 2,
          itemId: 1002,
        ),
      );
      expect(s3.itemById(1002)?.status, NavigationItemStatus.skipped);
      expect(s3.itemById(1002)?.skippedAt, t3);
      expect(s3.nextItemId, isNull);

      final s4 = OfflineSessionOptimisticUpdater.apply(
        s3,
        OfflineSyncRecord.finished(
          clientRecordId: 'r4',
          sessionId: 501,
          itineraryId: 91,
          capturedAtUtc: t4,
          localVersion: 2,
        ),
      );
      expect(s4.state, NavigationSessionState.completed);
      expect(s4.completionReason, NavigationCompletionReason.routeFinished);
      expect(s4.endedAt, t4);
      expect(s4.exploringItemId, isNull);
    });
  });
}
