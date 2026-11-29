import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';

/// Matches Backend `Voucher.NameMaxLength`.
const int couponNameMaxLength = 120;

/// Matches Backend `VoucherStatus` (`Active`, `Expired`, `Disabled`).
enum OperatorCouponStatus {
  active('Active'),
  expired('Expired'),
  disabled('Disabled');

  const OperatorCouponStatus(this.wireValue);
  final String wireValue;

  static OperatorCouponStatus? tryFromWire(Object? value) {
    if (value is String) {
      for (final status in values) {
        if (status.wireValue == value) return status;
      }
      return null;
    }
    return switch (value) {
      1 => active,
      2 => expired,
      3 => disabled,
      _ => null,
    };
  }
}

final class OperatorCoupon extends Equatable {
  const OperatorCoupon({
    required this.couponId,
    required this.ownerOperatorUserId,
    required this.code,
    required this.name,
    required this.discountType,
    required this.discountValue,
    this.maxDiscountAmount,
    required this.minOrderAmount,
    this.usageLimit,
    this.usageLimitPerUser,
    required this.usedCount,
    required this.validFromUtc,
    this.validFromUtcRaw,
    required this.validToUtc,
    required this.status,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    required this.applicableTourIds,
  });

  final int couponId;
  final int ownerOperatorUserId;
  final String code;
  final String name;
  final CouponDiscountType discountType;
  final num discountValue;
  final num? maxDiscountAmount;
  final num minOrderAmount;
  final int? usageLimit;
  final int? usageLimitPerUser;
  final int usedCount;
  final DateTime validFromUtc;
  final String? validFromUtcRaw;
  final DateTime validToUtc;
  final OperatorCouponStatus status;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;
  final List<int> applicableTourIds;

  bool isEffectivelyExpired([DateTime? nowUtc]) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    return status == OperatorCouponStatus.expired || !validToUtc.isAfter(now);
  }

  bool isScheduled([DateTime? nowUtc]) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    return status == OperatorCouponStatus.active &&
        !isEffectivelyExpired(now) &&
        validFromUtc.isAfter(now);
  }

  bool isStartElapsed([DateTime? nowUtc]) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    return !validFromUtc.isAfter(now);
  }

  bool canDeactivate([DateTime? nowUtc]) =>
      status == OperatorCouponStatus.active && !isEffectivelyExpired(nowUtc);

  bool canActivate([DateTime? nowUtc]) =>
      status == OperatorCouponStatus.disabled && !isEffectivelyExpired(nowUtc);

  @override
  List<Object?> get props => [
    couponId,
    ownerOperatorUserId,
    code,
    name,
    discountType,
    discountValue,
    maxDiscountAmount,
    minOrderAmount,
    usageLimit,
    usageLimitPerUser,
    usedCount,
    validFromUtc,
    validFromUtcRaw,
    validToUtc,
    status,
    createdAtUtc,
    updatedAtUtc,
    applicableTourIds,
  ];
}

final class UpdateCouponInput extends Equatable {
  const UpdateCouponInput({
    required this.name,
    required this.discountType,
    required this.discountValue,
    this.maxDiscountAmount,
    required this.minOrderAmount,
    this.usageLimit,
    this.usageLimitPerUser,
    required this.validFromUtc,
    this.validFromUtcRaw,
    required this.validToUtc,
    required this.applicableTourIds,
  });

  final String name;
  final CouponDiscountType discountType;
  final num discountValue;
  final num? maxDiscountAmount;
  final num minOrderAmount;
  final int? usageLimit;
  final int? usageLimitPerUser;
  final DateTime validFromUtc;
  final String? validFromUtcRaw;
  final DateTime validToUtc;
  final List<int> applicableTourIds;

  Map<String, Object?> toJson() => {
    'name': name.trim(),
    'discountType': discountType == CouponDiscountType.percentage
        ? 'Percentage'
        : 'Flat',
    'discountValue': discountValue,
    'maxDiscountAmount': discountType == CouponDiscountType.percentage
        ? maxDiscountAmount
        : null,
    'minOrderAmount': minOrderAmount,
    'usageLimit': usageLimit,
    'usageLimitPerUser': usageLimitPerUser,
    'validFromUtc': validFromUtcRaw ?? validFromUtc.toUtc().toIso8601String(),
    'validToUtc': validToUtc.toUtc().toIso8601String(),
    'applicableTourIds': applicableTourIds,
  };

  @override
  List<Object?> get props => [
    name,
    discountType,
    discountValue,
    maxDiscountAmount,
    minOrderAmount,
    usageLimit,
    usageLimitPerUser,
    validFromUtc,
    validFromUtcRaw,
    validToUtc,
    applicableTourIds,
  ];
}
