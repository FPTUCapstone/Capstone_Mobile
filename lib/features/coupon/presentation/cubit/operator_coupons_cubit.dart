import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/domain/repositories/coupon_repository.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/operator_coupons_state.dart';

/// UC-39 Coupon list and lifecycle activation toggle for Tour Operator.
final class OperatorCouponsCubit extends Cubit<OperatorCouponsState> {
  OperatorCouponsCubit({required CouponRepository repository})
    : _repository = repository,
      super(const OperatorCouponsState());

  final CouponRepository _repository;
  int _epoch = 0;

  Future<void> load() async {
    final epoch = ++_epoch;
    emit(
      state.copyWith(
        status: OperatorCouponsLoadStatus.loading,
        clearFailure: true,
        clearNotice: true,
        clearActionError: true,
      ),
    );
    try {
      final coupons = await _repository.listCoupons();
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: OperatorCouponsLoadStatus.loaded,
          coupons: coupons,
          clearFailure: true,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: OperatorCouponsLoadStatus.failure,
          failure: failure,
        ),
      );
    }
  }

  Future<void> setActivation(
    OperatorCoupon coupon, {
    required bool activate,
  }) async {
    if (state.updatingCouponId != null) return;
    emit(
      state.copyWith(
        updatingCouponId: coupon.couponId,
        clearNotice: true,
        clearActionError: true,
      ),
    );
    try {
      final updated = await _repository.setCouponActivation(
        coupon.couponId,
        activate: activate,
      );
      if (isClosed) return;
      final next = state.coupons
          .map((item) => item.couponId == updated.couponId ? updated : item)
          .toList(growable: false);
      emit(
        state.copyWith(
          coupons: next,
          clearUpdatingCouponId: true,
          noticeMessage: activate
              ? 'Đã kích hoạt lại mã ${updated.code}.'
              : 'Đã tạm ngưng mã ${updated.code}.',
        ),
      );
    } on Failure catch (failure) {
      if (isClosed) return;
      emit(
        state.copyWith(
          clearUpdatingCouponId: true,
          actionErrorMessage: failure.message,
        ),
      );
    }
  }

  void replaceCoupon(OperatorCoupon updated) {
    if (isClosed) return;
    final found = state.coupons.any((c) => c.couponId == updated.couponId);
    final next = found
        ? state.coupons
              .map((item) => item.couponId == updated.couponId ? updated : item)
              .toList(growable: false)
        : [updated, ...state.coupons];
    emit(
      state.copyWith(
        status: OperatorCouponsLoadStatus.loaded,
        coupons: next,
        clearActionError: true,
      ),
    );
  }

  void clearFeedback() {
    if (isClosed) return;
    emit(state.copyWith(clearNotice: true, clearActionError: true));
  }
}
