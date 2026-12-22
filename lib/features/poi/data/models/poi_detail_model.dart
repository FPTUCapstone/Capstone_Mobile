import 'package:trip_mate_mobile/features/poi/data/models/cost_kind_json.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_guide_model.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_guide.dart';

final class PoiDetailModel {
  const PoiDetailModel({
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

  /// [now] decides which guide sources and prices are still valid.
  factory PoiDetailModel.fromJson(Map<String, Object?> json, {DateTime? now}) {
    return PoiDetailModel(
      id: _int(json, 'id'),
      name: _string(json, 'name'),
      description: _nullableString(json['description']),
      status: _string(json, 'status'),
      categoryId: _int(json, 'categoryId'),
      categoryName: _string(json, 'categoryName'),
      latitude: _double(json, 'latitude'),
      longitude: _double(json, 'longitude'),
      address: _nullableString(json['address']),
      indoorOutdoor: _string(json, 'indoorOutdoor'),
      averageVisitDurationMinutes: _int(json, 'averageVisitDurationMinutes'),
      hasShelter: _bool(json, 'hasShelter'),
      scenicScore: _nullableDouble(json['scenicScore']),
      photoRating: _nullableDouble(json['photoRating']),
      averageRating: _nullableDouble(json['averageRating']),
      estimatedVisitCost: _nullableDouble(json['estimatedVisitCost']),
      costKind: parseCostKind(json['costKind']),
      reviewCount: _int(json, 'reviewCount'),
      isOpenNow: _bool(json, 'isOpenNow'),
      openingHours: _maps(
        json,
        'openingHours',
      ).map(PoiOpeningHourModel.fromJson).toList(),
      photos: _maps(json, 'photos').map(PoiPhotoModel.fromJson).toList(),
      tags: _maps(json, 'tags').map(PoiTagModel.fromJson).toList(),
      createdAtUtc: DateTime.parse(_string(json, 'createdAtUtc')).toUtc(),
      updatedAtUtc: DateTime.parse(_string(json, 'updatedAtUtc')).toUtc(),
      visitTips: parseOptionalText(json['visitTips']),
      phoneNumber: parseOptionalText(json['phoneNumber']),
      websiteUrl: parseWebsiteUrl(json['websiteUrl']),
      guide: parsePoiGuide(json['guide'], (now ?? DateTime.now()).toUtc()),
      // Absent on older backends: the hours are then shown as published.
      hoursEstimated: json['openingHoursStatus'] == 'Estimated',
      // UC-52 batch D; absent on older backends.
      openingBreaks: _parseBreaks(json['openingBreaks']),
      upcomingSpecialDays: _parseSpecialDays(json['upcomingOpeningExceptions']),
      isOnBreakNow: json['isOnBreakNow'] == true,
    );
  }

  static final RegExp _clock = RegExp(r'^\d{2}:\d{2}(:\d{2})?$');
  static final RegExp _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static List<PoiOpeningBreak> _parseBreaks(Object? value) => [
    if (value is List)
      for (final item in value)
        if (item is Map &&
            item['dayOfWeek'] is int &&
            item['breakStart'] is String &&
            _clock.hasMatch(item['breakStart'] as String) &&
            item['breakEnd'] is String &&
            _clock.hasMatch(item['breakEnd'] as String))
          PoiOpeningBreak(
            dayOfWeek: item['dayOfWeek'] as int,
            breakStart: item['breakStart'] as String,
            breakEnd: item['breakEnd'] as String,
          ),
  ];

  static List<PoiSpecialDay> _parseSpecialDays(Object? value) => [
    if (value is List)
      for (final item in value)
        if (item is Map &&
            item['date'] is String &&
            _isoDate.hasMatch(item['date'] as String) &&
            item['isClosed'] is bool &&
            (item['isClosed'] == true ||
                (item['openTime'] is String && item['closeTime'] is String)))
          PoiSpecialDay(
            date: item['date'] as String,
            isClosed: item['isClosed'] as bool,
            openTime: item['openTime'] is String
                ? item['openTime'] as String
                : null,
            closeTime: item['closeTime'] is String
                ? item['closeTime'] as String
                : null,
            note: parseOptionalText(item['note']),
          ),
  ];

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
  final List<PoiOpeningHourModel> openingHours;
  final List<PoiPhotoModel> photos;
  final List<PoiTagModel> tags;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;
  final String? visitTips;
  final String? phoneNumber;
  final String? websiteUrl;
  final PoiGuide? guide;
  final bool hoursEstimated;
  final List<PoiOpeningBreak> openingBreaks;
  final List<PoiSpecialDay> upcomingSpecialDays;
  final bool isOnBreakNow;

  PoiDetail toEntity() => PoiDetail(
    id: id,
    name: name,
    description: description,
    status: status,
    categoryId: categoryId,
    categoryName: categoryName,
    latitude: latitude,
    longitude: longitude,
    address: address,
    indoorOutdoor: indoorOutdoor,
    averageVisitDurationMinutes: averageVisitDurationMinutes,
    hasShelter: hasShelter,
    scenicScore: scenicScore,
    photoRating: photoRating,
    averageRating: averageRating,
    estimatedVisitCost: estimatedVisitCost,
    costKind: costKind,
    reviewCount: reviewCount,
    isOpenNow: isOpenNow,
    openingHours: openingHours.map((item) => item.toEntity()).toList(),
    photos: photos.map((item) => item.toEntity()).toList(),
    tags: tags.map((item) => item.toEntity()).toList(),
    createdAtUtc: createdAtUtc,
    updatedAtUtc: updatedAtUtc,
    visitTips: visitTips,
    phoneNumber: phoneNumber,
    websiteUrl: websiteUrl,
    guide: guide,
    hoursEstimated: hoursEstimated,
    openingBreaks: openingBreaks,
    upcomingSpecialDays: upcomingSpecialDays,
    isOnBreakNow: isOnBreakNow,
  );
}

final class PoiOpeningHourModel {
  const PoiOpeningHourModel({
    required this.dayOfWeek,
    required this.openTime,
    required this.closeTime,
    required this.isClosed,
  });

  factory PoiOpeningHourModel.fromJson(Map<String, Object?> json) =>
      PoiOpeningHourModel(
        dayOfWeek: _int(json, 'dayOfWeek'),
        openTime: _nullableString(json['openTime']),
        closeTime: _nullableString(json['closeTime']),
        isClosed: _bool(json, 'isClosed'),
      );

  final int dayOfWeek;
  final String? openTime;
  final String? closeTime;
  final bool isClosed;

  PoiOpeningHour toEntity() => PoiOpeningHour(
    dayOfWeek: dayOfWeek,
    openTime: openTime,
    closeTime: closeTime,
    isClosed: isClosed,
  );
}

final class PoiPhotoModel {
  const PoiPhotoModel({
    required this.id,
    required this.url,
    required this.sortOrder,
    this.caption,
  });

  factory PoiPhotoModel.fromJson(Map<String, Object?> json) => PoiPhotoModel(
    id: _int(json, 'id'),
    url: _string(json, 'url'),
    caption: _nullableString(json['caption']),
    sortOrder: _int(json, 'sortOrder'),
  );

  final int id;
  final String url;
  final String? caption;
  final int sortOrder;

  PoiPhoto toEntity() =>
      PoiPhoto(id: id, url: url, caption: caption, sortOrder: sortOrder);
}

final class PoiTagModel {
  const PoiTagModel({required this.id, required this.name});

  factory PoiTagModel.fromJson(Map<String, Object?> json) =>
      PoiTagModel(id: _int(json, 'id'), name: _string(json, 'name'));

  final int id;
  final String name;

  PoiTag toEntity() => PoiTag(id: id, name: name);
}

int _int(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is num) return value.toInt();
  throw FormatException('$key must be a number.');
}

double _double(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is num) return value.toDouble();
  throw FormatException('$key must be a number.');
}

double? _nullableDouble(Object? value) => switch (value) {
  final num number => number.toDouble(),
  _ => null,
};

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw FormatException('$key must be a string.');
}

String? _nullableString(Object? value) => value is String ? value : null;

bool _bool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is bool) return value;
  throw FormatException('$key must be a boolean.');
}

List<Map<String, Object?>> _maps(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) {
    throw FormatException('$key must be a list.');
  }
  return value
      .map(
        (item) => item is Map<String, Object?>
            ? item
            : Map<String, Object?>.from(item! as Map),
      )
      .toList(growable: false);
}
