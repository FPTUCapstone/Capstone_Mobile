import 'package:equatable/equatable.dart';

final class SelectablePoi extends Equatable {
  const SelectablePoi({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.averageVisitDurationMinutes,
    required this.openingHoursKnown,
    required this.hasShelter,
    this.address,
    this.estimatedVisitCost,
    this.categoryName,
    this.todayOpenTime,
    this.todayCloseTime,
    this.isClosedToday,
    this.hoursEstimated = false,
  });

  final int id;
  final String name;
  final String? address;
  final double latitude;
  final double longitude;
  final int averageVisitDurationMinutes;
  final double? estimatedVisitCost;
  final bool openingHoursKnown;
  final bool hasShelter;
  final String? categoryName;

  /// Opening time for today (HH:mm format, Vietnam time), null if unknown.
  final String? todayOpenTime;

  /// Closing time for today (HH:mm format, Vietnam time), null if unknown.
  final String? todayCloseTime;

  /// True when the POI is explicitly closed today.
  final bool? isClosedToday;

  /// The hours are a TripMate planning window, not published ones (UC-52 batch C).
  final bool hoursEstimated;

  @override
  List<Object?> get props => [
    id,
    name,
    address,
    latitude,
    longitude,
    averageVisitDurationMinutes,
    estimatedVisitCost,
    openingHoursKnown,
    hasShelter,
    categoryName,
    todayOpenTime,
    todayCloseTime,
    isClosedToday,
    hoursEstimated,
  ];
}
