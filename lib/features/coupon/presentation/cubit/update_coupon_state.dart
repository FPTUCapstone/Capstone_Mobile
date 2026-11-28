import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/eligible_coupon_tour.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';

enum UpdateCouponStatus {
  initial,
  loading,
  loadFailure,
  ready,
  submitting,
  saved,
  submissionFailure,
}

final class UpdateCouponState extends Equatable {
  const UpdateCouponState({
    this.status = UpdateCouponStatus.initial,
    this.coupon,
    this.tours = const [],
    this.failure,
    this.noticeMessage,
  });

  final UpdateCouponStatus status;
  final OperatorCoupon? coupon;
  final List<EligibleCouponTour> tours;
  final Failure? failure;
  final String? noticeMessage;

  UpdateCouponState copyWith({
    UpdateCouponStatus? status,
    OperatorCoupon? coupon,
    List<EligibleCouponTour>? tours,
    Failure? failure,
    bool clearFailure = false,
    String? noticeMessage,
    bool clearNotice = false,
  }) => UpdateCouponState(
    status: status ?? this.status,
    coupon: coupon ?? this.coupon,
    tours: tours ?? this.tours,
    failure: clearFailure ? null : failure ?? this.failure,
    noticeMessage: clearNotice ? null : noticeMessage ?? this.noticeMessage,
  );

  @override
  List<Object?> get props => [status, coupon, tours, failure, noticeMessage];
}
