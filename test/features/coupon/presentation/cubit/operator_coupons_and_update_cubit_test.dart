import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/eligible_coupon_tour.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/domain/repositories/coupon_repository.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/operator_coupons_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/operator_coupons_state.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_state.dart';

OperatorCoupon _sampleCoupon({
  int couponId = 10,
  String code = 'SUMMER15',
  String name = 'Summer Deal',
  OperatorCouponStatus status = OperatorCouponStatus.active,
  int usedCount = 3,
  int? usageLimit = 20,
}) => OperatorCoupon(
  couponId: couponId,
  ownerOperatorUserId: 7,
  code: code,
  name: name,
  discountType: CouponDiscountType.percentage,
  discountValue: 15,
  maxDiscountAmount: 150000,
  minOrderAmount: 300000,
  usageLimit: usageLimit,
  usageLimitPerUser: 2,
  usedCount: usedCount,
  validFromUtc: DateTime.utc(2027, 1, 1),
  validToUtc: DateTime.utc(2027, 12, 31),
  status: status,
  createdAtUtc: DateTime.utc(2026, 11, 1),
  updatedAtUtc: DateTime.utc(2026, 11, 2),
  applicableTourIds: const [1],
);

void main() {
  group('OperatorCouponsCubit (UC-39)', () {
    test(
      'loads owned coupons and toggles deactivate/reactivate cleanly',
      () async {
        final repo = _FakeCouponRepository(coupons: [_sampleCoupon()]);
        final cubit = OperatorCouponsCubit(repository: repo);
        addTearDown(cubit.close);

        await cubit.load();
        expect(cubit.state.status, OperatorCouponsLoadStatus.loaded);
        expect(cubit.state.coupons, hasLength(1));

        await cubit.setActivation(cubit.state.coupons.single, activate: false);
        expect(
          cubit.state.coupons.single.status,
          OperatorCouponStatus.disabled,
        );
        expect(cubit.state.noticeMessage, contains('tạm ngưng'));

        await cubit.setActivation(cubit.state.coupons.single, activate: true);
        expect(cubit.state.coupons.single.status, OperatorCouponStatus.active);
        expect(cubit.state.noticeMessage, contains('kích hoạt lại'));
      },
    );

    test(
      'surfaces ConflictFailure when reactivating an expired coupon',
      () async {
        final repo = _FakeCouponRepository(
          coupons: [_sampleCoupon(status: OperatorCouponStatus.disabled)],
          activationFailure: const ConflictFailure(
            'Mã ưu đãi đã hết hạn không thể kích hoạt lại.',
          ),
        );
        final cubit = OperatorCouponsCubit(repository: repo);
        addTearDown(cubit.close);

        await cubit.load();
        await cubit.setActivation(cubit.state.coupons.single, activate: true);

        expect(
          cubit.state.actionErrorMessage,
          'Mã ưu đãi đã hết hạn không thể kích hoạt lại.',
        );
        expect(
          cubit.state.coupons.single.status,
          OperatorCouponStatus.disabled,
        );
      },
    );
  });

  group('UpdateCouponCubit (UC-39)', () {
    test('loads coupon + eligible tours and saves valid update', () async {
      final repo = _FakeCouponRepository(coupons: [_sampleCoupon()]);
      final cubit = UpdateCouponCubit(repository: repo);
      addTearDown(cubit.close);

      await cubit.load(10);
      expect(cubit.state.status, UpdateCouponStatus.ready);
      expect(cubit.state.coupon?.code, 'SUMMER15');
      expect(cubit.state.tours, hasLength(2));

      await cubit.save(
        UpdateCouponInput(
          name: 'Updated Deal',
          discountType: CouponDiscountType.percentage,
          discountValue: 20,
          maxDiscountAmount: 200000,
          minOrderAmount: 300000,
          usageLimit: 50,
          usageLimitPerUser: 2,
          validFromUtc: DateTime.utc(2027, 1, 1),
          validToUtc: DateTime.utc(2027, 12, 31),
          applicableTourIds: const [1, 2],
        ),
      );

      expect(cubit.state.status, UpdateCouponStatus.saved);
      expect(cubit.state.coupon?.name, 'Updated Deal');
      expect(repo.lastUpdateInput?.applicableTourIds, [1, 2]);
    });

    test(
      'maps usage conflict failure without losing loaded form state',
      () async {
        final repo = _FakeCouponRepository(
          coupons: [_sampleCoupon()],
          updateFailure: const ConflictFailure('Số lượt sử dụng đã thay đổi.'),
        );
        final cubit = UpdateCouponCubit(repository: repo);
        addTearDown(cubit.close);

        await cubit.load(10);
        await cubit.save(
          UpdateCouponInput(
            name: 'Updated Deal',
            discountType: CouponDiscountType.percentage,
            discountValue: 20,
            maxDiscountAmount: 200000,
            minOrderAmount: 300000,
            usageLimit: 10,
            usageLimitPerUser: 2,
            validFromUtc: DateTime.utc(2027, 1, 1),
            validToUtc: DateTime.utc(2027, 12, 31),
            applicableTourIds: const [1],
          ),
        );

        expect(cubit.state.status, UpdateCouponStatus.submissionFailure);
        expect(cubit.state.failure, isA<ConflictFailure>());
        expect(cubit.state.tours, hasLength(2));
      },
    );
  });
}

final class _FakeCouponRepository implements CouponRepository {
  _FakeCouponRepository({
    required this.coupons,
    this.updateFailure,
    this.activationFailure,
  });

  final List<OperatorCoupon> coupons;
  final Failure? updateFailure;
  final Failure? activationFailure;
  UpdateCouponInput? lastUpdateInput;

  @override
  Future<String> createCoupon(CouponDraft draft) async => draft.code;

  @override
  Future<List<EligibleCouponTour>> getEligibleTours() async => const [
    EligibleCouponTour(
      id: 1,
      title: 'Da Nang Tour',
      destination: 'Da Nang',
      basePrice: 500000,
    ),
    EligibleCouponTour(
      id: 2,
      title: 'Hoi An Tour',
      destination: 'Hoi An',
      basePrice: 700000,
    ),
  ];

  @override
  Future<List<OperatorCoupon>> listCoupons() async =>
      List.unmodifiable(coupons);

  @override
  Future<OperatorCoupon> getCoupon(int couponId) async =>
      coupons.firstWhere((c) => c.couponId == couponId);

  @override
  Future<OperatorCoupon> updateCoupon(
    int couponId,
    UpdateCouponInput input,
  ) async {
    if (updateFailure != null) throw updateFailure!;
    lastUpdateInput = input;
    final current = coupons.firstWhere((c) => c.couponId == couponId);
    return OperatorCoupon(
      couponId: current.couponId,
      ownerOperatorUserId: current.ownerOperatorUserId,
      code: current.code,
      name: input.name,
      discountType: input.discountType,
      discountValue: input.discountValue,
      maxDiscountAmount: input.maxDiscountAmount,
      minOrderAmount: input.minOrderAmount,
      usageLimit: input.usageLimit,
      usageLimitPerUser: input.usageLimitPerUser,
      usedCount: current.usedCount,
      validFromUtc: input.validFromUtc,
      validToUtc: input.validToUtc,
      status: current.status,
      createdAtUtc: current.createdAtUtc,
      updatedAtUtc: DateTime.utc(2026, 11, 29),
      applicableTourIds: input.applicableTourIds,
    );
  }

  @override
  Future<OperatorCoupon> setCouponActivation(
    int couponId, {
    required bool activate,
  }) async {
    if (activationFailure != null) throw activationFailure!;
    final current = coupons.firstWhere((c) => c.couponId == couponId);
    final updated = OperatorCoupon(
      couponId: current.couponId,
      ownerOperatorUserId: current.ownerOperatorUserId,
      code: current.code,
      name: current.name,
      discountType: current.discountType,
      discountValue: current.discountValue,
      maxDiscountAmount: current.maxDiscountAmount,
      minOrderAmount: current.minOrderAmount,
      usageLimit: current.usageLimit,
      usageLimitPerUser: current.usageLimitPerUser,
      usedCount: current.usedCount,
      validFromUtc: current.validFromUtc,
      validToUtc: current.validToUtc,
      status: activate
          ? OperatorCouponStatus.active
          : OperatorCouponStatus.disabled,
      createdAtUtc: current.createdAtUtc,
      updatedAtUtc: DateTime.utc(2026, 11, 29),
      applicableTourIds: current.applicableTourIds,
    );
    final index = coupons.indexWhere((c) => c.couponId == couponId);
    coupons[index] = updated;
    return updated;
  }
}
