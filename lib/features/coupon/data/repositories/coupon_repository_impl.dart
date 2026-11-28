import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/features/coupon/data/datasources/coupon_remote_data_source.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/eligible_coupon_tour.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/domain/repositories/coupon_repository.dart';

final class CouponRepositoryImpl implements CouponRepository {
  const CouponRepositoryImpl(this._remote);
  final CouponRemoteDataSource _remote;

  @override
  Future<List<EligibleCouponTour>> getEligibleTours() =>
      _guard(_remote.getEligibleTours);

  @override
  Future<String> createCoupon(CouponDraft draft) =>
      _guard(() => _remote.createCoupon(draft));

  @override
  Future<List<OperatorCoupon>> listCoupons() => _guard(_remote.listCoupons);

  @override
  Future<OperatorCoupon> getCoupon(int couponId) =>
      _guard(() => _remote.getCoupon(couponId));

  @override
  Future<OperatorCoupon> updateCoupon(int couponId, UpdateCouponInput input) =>
      _guard(() => _remote.updateCoupon(couponId, input));

  @override
  Future<OperatorCoupon> setCouponActivation(
    int couponId, {
    required bool activate,
  }) => _guard(() => _remote.setCouponActivation(couponId, activate: activate));

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on Object catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }
}
