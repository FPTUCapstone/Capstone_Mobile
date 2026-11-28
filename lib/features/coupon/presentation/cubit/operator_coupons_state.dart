import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';

enum OperatorCouponsLoadStatus { initial, loading, loaded, failure }

final class OperatorCouponsState extends Equatable {
  const OperatorCouponsState({
    this.status = OperatorCouponsLoadStatus.initial,
    this.coupons = const [],
    this.failure,
    this.updatingCouponId,
    this.noticeMessage,
    this.actionErrorMessage,
  });

  final OperatorCouponsLoadStatus status;
  final List<OperatorCoupon> coupons;
  final Failure? failure;
  final int? updatingCouponId;
  final String? noticeMessage;
  final String? actionErrorMessage;

  OperatorCouponsState copyWith({
    OperatorCouponsLoadStatus? status,
    List<OperatorCoupon>? coupons,
    Failure? failure,
    bool clearFailure = false,
    int? updatingCouponId,
    bool clearUpdatingCouponId = false,
    String? noticeMessage,
    bool clearNotice = false,
    String? actionErrorMessage,
    bool clearActionError = false,
  }) => OperatorCouponsState(
    status: status ?? this.status,
    coupons: coupons ?? this.coupons,
    failure: clearFailure ? null : failure ?? this.failure,
    updatingCouponId: clearUpdatingCouponId
        ? null
        : updatingCouponId ?? this.updatingCouponId,
    noticeMessage: clearNotice ? null : noticeMessage ?? this.noticeMessage,
    actionErrorMessage: clearActionError
        ? null
        : actionErrorMessage ?? this.actionErrorMessage,
  );

  @override
  List<Object?> get props => [
    status,
    coupons,
    failure,
    updatingCouponId,
    noticeMessage,
    actionErrorMessage,
  ];
}
