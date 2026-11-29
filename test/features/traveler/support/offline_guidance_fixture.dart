import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/offline_trip_manifest.dart';

/// UC-13 offline guidance: start → A (with a right turn) → B → end.
const gStart = NavigationCoordinate(latitude: 16.0, longitude: 108.0);
const gMid = NavigationCoordinate(latitude: 16.0, longitude: 108.005);
const gStopA = NavigationCoordinate(latitude: 16.0, longitude: 108.01);
const gStopB = NavigationCoordinate(latitude: 16.01, longitude: 108.01);
const gEnd = NavigationCoordinate(latitude: 16.02, longitude: 108.01);

final gNow = DateTime.utc(2026, 11, 29, 1);

const gTurnRight = NavigationStep(
  instruction: 'Rẽ phải vào Nguyễn Văn Linh',
  direction: ManeuverDirection.turnRight,
  location: gMid,
  distanceMeters: 535,
);

NavigationRoute gLeg(
  List<NavigationCoordinate> points, {
  bool withTurn = false,
}) => NavigationRoute(
  geometry: points,
  distanceMeters: 1070,
  durationSeconds: 300,
  steps: [
    NavigationStep(
      instruction: 'Đi thẳng',
      direction: ManeuverDirection.straight,
      location: points.first,
      distanceMeters: 535,
    ),
    if (withTurn) gTurnRight,
    NavigationStep(
      instruction: 'Đến nơi',
      direction: ManeuverDirection.arrive,
      location: points.last,
      distanceMeters: 0,
    ),
  ],
);

final gLegSA = gLeg(const [gStart, gMid, gStopA], withTurn: true);
final gLegAB = gLeg(const [gStopA, gStopB]);
final gLegBE = gLeg(const [gStopB, gEnd]);

ItineraryDetailItem gVisit(
  int id,
  int sequenceNo,
  NavigationCoordinate at, {
  required DateTime departure,
}) => ItineraryDetailItem(
  itemId: id,
  sequenceNo: sequenceNo,
  poiId: id * 10,
  poiName: 'Điểm $id',
  category: null,
  itemKind: ItineraryItemKind.visit,
  plannedArrival: departure.subtract(const Duration(minutes: 30)),
  plannedDeparture: departure,
  travelDurationFromPreviousMinutes: 5,
  stayDurationMinutes: 30,
  estimatedCost: 0,
  isMandatory: false,
  recommendationReason: null,
  isUnavailable: false,
  latitude: at.latitude,
  longitude: at.longitude,
);

OfflineTripSnapshot gSnapshot({
  List<ItineraryDetailItem>? items,
  List<NavigationRoute>? routes,
  bool withEnd = true,
}) => OfflineTripSnapshot(
  ownerId: 7,
  requestedItineraryId: 10,
  itinerary: ItineraryDetail(
    itineraryId: 10,
    schedulingRequestId: 2,
    title: 'Đà Nẵng',
    version: 1,
    status: 'Active',
    validFrom: DateTime.utc(2026, 11, 29),
    validTo: DateTime.utc(2026, 11, 30),
    canManage: false,
    totalEstimatedCost: 0,
    totalDurationMinutes: 240,
    items:
        items ??
        [
          gVisit(1, 1, gStopA, departure: gNow.add(const Duration(hours: 1))),
          gVisit(2, 3, gStopB, departure: gNow.add(const Duration(hours: 2))),
        ],
    startLocation: ItineraryLocation(
      latitude: gStart.latitude,
      longitude: gStart.longitude,
    ),
    endLocation: withEnd
        ? ItineraryLocation(latitude: gEnd.latitude, longitude: gEnd.longitude)
        : null,
  ),
  pois: const [],
  routes: routes ?? [gLegSA, gLegAB, gLegBE],
  capturedAtUtc: gNow,
);

NavigationPosition gFix(
  NavigationCoordinate at, {
  Duration after = Duration.zero,
}) => NavigationPosition(
  coordinate: at,
  timestamp: gNow.add(after),
  accuracyMeters: 5,
);
