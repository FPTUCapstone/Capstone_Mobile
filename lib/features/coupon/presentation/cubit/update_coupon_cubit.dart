import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/eligible_coupon_tour.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/domain/repositories/coupon_repository.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_state.dart';

/// UC-39 Update, deactivate, and reactivate an owned Tour Operator coupon.
final class UpdateCouponCubit extends Cubit<UpdateCouponState> {
  UpdateCouponCubit({required CouponRepository repository})
    : _repository = repository,
      super(const UpdateCouponState());

  final CouponRepository _repository;
  int _epoch = 0;

  Future<void> load(int couponId) async {
    final epoch = ++_epoch;
    emit(
      state.copyWith(
        status: UpdateCouponStatus.loading,
        clearFailure: true,
        clearNotice: true,
      ),
    );
    try {
      final results = await Future.wait<Object>([
        _repository.getCoupon(couponId),
        _repository.getEligibleTours(),
      ]);
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: UpdateCouponStatus.ready,
          coupon: results[0] as OperatorCoupon,
          tours: results[1] as List<EligibleCouponTour>,
          clearFailure: true,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: UpdateCouponStatus.loadFailure,
          failure: failure,
        ),
      );
    }
  }

  Future<void> save(UpdateCouponInput input) async {
    final coupon = state.coupon;
    if (coupon == null || state.status == UpdateCouponStatus.submitting) return;
    final epoch = ++_epoch;
    emit(
      state.copyWith(
        status: UpdateCouponStatus.submitting,
        clearFailure: true,
        clearNotice: true,
      ),
    );
    try {
      final updated = await _repository.updateCoupon(coupon.couponId, input);
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: UpdateCouponStatus.saved,
          coupon: updated,
          noticeMessage: 'Đã cập nhật mã ${updated.code}.',
          clearFailure: true,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: UpdateCouponStatus.submissionFailure,
          failure: failure,
        ),
      );
    }
  }

  Future<void> setActivation({required bool activate}) async {
    final coupon = state.coupon;
    if (coupon == null || state.status == UpdateCouponStatus.submitting) return;
    final epoch = ++_epoch;
    emit(
      state.copyWith(
        status: UpdateCouponStatus.submitting,
        clearFailure: true,
        clearNotice: true,
      ),
    );
    try {
      final updated = await _repository.setCouponActivation(
        coupon.couponId,
        activate: activate,
      );
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: UpdateCouponStatus.ready,
          coupon: updated,
          noticeMessage: activate
              ? 'Đã kích hoạt lại mã ${updated.code}.'
              : 'Đã tạm ngưng mã ${updated.code}.',
          clearFailure: true,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: UpdateCouponStatus.submissionFailure,
          failure: failure,
        ),
      );
    }
  }
}
