import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/eligible_coupon_tour.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';

abstract interface class CouponRepository {
  Future<List<EligibleCouponTour>> getEligibleTours();
  Future<String> createCoupon(CouponDraft draft);
  Future<List<OperatorCoupon>> listCoupons();
  Future<OperatorCoupon> getCoupon(int couponId);
  Future<OperatorCoupon> updateCoupon(int couponId, UpdateCouponInput input);
  Future<OperatorCoupon> setCouponActivation(
    int couponId, {
    required bool activate,
  });
}
