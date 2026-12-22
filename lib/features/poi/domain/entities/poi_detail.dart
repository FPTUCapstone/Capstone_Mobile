import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_guide.dart';

final class PoiDetail extends Equatable {
  const PoiDetail({
    required this.id,
    required this.name,
    required this.description,
    required this.status,
    required this.categoryId,
    required this.categoryName,
    required this.latitude,
    required this.longitude,
    required this.indoorOutdoor,
    required this.averageVisitDurationMinutes,
    required this.hasShelter,
    required this.reviewCount,
    required this.isOpenNow,
    required this.openingHours,
    required this.photos,
    required this.tags,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.address,
    this.scenicScore,
    this.photoRating,
    this.averageRating,
    this.estimatedVisitCost,
    this.costKind,
    this.visitTips,
    this.phoneNumber,
    this.websiteUrl,
    this.guide,
    this.hoursEstimated = false,
    this.openingBreaks = const [],
    this.upcomingSpecialDays = const [],
    this.isOnBreakNow = false,
  });

  final int id;
  final String name;
  final String? description;
  final String status;
  final int categoryId;
  final String categoryName;
  final double latitude;
  final double longitude;
  final String? address;
  final String indoorOutdoor;
  final int averageVisitDurationMinutes;
  final bool hasShelter;
  final double? scenicScore;
  final double? photoRating;
  final double? averageRating;

  /// Per person; null when unknown (never "free").
  final double? estimatedVisitCost;
  final CostKind? costKind;
  final int reviewCount;
  final bool isOpenNow;
  final List<PoiOpeningHour> openingHours;
  final List<PoiPhoto> photos;
  final List<PoiTag> tags;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;

  /// Practical advice for the visit; null when none is published.
  final String? visitTips;
  final String? phoneNumber;

  /// An http(s) link; anything else is dropped by the data layer.
  final String? websiteUrl;

  /// Sourced visit guide; null when nothing can be shown.
  final PoiGuide? guide;

  /// The hours are a TripMate planning window, not published ones (UC-52 batch C).
  final bool hoursEstimated;

  /// Weekday lunch breaks (UC-52 batch D).
  final List<PoiOpeningBreak> openingBreaks;

  /// Special days of the next weeks, oldest first (UC-52 batch D).
  final List<PoiSpecialDay> upcomingSpecialDays;

  /// True during today's lunch break (UC-52 batch D).
  final bool isOnBreakNow;

  @override
  List<Object?> get props => [
    id,
    name,
    description,
    status,
    categoryId,
    categoryName,
    latitude,
    longitude,
    address,
    indoorOutdoor,
    averageVisitDurationMinutes,
    hasShelter,
    scenicScore,
    photoRating,
    averageRating,
    estimatedVisitCost,
    costKind,
    reviewCount,
    isOpenNow,
    openingHours,
    photos,
    tags,
    createdAtUtc,
    updatedAtUtc,
    visitTips,
    phoneNumber,
    websiteUrl,
    guide,
    hoursEstimated,
    openingBreaks,
    upcomingSpecialDays,
    isOnBreakNow,
  ];
}

/// The lunch break of one weekday (0 = Sunday), times as "HH:mm:ss".
final class PoiOpeningBreak extends Equatable {
  const PoiOpeningBreak({
    required this.dayOfWeek,
    required this.breakStart,
    required this.breakEnd,
  });

  final int dayOfWeek;
  final String breakStart;
  final String breakEnd;

  @override
  List<Object?> get props => [dayOfWeek, breakStart, breakEnd];
}

/// A date (yyyy-MM-dd) that replaces the weekday hours: closed, or open with its own hours.
final class PoiSpecialDay extends Equatable {
  const PoiSpecialDay({
    required this.date,
    required this.isClosed,
    this.openTime,
    this.closeTime,
    this.note,
  });

  final String date;
  final bool isClosed;
  final String? openTime;
  final String? closeTime;
  final String? note;

  @override
  List<Object?> get props => [date, isClosed, openTime, closeTime, note];
}

final class PoiOpeningHour extends Equatable {
  const PoiOpeningHour({
    required this.dayOfWeek,
    required this.openTime,
    required this.closeTime,
    required this.isClosed,
  });

  final int dayOfWeek;
  final String? openTime;
  final String? closeTime;
  final bool isClosed;

  @override
  List<Object?> get props => [dayOfWeek, openTime, closeTime, isClosed];
}

final class PoiPhoto extends Equatable {
  const PoiPhoto({
    required this.id,
    required this.url,
    required this.sortOrder,
    this.caption,
  });

  final int id;
  final String url;
  final String? caption;
  final int sortOrder;

  @override
  List<Object?> get props => [id, url, caption, sortOrder];
}

final class PoiTag extends Equatable {
  const PoiTag({required this.id, required this.name});

  final int id;
  final String name;

  @override
  List<Object?> get props => [id, name];
}
