import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';

class _Storage implements SecureStorageService {
  String? value;
  @override
  Future<String?> read(String key) async => value;
  @override
  Future<void> write(String key, String data) async {
    value = data;
  }

  @override
  Future<void> delete(String key) async {
    value = null;
  }

  @override
  Future<void> deleteAll() async {
    value = null;
  }
}

const poi = SelectablePoi(
  id: 1,
  name: 'Cầu Rồng',
  latitude: 16,
  longitude: 108,
  averageVisitDurationMinutes: 30,
  openingHoursKnown: true,
  hasShelter: false,
);
CreateItineraryDraft draft(bool lunch) => (
  startLocation: const DeviceLocation(latitude: 16, longitude: 108),
  startLabel: 'Hotel',
  explorationPoi: poi,
  endPoi: null,
  mandatoryPois: const [poi],
  startAt: DateTime.utc(2026, 12, 14, 9),
  endTime: const TimeOfDay(hour: 19, minute: 0),
  availableMinutes: 600,
  durationError: null,
  transportMode: TransportMode.car,
  restPreference: RestPreference.auto,
  returnToStart: true,
  searchRadiusKm: 10,
  lunchBreak: lunch,
  budgetText: '500000',
  budgetVnd: 500000,
  budgetError: null,
);

void main() {
  late _Storage storage;
  String? session;
  Future<CreateItineraryDraftStore> open() =>
      CreateItineraryDraftStore.open(storage, () async => session);
  setUp(() {
    storage = _Storage();
    session = 'a';
  });
  test(
    'cold start restores the latest form including both lunch choices',
    () async {
      final store = await open();
      for (final enabled in [true, false]) {
        store.draft = draft(enabled);
        await store.pending;
        final restored = (await open()).draft!;
        expect(restored.lunchBreak, enabled);
        expect(restored.startAt, draft(enabled).startAt);
        expect(restored.endTime, draft(enabled).endTime);
        expect(restored.availableMinutes, 600);
        expect(restored.mandatoryPois, [poi]);
        expect(restored.startLocation, draft(enabled).startLocation);
        expect(restored.budgetVnd, 500000);
      }
    },
  );
  test('rapid edits persist only the final choice', () async {
    final store = await open();
    store.draft = draft(true);
    store.draft = draft(false);
    await store.pending;
    expect((await open()).draft?.lunchBreak, isFalse);
  });
  test('sign out wins over queued writes', () async {
    final store = await open();
    store.draft = draft(true);
    store.clear();
    await store.pending;
    expect(storage.value, isNull);
    expect((await open()).draft, isNull);
  });
  test('another session cannot recover a previous draft', () async {
    final store = await open();
    store.draft = draft(true);
    await store.pending;
    session = 'b';
    expect((await open()).draft, isNull);
  });
  test('corrupt data and missing identity fall back to memory', () async {
    storage.value = '{';
    final store = await open();
    expect(store.draft, isNull);
    session = null;
    store.draft = draft(true);
    await store.pending;
    expect(store.draft?.lunchBreak, isTrue);
    expect((await open()).draft, isNull);
  });
}
