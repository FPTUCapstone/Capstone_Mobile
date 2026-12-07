import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_options.dart';

enum CreateTourPackageStatus { initial, submitting, success, failure }

enum TourPackageOptionsStatus { loading, ready, failure }

enum TourPackageDetailStatus { idle, loading, ready, failure }

enum TourReviewStatus { idle, submitting, submitted, failure, uncertain }

const _keep = Object();

final class CreateTourPackageState extends Equatable {
  const CreateTourPackageState({
    this.status = CreateTourPackageStatus.initial,
    this.failure,
    this.tourId,
    this.optionsStatus = TourPackageOptionsStatus.loading,
    this.options,
    this.optionsFailure,
    this.detailStatus = TourPackageDetailStatus.idle,
    this.detail,
    this.pendingChangeId,
    this.detailFailure,
    this.media = const [],
    this.mediaBusy = false,
    this.mediaFailure,
    this.reviewStatus = TourReviewStatus.idle,
    this.reviewFailure,
    this.departureBusy = false,
    this.departureFailure,
    this.deleting = false,
    this.deleted = false,
    this.deleteFailure,
    this.poiNames = const {},
    this.liveWarnings,
    this.liveLegs,
    this.warningsChecking = false,
    this.warningsFailure,
  });
  final CreateTourPackageStatus status;
  final Failure? failure;
  final int? tourId;
  final TourPackageOptionsStatus optionsStatus;
  final TourPackageOptions? options;
  final Failure? optionsFailure;

  /// Set when an existing package is being edited or viewed.
  final TourPackageDetailStatus detailStatus;
  final TourPackageDetail? detail;
  final int? pendingChangeId;
  final Failure? detailFailure;
  final List<TourMediaItem> media;
  final bool mediaBusy;
  final Failure? mediaFailure;
  final TourReviewStatus reviewStatus;
  final Failure? reviewFailure;
  final bool departureBusy;
  final Failure? departureFailure;
  final bool deleting;
  final bool deleted;
  final Failure? deleteFailure;

  /// Display names for the POIs already in the loaded itinerary (best effort).
  final Map<int, String> poiNames;
  final List<TourWarning>? liveWarnings;
  final List<TourItineraryLeg>? liveLegs;
  final bool warningsChecking;
  final Failure? warningsFailure;

  List<TourWarning> get effectiveWarnings =>
      liveWarnings ?? detail?.warnings ?? const [];

  List<TourItineraryLeg> get effectiveLegs => liveLegs ?? const [];

  bool get mutationBusy =>
      detailStatus == TourPackageDetailStatus.loading ||
      status == CreateTourPackageStatus.submitting ||
      reviewStatus == TourReviewStatus.submitting ||
      mediaBusy ||
      departureBusy ||
      deleting;
  bool get locked =>
      detail != null &&
      (!detail!.status.isEditable ||
          reviewStatus == TourReviewStatus.submitted ||
          reviewStatus == TourReviewStatus.uncertain);

  /// Nullable fields use a sentinel so `null` can mean "clear" while omission means "keep".
  CreateTourPackageState copyWith({
    CreateTourPackageStatus? status,
    Object? failure = _keep,
    int? tourId,
    TourPackageOptionsStatus? optionsStatus,
    TourPackageOptions? options,
    Object? optionsFailure = _keep,
    TourPackageDetailStatus? detailStatus,
    TourPackageDetail? detail,
    Object? pendingChangeId = _keep,
    Object? detailFailure = _keep,
    List<TourMediaItem>? media,
    bool? mediaBusy,
    Object? mediaFailure = _keep,
    TourReviewStatus? reviewStatus,
    Object? reviewFailure = _keep,
    bool? departureBusy,
    Object? departureFailure = _keep,
    bool? deleting,
    bool? deleted,
    Object? deleteFailure = _keep,
    Map<int, String>? poiNames,
    Object? liveWarnings = _keep,
    Object? liveLegs = _keep,
    bool? warningsChecking,
    Object? warningsFailure = _keep,
  }) => CreateTourPackageState(
    status: status ?? this.status,
    failure: identical(failure, _keep) ? this.failure : failure as Failure?,
    tourId: tourId ?? this.tourId,
    optionsStatus: optionsStatus ?? this.optionsStatus,
    options: options ?? this.options,
    optionsFailure: identical(optionsFailure, _keep)
        ? this.optionsFailure
        : optionsFailure as Failure?,
    detailStatus: detailStatus ?? this.detailStatus,
    detail: detail ?? this.detail,
    pendingChangeId: identical(pendingChangeId, _keep)
        ? this.pendingChangeId
        : pendingChangeId as int?,
    detailFailure: identical(detailFailure, _keep)
        ? this.detailFailure
        : detailFailure as Failure?,
    media: media ?? this.media,
    mediaBusy: mediaBusy ?? this.mediaBusy,
    mediaFailure: identical(mediaFailure, _keep)
        ? this.mediaFailure
        : mediaFailure as Failure?,
    reviewStatus: reviewStatus ?? this.reviewStatus,
    reviewFailure: identical(reviewFailure, _keep)
        ? this.reviewFailure
        : reviewFailure as Failure?,
    departureBusy: departureBusy ?? this.departureBusy,
    departureFailure: identical(departureFailure, _keep)
        ? this.departureFailure
        : departureFailure as Failure?,
    deleting: deleting ?? this.deleting,
    deleted: deleted ?? this.deleted,
    deleteFailure: identical(deleteFailure, _keep)
        ? this.deleteFailure
        : deleteFailure as Failure?,
    poiNames: poiNames ?? this.poiNames,
    liveWarnings: identical(liveWarnings, _keep)
        ? this.liveWarnings
        : liveWarnings as List<TourWarning>?,
    liveLegs: identical(liveLegs, _keep)
        ? this.liveLegs
        : liveLegs as List<TourItineraryLeg>?,
    warningsChecking: warningsChecking ?? this.warningsChecking,
    warningsFailure: identical(warningsFailure, _keep)
        ? this.warningsFailure
        : warningsFailure as Failure?,
  );

  @override
  List<Object?> get props => [
    status,
    failure,
    tourId,
    optionsStatus,
    options,
    optionsFailure,
    detailStatus,
    detail,
    pendingChangeId,
    detailFailure,
    media,
    mediaBusy,
    mediaFailure,
    reviewStatus,
    reviewFailure,
    departureBusy,
    departureFailure,
    deleting,
    deleted,
    deleteFailure,
    poiNames,
    liveWarnings,
    liveLegs,
    warningsChecking,
    warningsFailure,
  ];
}
