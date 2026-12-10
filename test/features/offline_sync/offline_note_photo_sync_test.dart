import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/offline_sync/data/models/offline_sync_dto.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/offline_sync/resources/offline_sync_vi.dart';

void main() {
  group('UC-70 Offline Note & Photo Sync', () {
    test(
      'serializes Note and Photo records to API JSON with version and timestamp',
      () {
        final captured = DateTime.utc(2026, 12, 10, 8, 30, 0);
        final note = OfflineSyncRecord.note(
          clientRecordId: 'note-1',
          sessionId: 42,
          itineraryId: 9,
          capturedAtUtc: captured,
          localVersion: 3,
          itemId: 101,
          stopName: 'Ben Thanh Market',
          itineraryTitle: 'Saigon Day 1',
          noteText: 'Great iced coffee near gate 2',
        );
        final photo = OfflineSyncRecord.photo(
          clientRecordId: 'photo-1',
          sessionId: 42,
          itineraryId: 9,
          capturedAtUtc: captured.add(const Duration(seconds: 5)),
          localVersion: 3,
          itemId: 101,
          photoRef: 'local://photos/trip_42_001.jpg',
        );

        final noteApi = OfflineSyncDto.recordToApiJson(note);
        expect(noteApi['type'], 'Note');
        expect(noteApi['localVersion'], 3);
        expect(noteApi['capturedAtUtc'], '2026-12-10T08:30:00.000Z');
        expect(noteApi['noteText'], 'Great iced coffee near gate 2');
        expect(noteApi['itemId'], 101);

        final photoApi = OfflineSyncDto.recordToApiJson(photo);
        expect(photoApi['type'], 'Photo');
        expect(photoApi['localVersion'], 3);
        expect(photoApi['photoRef'], 'local://photos/trip_42_001.jpg');

        expect(
          OfflineSyncVi.recordTypeLabel(OfflineSyncRecordType.note),
          'Ghi chú chuyến đi',
        );
        expect(
          OfflineSyncVi.recordTypeLabel(OfflineSyncRecordType.photo),
          'Ảnh chụp chuyến đi',
        );
      },
    );

    test('round-trips Note and Photo records through local snapshot JSON', () {
      final captured = DateTime.utc(2026, 12, 10, 9, 0, 0);
      final snapshot = OfflineSyncLocalSnapshot(
        pending: [
          OfflineSyncRecord.note(
            clientRecordId: 'note-2',
            sessionId: 42,
            itineraryId: 9,
            capturedAtUtc: captured,
            localVersion: 2,
            noteText: 'Offline diary entry',
          ),
          OfflineSyncRecord.photo(
            clientRecordId: 'photo-2',
            sessionId: 42,
            itineraryId: 9,
            capturedAtUtc: captured,
            localVersion: 2,
            photoRef: 'file:///storage/trip_02.jpg',
          ),
        ],
        rejected: const [],
        activeBatches: const {},
        storageBytes: 0,
        knownSessionIds: const {42},
      );

      final encoded = OfflineSyncDto.encodeLocalSnapshot(snapshot);
      final decoded = OfflineSyncDto.decodeLocalSnapshot(
        encoded,
        storageBytes: encoded.length,
      );

      expect(decoded.pending, hasLength(2));
      expect(decoded.pending[0].type, OfflineSyncRecordType.note);
      expect(decoded.pending[0].noteText, 'Offline diary entry');
      expect(decoded.pending[1].type, OfflineSyncRecordType.photo);
      expect(decoded.pending[1].photoRef, 'file:///storage/trip_02.jpg');
    });

    test('rejects empty Note or Photo payloads at entity construction', () {
      final now = DateTime.utc(2026, 12, 10, 10, 0, 0);
      expect(
        () => OfflineSyncRecord.note(
          clientRecordId: 'note-bad',
          sessionId: 1,
          itineraryId: 1,
          capturedAtUtc: now,
          noteText: '   ',
        ),
        throwsArgumentError,
      );
      expect(
        () => OfflineSyncRecord.photo(
          clientRecordId: 'photo-bad',
          sessionId: 1,
          itineraryId: 1,
          capturedAtUtc: now,
          photoRef: '',
        ),
        throwsArgumentError,
      );
    });
  });
}
