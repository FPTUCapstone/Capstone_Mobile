import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';

enum ItineraryMarkerKind { start, attraction, food, end }

/// Shared colocated threshold (matching Web `samePlace` at 1e-6 degrees).
bool samePlace(NavigationCoordinate a, NavigationCoordinate b) =>
    (a.latitude - b.latitude).abs() < 1e-6 &&
    (a.longitude - b.longitude).abs() < 1e-6;

/// Whether two [ItineraryLocation] endpoints are colocated within `1e-6` deg.
bool isSameLocation(ItineraryLocation? a, ItineraryLocation? b) {
  if (a == null || b == null) return false;
  return samePlace(
    NavigationCoordinate(latitude: a.latitude, longitude: a.longitude),
    NavigationCoordinate(latitude: b.latitude, longitude: b.longitude),
  );
}

String _locationTitle(ItineraryLocation? location, String fallback) {
  final name = location?.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  final address = location?.address?.trim();
  if (address != null && address.isNotEmpty) return address;
  return fallback;
}

/// One marker of the itinerary map. Visit markers carry their [itemId] so the
/// map and the timeline can highlight each other.
final class ItineraryMapMarker extends Equatable {
  const ItineraryMapMarker({
    required this.id,
    required this.coordinate,
    required this.kind,
    required this.label,
    required this.title,
    this.itemId,
  });

  final int id;
  final NavigationCoordinate coordinate;
  final ItineraryMarkerKind kind;

  /// Stop number, or "Xuất phát" / "Kết thúc".
  final String label;
  final String title;
  final int? itemId;

  @override
  List<Object?> get props => [id, coordinate, kind, label, title, itemId];
}

/// A leg to draw, routed with its own transport.
final class ItineraryMapLeg extends Equatable {
  const ItineraryMapLeg({required this.from, required this.to, this.mode});

  final NavigationCoordinate from;
  final NavigationCoordinate to;
  final TransportMode? mode;

  @override
  List<Object?> get props => [from, to, mode];
}

/// Markers and legs of an itinerary: start, numbered visit stops (food vs
/// attraction by cost kind), end. Stops without coordinates are left out.
final class ItineraryMapData extends Equatable {
  const ItineraryMapData({required this.markers, required this.legs});

  factory ItineraryMapData.fromDetail(ItineraryDetail detail) {
    final markers = <ItineraryMapMarker>[];
    final legs = <ItineraryMapLeg>[];
    final start = _coordinate(detail.startLocation);
    final end = _coordinate(detail.endLocation);
    final returnsToStart =
        start != null && end != null && samePlace(start, end);
    if (start != null) {
      markers.add(
        ItineraryMapMarker(
          id: _startId,
          coordinate: start,
          kind: ItineraryMarkerKind.start,
          label: returnsToStart ? 'Xuất phát · Kết thúc' : 'Xuất phát',
          title: _locationTitle(detail.startLocation, 'Điểm xuất phát'),
        ),
      );
    }
    var previous = start;
    var hasStopPoint = false;
    final visits = detail.visitItems;
    for (var i = 0; i < visits.length; i++) {
      final item = visits[i];
      final latitude = item.latitude;
      final longitude = item.longitude;
      if (latitude == null || longitude == null) continue;
      final point = NavigationCoordinate(
        latitude: latitude,
        longitude: longitude,
      );
      markers.add(
        ItineraryMapMarker(
          id: item.itemId,
          coordinate: point,
          kind: item.isFood
              ? ItineraryMarkerKind.food
              : ItineraryMarkerKind.attraction,
          label: '${i + 1}',
          title: item.poiName ?? 'Điểm ${i + 1}',
          itemId: item.itemId,
        ),
      );
      if (previous != null && !samePlace(previous, point)) {
        legs.add(
          ItineraryMapLeg(
            from: previous,
            to: point,
            mode: item.transportModeFromPrevious ?? detail.transportMode,
          ),
        );
      }
      previous = point;
      hasStopPoint = true;
    }
    if (end != null) {
      if (!returnsToStart) {
        markers.add(
          ItineraryMapMarker(
            id: _endId,
            coordinate: end,
            kind: ItineraryMarkerKind.end,
            label: 'Kết thúc',
            title: _locationTitle(detail.endLocation, 'Điểm kết thúc'),
          ),
        );
      }
      if (previous != null && hasStopPoint && !samePlace(previous, end)) {
        legs.add(
          ItineraryMapLeg(from: previous, to: end, mode: detail.transportMode),
        );
      }
    }
    return ItineraryMapData(
      markers: List.unmodifiable(markers),
      legs: List.unmodifiable(legs),
    );
  }

  // Item IDs are positive, so the trip ends cannot clash with them.
  static const _startId = -1;
  static const _endId = -2;

  final List<ItineraryMapMarker> markers;
  final List<ItineraryMapLeg> legs;

  static NavigationCoordinate? _coordinate(ItineraryLocation? location) =>
      location == null
      ? null
      : NavigationCoordinate(
          latitude: location.latitude,
          longitude: location.longitude,
        );

  @override
  List<Object?> get props => [markers, legs];
}
