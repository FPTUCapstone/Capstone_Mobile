import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/eligible_coupon_tour.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/domain/repositories/coupon_repository.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/pages/update_coupon_page.dart';
import 'package:trip_mate_mobile/features/tour_operator/presentation/widgets/operator_coupons_view.dart';

OperatorCoupon _coupon({
  int id = 10,
  String code = 'SUMMER15',
  String name = 'Summer Deal',
  OperatorCouponStatus status = OperatorCouponStatus.active,
  int usedCount = 5,
  int? usageLimit = 20,
  DateTime? validToUtc,
}) => OperatorCoupon(
  couponId: id,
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
  validToUtc: validToUtc ?? DateTime.utc(2027, 12, 31),
  status: status,
  createdAtUtc: DateTime.utc(2026, 11, 1),
  updatedAtUtc: DateTime.utc(2026, 11, 2),
  applicableTourIds: const [1],
);

void main() {
  // Audit 2026-12-02 bug #15: the code/status and validity/usage rows overflowed.
  testWidgets('a coupon card fits a narrow phone with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeRepo([
      _coupon(id: 10, code: 'TETNGUYENDAN2027SALE', usageLimit: 100000),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: OperatorCouponsView(repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TETNGUYENDAN2027SALE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Audit 2026-12-02 bug #4: the status changed on the edit page stayed stale in the list.
  testWidgets(
    'a status toggled on the edit page shows in the list after going back',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _FakeRepo([_coupon(id: 10)]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: OperatorCouponsView(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_coupon_10')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('update_coupon_deactivate_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_deactivate_coupon')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Hủy'));
      await tester.pumpAndSettle();

      expect(find.byType(UpdateCouponPage), findsNothing);
      expect(find.text('TẠM NGƯNG'), findsOneWidget);
      expect(find.byKey(const Key('activate_coupon_10')), findsOneWidget);
    },
  );

  testWidgets(
    'OperatorCouponsView lists owned coupons, deactivates with confirmation, reactivates, and opens UpdateCouponPage',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRepo([
        _coupon(id: 10, code: 'SUMMER15', status: OperatorCouponStatus.active),
        _coupon(
          id: 11,
          code: 'EXPIRED10',
          status: OperatorCouponStatus.expired,
          validToUtc: DateTime.utc(2025, 1, 1),
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: OperatorCouponsView(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SUMMER15'), findsOneWidget);
      expect(find.text('EXPIRED10'), findsOneWidget);
      // Expired coupon must not offer activate or deactivate button
      expect(find.byKey(const Key('activate_coupon_11')), findsNothing);
      expect(find.byKey(const Key('deactivate_coupon_11')), findsNothing);

      // Deactivate active coupon with BR-100 confirmation dialog
      await tester.tap(find.byKey(const Key('deactivate_coupon_10')));
      await tester.pumpAndSettle();
      expect(find.text('Tạm ngưng mã giảm giá?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_deactivate_coupon_10')));
      await tester.pumpAndSettle();

      expect(find.text('TẠM NGƯNG'), findsOneWidget);
      expect(find.byKey(const Key('activate_coupon_10')), findsOneWidget);

      // Reactivate disabled non-expired coupon via Coastal confirmation sheet
      await tester.tap(find.byKey(const Key('activate_coupon_10')));
      await tester.pumpAndSettle();
      expect(find.text('Kích hoạt lại mã giảm giá?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_activate_coupon_10')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('deactivate_coupon_10')), findsOneWidget);

      // Filter chips narrow the coupon list cleanly
      await tester.tap(find.byKey(const Key('coupon_filter_expired')));
      await tester.pumpAndSettle();
      expect(find.text('EXPIRED10'), findsOneWidget);
      expect(find.text('SUMMER15'), findsNothing);
      await tester.tap(find.byKey(const Key('coupon_filter_all')));
      await tester.pumpAndSettle();

      // Navigate into UpdateCouponPage and save updated fields
      await tester.tap(find.byKey(const Key('edit_coupon_10')));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateCouponPage), findsOneWidget);
      expect(
        find.byKey(const Key('update_coupon_code_readonly')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('update_coupon_preservation_banner')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('update_coupon_name_field')),
        'Autumn Mega Deal',
      );
      await tester.tap(find.byKey(const Key('update_coupon_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Autumn Mega Deal'), findsOneWidget);
      expect(repo.lastUpdatedInput?.name, 'Autumn Mega Deal');
    },
  );

  testWidgets(
    'UpdateCouponPage blocks reducing usageLimit below usedCount (BR-99)',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRepo([_coupon(id: 10, usedCount: 8, usageLimit: 20)]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider(
            create: (_) => UpdateCouponCubit(repository: repo),
            child: const UpdateCouponPage(couponId: 10),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('update_coupon_usage_limit_field')),
        '5',
      );
      await tester.tap(find.byKey(const Key('update_coupon_save_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Giới hạn lượt dùng không thể nhỏ hơn số lượt đã dùng (8).'),
        findsOneWidget,
      );
      expect(repo.lastUpdatedInput, isNull);
    },
  );
}

final class _FakeRepo implements CouponRepository {
  _FakeRepo(this.coupons);
  final List<OperatorCoupon> coupons;
  UpdateCouponInput? lastUpdatedInput;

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
    lastUpdatedInput = input;
    final index = coupons.indexWhere((c) => c.couponId == couponId);
    final current = coupons[index];
    final updated = OperatorCoupon(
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
    coupons[index] = updated;
    return updated;
  }

  @override
  Future<OperatorCoupon> setCouponActivation(
    int couponId, {
    required bool activate,
  }) async {
    final index = coupons.indexWhere((c) => c.couponId == couponId);
    final current = coupons[index];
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
    coupons[index] = updated;
    return updated;
  }
}
