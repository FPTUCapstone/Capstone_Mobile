import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/offline_trip_manifest_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/offline_trip_manifest.dart';

void main() {
  const preChangeLegacyFingerprint =
      'eba1d1c6bbc9ff7e65801ec772073dfcd7dba50f73461395554748f6f5da9515';

  test(
    'decodes real pre-change v1 offline fixture with identical SHA-256 fingerprint',
    () {
      expect(OfflineTripManifestModel.schemaVersion, 1);

      final fixtureBytes = File(
        'test/features/traveler/fixtures/offline_manifest_v1_legacy_fixture.json',
      ).readAsBytesSync();

      final decoded = OfflineTripManifestModel.decode(fixtureBytes);
      final itinerary = decoded.snapshot.itinerary;

      expect(itinerary.itineraryId, 101);
      expect(itinerary.initialLeg, isNull);
      expect(itinerary.returnLeg, isNull);
      expect(itinerary.startLocation?.name, isNull);
      expect(itinerary.endLocation?.name, isNull);

      final computedHash = OfflineTripManifestModel.itineraryFingerprint(
        itinerary,
      );
      expect(computedHash, preChangeLegacyFingerprint);

      final serializedItinerary = OfflineTripManifestModel.itineraryJson(
        itinerary,
      );
      expect(serializedItinerary.containsKey('initialLeg'), isFalse);
      expect(serializedItinerary.containsKey('returnLeg'), isFalse);
      expect(
        (serializedItinerary['startLocation'] as Map<String, dynamic>)
            .containsKey('name'),
        isFalse,
      );
    },
  );

  test(
    'round-trips non-null initialLeg, returnLeg, and location.name while keeping schemaVersion 1',
    () {
      final manifest = OfflineTripManifest(
        snapshot: OfflineTripSnapshot(
          ownerId: 42,
          requestedItineraryId: 100,
          itinerary: ItineraryDetail(
            itineraryId: 102,
            schedulingRequestId: 56,
            title: 'Lịch trình mới',
            version: 1,
            status: 'Active',
            validFrom: DateTime.utc(2026, 10, 20, 1, 0),
            validTo: DateTime.utc(2026, 10, 20, 8, 36),
            canManage: false,
            totalEstimatedCost: 0,
            totalDurationMinutes: 456,
            transportMode: TransportMode.motorbike,
            startLocation: const ItineraryLocation(
              latitude: 16.068,
              longitude: 108.214,
              address: null,
              name: 'Chợ Cồn',
            ),
            endLocation: const ItineraryLocation(
              latitude: 16.07,
              longitude: 108.25,
              address: 'Phước Mỹ',
              name: 'Bãi biển Mỹ Khê',
            ),
            initialLeg: const ItineraryBoundaryLeg(
              durationMinutes: 11,
              distanceMeters: 4500,
              transportMode: TransportMode.motorbike,
            ),
            returnLeg: const ItineraryBoundaryLeg(
              durationMinutes: 12,
              distanceMeters: null,
              transportMode: TransportMode.motorbike,
            ),
            items: const [],
          ),
          pois: const [],
          routes: const [],
          capturedAtUtc: DateTime.utc(2026, 10, 19, 12, 0),
        ),
        generation: 'new-gen-1',
        regionId: 'region-dn-1',
        styleUri: 'mapbox://styles/mapbox/standard',
        styleBytes: 1024,
        tileBytes: 4096,
        downloadedAtUtc: DateTime.utc(2026, 10, 19, 12, 1),
        mapResourcesAvailable: true,
      );

      final bytes = OfflineTripManifestModel.encode(manifest);
      final raw = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(raw['schemaVersion'], 1);

      final decoded = OfflineTripManifestModel.decode(bytes);
      final trip = decoded.snapshot.itinerary;
      expect(trip.startLocation?.name, 'Chợ Cồn');
      expect(trip.endLocation?.name, 'Bãi biển Mỹ Khê');
      expect(trip.endLocation?.address, 'Phước Mỹ');
      expect(
        trip.initialLeg,
        const ItineraryBoundaryLeg(
          durationMinutes: 11,
          distanceMeters: 4500,
          transportMode: TransportMode.motorbike,
        ),
      );
      expect(
        trip.returnLeg,
        const ItineraryBoundaryLeg(
          durationMinutes: 12,
          distanceMeters: null,
          transportMode: TransportMode.motorbike,
        ),
      );
    },
  );
}
