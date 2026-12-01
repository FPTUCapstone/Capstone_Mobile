import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/active_trip_maneuver.dart';

/// Shared by online (UC-13) and offline (BR-40) navigation screens.
String formatNavigationDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1)} km';

String formatNavigationDuration(double seconds) {
  final minutes = (seconds / 60).ceil();
  if (minutes < 60) return '$minutes phút';
  return '${minutes ~/ 60} giờ ${minutes % 60} phút';
}

IconData maneuverIcon(ManeuverDirection direction) => switch (direction) {
  ManeuverDirection.straight => Icons.straight_rounded,
  ManeuverDirection.turnLeft => Icons.turn_left_rounded,
  ManeuverDirection.turnRight => Icons.turn_right_rounded,
  ManeuverDirection.uTurn => Icons.u_turn_left_rounded,
  ManeuverDirection.arrive => Icons.place_rounded,
};

String friendlyTripTitle(String raw) {
  const prefix = 'Generated itinerary - ';
  if (raw.startsWith(prefix)) {
    return 'Lịch trình · ${raw.substring(prefix.length)}';
  }
  return raw;
}
