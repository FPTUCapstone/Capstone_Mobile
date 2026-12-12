import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

/// One place in the ordered list the traveler sends to change an itinerary
/// (add, replace, remove, reorder, or change the transport of a leg).
final class ItineraryStop extends Equatable {
  const ItineraryStop({
    required this.poiId,
    this.transportModeToNext,
    this.stayMinutes,
  });

  final int poiId;

  /// Transport to the next stop; null uses the trip default. Ignored on the
  /// last stop.
  final TransportMode? transportModeToNext;

  /// Custom stay duration (15-600 minutes); null keeps the place's usual stay.
  final int? stayMinutes;

  ItineraryStop withMode(TransportMode? mode) => ItineraryStop(
    poiId: poiId,
    transportModeToNext: mode,
    stayMinutes: stayMinutes,
  );

  ItineraryStop withStayMinutes(int? minutes) => ItineraryStop(
    poiId: poiId,
    transportModeToNext: transportModeToNext,
    stayMinutes: minutes,
  );

  @override
  List<Object?> get props => [poiId, transportModeToNext, stayMinutes];
}

/// Why the traveler removed a stop. Only [notInterested] counts against the
/// place in later recommendations.
enum StopRemovalReason { notInterested, noTime, alreadyVisited }
