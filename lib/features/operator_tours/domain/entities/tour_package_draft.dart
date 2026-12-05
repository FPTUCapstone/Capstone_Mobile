import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';

final class TourItineraryStopDraft {
  const TourItineraryStopDraft({
    required this.poiId,
    required this.dayNo,
    required this.sequenceNo,
    required this.stayDurationMinutes,
    this.plannedTime,
    this.transportModeToNext,
    this.notes,
  });
  final int poiId;
  final int dayNo;
  final int sequenceNo;
  final int stayDurationMinutes;
  final String? plannedTime;
  final TourTransportMode? transportModeToNext;
  final String? notes;

  Map<String, Object?> toJson() => {
    'poiId': poiId,
    'dayNo': dayNo,
    'sequenceNo': sequenceNo,
    'stayDurationMinutes': stayDurationMinutes,
    'plannedTime': plannedTime,
    'transportModeToNext': transportModeToNext?.apiName,
    'notes': notes,
  };
}

final class TourScheduleDraft {
  const TourScheduleDraft({
    required this.startAtUtc,
    required this.endAtUtc,
    required this.totalCapacity,
    this.minimumCapacity = 1,
    this.registrationDeadlineAtUtc,
    this.adultPrice,
    this.childPrice,
    this.infantPrice,
    this.meetingPoint,
    this.meetingLatitude,
    this.meetingLongitude,
    this.scheduleId,
  });
  final DateTime startAtUtc;
  final DateTime endAtUtc;
  final int totalCapacity;
  final int minimumCapacity;
  final DateTime? registrationDeadlineAtUtc;
  final num? adultPrice;
  final num? childPrice;
  final num? infantPrice;
  final String? meetingPoint;
  final double? meetingLatitude;
  final double? meetingLongitude;
  final int? scheduleId;

  Map<String, Object?> toJson() => {
    'startAtUtc': startAtUtc.toUtc().toIso8601String(),
    'endAtUtc': endAtUtc.toUtc().toIso8601String(),
    'totalCapacity': totalCapacity,
    'minimumCapacity': minimumCapacity,
    'registrationDeadlineAtUtc': registrationDeadlineAtUtc
        ?.toUtc()
        .toIso8601String(),
    'adultPrice': adultPrice,
    'childPrice': childPrice,
    'infantPrice': infantPrice,
    'meetingPoint': (meetingPoint?.trim().isEmpty ?? true)
        ? null
        : meetingPoint!.trim(),
    'meetingLatitude': meetingLatitude,
    'meetingLongitude': meetingLongitude,
  };

  Map<String, Object?> toPendingChangeJson() => {
    ...toJson(),
    'scheduleId': scheduleId,
  };
}

final class TourPackageDraft {
  const TourPackageDraft({
    required this.title,
    required this.description,
    required this.basePrice,
    required this.durationDays,
    required this.destinationIds,
    required this.cancellationPolicyTemplateId,
    required this.itineraryItems,
    required this.schedules,
    this.categoryId,
    this.inclusions,
    this.exclusions,
    this.highlights,
    this.travellerRequirements,
    this.timeZoneId,
    this.transportMode,
    this.sourceTourId,
    this.allowDeposit = false,
    this.depositPercent,
    this.balanceDueDaysBeforeDeparture,
  });
  final String title;
  final String description;
  final num basePrice;
  final int durationDays;
  final int? categoryId;
  final String? inclusions;
  final String? exclusions;
  final String? highlights;
  final String? travellerRequirements;

  /// Preserved from the loaded package; the backend defaults it when null.
  final String? timeZoneId;
  final TourTransportMode? transportMode;

  /// Approved/Published/Inactive tour being superseded when creating v2+.
  final int? sourceTourId;

  /// Deposit setup (BR-154): optional upfront % and settlement deadline in days.
  final bool allowDeposit;
  final num? depositPercent;
  final int? balanceDueDaysBeforeDeparture;

  /// Catalogue destinations in display order (1-10, unique).
  final List<int> destinationIds;

  /// The backend snapshots this policy's rules onto the package (BR-101).
  final int cancellationPolicyTemplateId;
  final List<TourItineraryStopDraft> itineraryItems;
  final List<TourScheduleDraft> schedules;

  Map<String, Object?> toJson() => {
    'title': title.trim(),
    'description': description.trim(),
    'basePrice': basePrice,
    'durationDays': durationDays,
    'categoryId': categoryId,
    'inclusions': _blankToNull(inclusions),
    'exclusions': _blankToNull(exclusions),
    'highlights': _blankToNull(highlights),
    'travellerRequirements': _blankToNull(travellerRequirements),
    'timeZoneId': timeZoneId,
    'transportMode': transportMode?.apiName,
    if (sourceTourId != null) 'sourceTourId': sourceTourId,
    'allowDeposit': allowDeposit,
    'depositPercent': allowDeposit ? depositPercent : null,
    'balanceDueDaysBeforeDeparture': allowDeposit
        ? balanceDueDaysBeforeDeparture
        : null,
    'destinationIds': destinationIds,
    'cancellationPolicyTemplateId': cancellationPolicyTemplateId,
    'itineraryItems': itineraryItems.map((item) => item.toJson()).toList(),
    'schedules': schedules.map((item) => item.toJson()).toList(),
  };

  Map<String, Object?> toPendingChangeJson() => toJson()
    ..remove('sourceTourId')
    ..remove('allowDeposit')
    ..remove('depositPercent')
    ..remove('balanceDueDaysBeforeDeparture')
    ..['schedules'] = [
      for (final schedule in schedules) schedule.toPendingChangeJson(),
    ];
}

final class TourItineraryWarningsEvaluationRequest {
  const TourItineraryWarningsEvaluationRequest({
    required this.itineraryItems,
    required this.durationDays,
    this.transportMode,
    this.timeZoneId,
    this.firstDepartureStartAtUtc,
  });

  final List<TourItineraryStopDraft> itineraryItems;
  final int durationDays;
  final TourTransportMode? transportMode;
  final String? timeZoneId;
  final DateTime? firstDepartureStartAtUtc;

  Map<String, Object?> toJson() => {
    'itineraryItems': [
      for (final item in itineraryItems)
        {
          'dayNo': item.dayNo,
          'sequenceNo': item.sequenceNo,
          'poiId': item.poiId,
          'plannedTime': item.plannedTime,
          'stayDurationMinutes': item.stayDurationMinutes,
          'transportModeToNext': item.transportModeToNext?.apiName,
        },
    ],
    'transportMode': transportMode?.apiName,
    'timeZoneId': timeZoneId,
    'firstDepartureStartAtUtc': firstDepartureStartAtUtc
        ?.toUtc()
        .toIso8601String(),
    'durationDays': durationDays,
  };
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
