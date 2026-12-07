import 'package:equatable/equatable.dart';

/// Lifecycle states of a tour package as the backend reports them.
enum TourPackageStatus {
  draft('Draft'),
  pending('Pending'),
  approved('Approved'),
  rejected('Rejected'),
  published('Published'),
  inactive('Inactive');

  const TourPackageStatus(this.apiName);
  final String apiName;

  /// Only Draft and Rejected packages can be edited or sent for review.
  bool get isEditable => this == draft || this == rejected;
  bool get supportsPendingChange => this == approved || this == published;

  static TourPackageStatus? tryParse(String? value) {
    for (final status in values) {
      if (status.apiName == value) return status;
    }
    return null;
  }
}

typedef TourPendingChange = (int, TourPackageDetail);

/// True when a package is publicly live (`Published`, or `Approved` with `publishedAtUtc <= now`).
bool isLivePublishedTour(
  TourPackageStatus status,
  DateTime? publishedAtUtc, {
  DateTime? nowUtc,
}) {
  if (status == TourPackageStatus.published) return true;
  if (status != TourPackageStatus.approved || publishedAtUtc == null) {
    return false;
  }
  final referenceNow = (nowUtc ?? DateTime.now()).toUtc();
  return !publishedAtUtc.toUtc().isAfter(referenceNow);
}

final class TourPackageSummary extends Equatable {
  const TourPackageSummary({
    required this.id,
    required this.title,
    required this.status,
    required this.basePrice,
    required this.durationDays,
    required this.destination,
    this.nextDepartureAtUtc,
    this.versionNo = 1,
    this.publishedAtUtc,
    this.upcomingDepartureCount,
    this.completedDepartureCount,
    this.totalDepartureCount,
  });
  final int id;
  final String title;
  final TourPackageStatus status;
  final num basePrice;
  final int durationDays;
  final String destination;
  final DateTime? nextDepartureAtUtc;
  final int versionNo;
  final DateTime? publishedAtUtc;
  final int? upcomingDepartureCount;
  final int? completedDepartureCount;
  final int? totalDepartureCount;

  bool get isLivePublished => isLivePublishedTour(status, publishedAtUtc);

  @override
  List<Object?> get props => [
    id,
    title,
    status,
    basePrice,
    durationDays,
    destination,
    nextDepartureAtUtc,
    versionNo,
    publishedAtUtc,
    upcomingDepartureCount,
    completedDepartureCount,
    totalDepartureCount,
  ];
}

final class TourPackagePage extends Equatable {
  const TourPackagePage({
    required this.items,
    required this.page,
    required this.totalCount,
  });
  final List<TourPackageSummary> items;
  final int page;
  final int totalCount;

  @override
  List<Object?> get props => [items, page, totalCount];
}

final class TourDepartureDetail extends Equatable {
  const TourDepartureDetail({
    required this.startAtUtc,
    required this.endAtUtc,
    required this.minimumCapacity,
    required this.totalCapacity,
    required this.reservedCapacity,
    this.id,
    this.status,
    this.meetingPoint,
    this.registrationDeadlineAtUtc,
    this.adultPrice,
    this.childPrice,
    this.infantPrice,
    this.meetingLatitude,
    this.meetingLongitude,
    this.isCompleted = false,
  });
  final int? id;
  final String? status;
  final DateTime startAtUtc;
  final DateTime endAtUtc;
  final int minimumCapacity;
  final int totalCapacity;
  final int reservedCapacity;
  final String? meetingPoint;
  final DateTime? registrationDeadlineAtUtc;
  final num? adultPrice;
  final num? childPrice;
  final num? infantPrice;
  final double? meetingLatitude;
  final double? meetingLongitude;
  final bool isCompleted;

  @override
  List<Object?> get props => [
    id,
    status,
    startAtUtc,
    endAtUtc,
    minimumCapacity,
    totalCapacity,
    reservedCapacity,
    meetingPoint,
    registrationDeadlineAtUtc,
    adultPrice,
    childPrice,
    infantPrice,
    meetingLatitude,
    meetingLongitude,
    isCompleted,
  ];
}

final class TourVersionHistoryItem extends Equatable {
  const TourVersionHistoryItem({
    required this.tourId,
    required this.versionNo,
    required this.status,
    this.createdAtUtc,
    this.publishedAtUtc,
    this.rejectionReason,
  });
  final int tourId;
  final int versionNo;
  final TourPackageStatus status;
  final DateTime? createdAtUtc;
  final DateTime? publishedAtUtc;
  final String? rejectionReason;

  @override
  List<Object?> get props => [
    tourId,
    versionNo,
    status,
    createdAtUtc,
    publishedAtUtc,
    rejectionReason,
  ];
}

final class TourItineraryItemDetail extends Equatable {
  const TourItineraryItemDetail({
    required this.dayNo,
    required this.sequenceNo,
    required this.poiId,
    required this.stayDurationMinutes,
    this.plannedTime,
    this.transportModeToNext,
    this.notes,
  });
  final int dayNo;
  final int sequenceNo;
  final int poiId;
  final int stayDurationMinutes;
  final String? plannedTime;
  final TourTransportMode? transportModeToNext;
  final String? notes;

  @override
  List<Object?> get props => [
    dayNo,
    sequenceNo,
    poiId,
    stayDurationMinutes,
    plannedTime,
    transportModeToNext,
    notes,
  ];
}

enum TourTransportMode {
  walking('Walking', 'Đi bộ'),
  motorbike('Motorbike', 'Xe máy'),
  car('Car', 'Ô tô / Xe du lịch'),
  publicTransit('PublicTransit', 'Phương tiện công cộng');

  const TourTransportMode(this.apiName, this.label);
  final String apiName;
  final String label;

  static TourTransportMode? tryParse(Object? raw) {
    if (raw is! String) return null;
    for (final value in values) {
      if (value.apiName.toLowerCase() == raw.trim().toLowerCase()) {
        return value;
      }
    }
    return null;
  }
}

/// A non-blocking itinerary feasibility warning computed by the server.
final class TourWarning extends Equatable {
  const TourWarning({
    required this.code,
    this.dayNo,
    this.sequenceNo,
    this.poiId,
    this.targetSequenceNo,
    this.targetPoiId,
    this.fromPoiName,
    this.toPoiName,
    this.transportMode,
    this.requiredTravelMinutes,
    this.availableMinutes,
    this.shortfallMinutes,
    this.durationSource,
    this.reason,
  });
  final String code;
  final int? dayNo;
  final int? sequenceNo;
  final int? poiId;
  final int? targetSequenceNo;
  final int? targetPoiId;
  final String? fromPoiName;
  final String? toPoiName;
  final TourTransportMode? transportMode;
  final int? requiredTravelMinutes;
  final int? availableMinutes;
  final int? shortfallMinutes;
  final String? durationSource;
  final String? reason;

  bool get isTravelTimeWarning =>
      code == 'insufficient_travel_time' ||
      code == 'travel_time_unreachable' ||
      code == 'travel_time_unverifiable';

  bool get canRetry =>
      code == 'travel_time_unverifiable' &&
      reason == 'route_provider_unavailable';

  @override
  List<Object?> get props => [
    code,
    dayNo,
    sequenceNo,
    poiId,
    targetSequenceNo,
    targetPoiId,
    fromPoiName,
    toPoiName,
    transportMode,
    requiredTravelMinutes,
    availableMinutes,
    shortfallMinutes,
    durationSource,
    reason,
  ];
}

/// Resolved travel-time leg between two consecutive same-day itinerary stops.
final class TourItineraryLeg extends Equatable {
  const TourItineraryLeg({
    required this.dayNo,
    required this.fromSequenceNo,
    required this.toSequenceNo,
    required this.status,
    this.fromPoiId,
    this.toPoiId,
    this.fromPoiName,
    this.toPoiName,
    this.transportMode,
    this.travelMinutes,
    this.availableMinutes,
    this.idleMinutes,
    this.durationSource,
    this.reason,
  });

  final int dayNo;
  final int fromSequenceNo;
  final int toSequenceNo;
  final int? fromPoiId;
  final int? toPoiId;
  final String? fromPoiName;
  final String? toPoiName;
  final TourTransportMode? transportMode;
  final int? travelMinutes;
  final int? availableMinutes;
  final int? idleMinutes;
  final String? durationSource;
  final String status;
  final String? reason;

  @override
  List<Object?> get props => [
    dayNo,
    fromSequenceNo,
    toSequenceNo,
    fromPoiId,
    toPoiId,
    fromPoiName,
    toPoiName,
    transportMode,
    travelMinutes,
    availableMinutes,
    idleMinutes,
    durationSource,
    status,
    reason,
  ];
}

/// Combined response from `POST /api/v1/operator/tours/itinerary-warnings`.
final class TourItineraryEvaluation extends Equatable {
  const TourItineraryEvaluation({required this.warnings, this.legs = const []});

  final List<TourWarning> warnings;
  final List<TourItineraryLeg> legs;

  @override
  List<Object?> get props => [warnings, legs];
}

final class TourMediaItem extends Equatable {
  const TourMediaItem({
    required this.id,
    required this.url,
    required this.isPrimary,
    this.altText,
  });
  final int id;
  final String url;
  final bool isPrimary;
  final String? altText;

  @override
  List<Object?> get props => [id, url, isPrimary, altText];
}

final class TourPackageDetail extends Equatable {
  const TourPackageDetail({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.basePrice,
    required this.durationDays,
    required this.destinationIds,
    required this.destinationNames,
    required this.itineraryItems,
    required this.departures,
    required this.reviewBlockers,
    required this.warnings,
    required this.canSubmitForReview,
    required this.hasPrimaryImage,
    required this.mediaCount,
    this.categoryId,
    this.rejectionReason,
    this.submissionNote,
    this.submittedAtUtc,
    this.inclusions,
    this.exclusions,
    this.highlights,
    this.travellerRequirements,
    this.timeZoneId,
    this.transportMode,
    this.cancellationPolicyTemplateId,
    this.cancellationFeeRules = const [],
    this.versionNo = 1,
    this.publishedAtUtc,
    this.allowDeposit = false,
    this.depositPercent,
    this.balanceDueDaysBeforeDeparture,
    this.versions = const [],
  });
  final int id;
  final String title;
  final String description;
  final TourPackageStatus status;
  final num basePrice;
  final int durationDays;
  final int? categoryId;
  final String? rejectionReason;
  final String? submissionNote;
  final DateTime? submittedAtUtc;
  final String? inclusions;
  final String? exclusions;
  final String? highlights;
  final String? travellerRequirements;
  final String? timeZoneId;
  final TourTransportMode? transportMode;
  final List<int> destinationIds;
  final List<String> destinationNames;
  final int? cancellationPolicyTemplateId;

  /// `(daysBeforeDeparture, cancellationFeePercent)` pairs of the snapshotted policy.
  final List<(int, num)> cancellationFeeRules;
  final List<TourItineraryItemDetail> itineraryItems;
  final List<TourDepartureDetail> departures;
  final List<String> reviewBlockers;
  final List<TourWarning> warnings;
  final bool canSubmitForReview;
  final bool hasPrimaryImage;
  final int mediaCount;
  final int versionNo;
  final DateTime? publishedAtUtc;
  final bool allowDeposit;
  final num? depositPercent;
  final int? balanceDueDaysBeforeDeparture;
  final List<TourVersionHistoryItem> versions;

  bool get isLivePublished => isLivePublishedTour(status, publishedAtUtc);

  bool get canCreateNewVersion =>
      status == TourPackageStatus.approved ||
      status == TourPackageStatus.published ||
      status == TourPackageStatus.inactive;

  TourPackageDetail submitted({String? note, DateTime? atUtc}) =>
      TourPackageDetail(
        id: id,
        title: title,
        description: description,
        basePrice: basePrice,
        durationDays: durationDays,
        categoryId: categoryId,
        inclusions: inclusions,
        exclusions: exclusions,
        highlights: highlights,
        travellerRequirements: travellerRequirements,
        timeZoneId: timeZoneId,
        transportMode: transportMode,
        destinationIds: destinationIds,
        destinationNames: destinationNames,
        cancellationPolicyTemplateId: cancellationPolicyTemplateId,
        cancellationFeeRules: cancellationFeeRules,
        itineraryItems: itineraryItems,
        departures: departures,
        warnings: warnings,
        hasPrimaryImage: hasPrimaryImage,
        mediaCount: mediaCount,
        versionNo: versionNo,
        publishedAtUtc: publishedAtUtc,
        allowDeposit: allowDeposit,
        depositPercent: depositPercent,
        balanceDueDaysBeforeDeparture: balanceDueDaysBeforeDeparture,
        versions: versions,
        status: TourPackageStatus.pending,
        submissionNote: note,
        submittedAtUtc: atUtc,
        canSubmitForReview: false,
        reviewBlockers: const [],
      );

  @override
  List<Object?> get props => [
    id,
    title,
    description,
    status,
    basePrice,
    durationDays,
    categoryId,
    rejectionReason,
    submissionNote,
    submittedAtUtc,
    inclusions,
    exclusions,
    highlights,
    travellerRequirements,
    timeZoneId,
    transportMode,
    destinationIds,
    destinationNames,
    cancellationPolicyTemplateId,
    cancellationFeeRules,
    itineraryItems,
    departures,
    reviewBlockers,
    warnings,
    canSubmitForReview,
    hasPrimaryImage,
    mediaCount,
    versionNo,
    publishedAtUtc,
    allowDeposit,
    depositPercent,
    balanceDueDaysBeforeDeparture,
    versions,
  ];
}

/// An image the operator picked, validated and read into memory.
final class TourImageUpload {
  const TourImageUpload({
    required this.fileName,
    required this.contentType,
    required this.bytes,
  });
  final String fileName;
  final String contentType;
  final List<int> bytes;
}

final class TourReviewSubmission {
  const TourReviewSubmission({required this.tourId, this.submittedAtUtc});
  final int tourId;
  final DateTime? submittedAtUtc;
}

String? normalizeSubmissionNote(String? value) {
  final note = value?.trim();
  return note == null || note.isEmpty ? null : note;
}
