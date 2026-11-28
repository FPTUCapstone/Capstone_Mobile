import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/domain/repositories/coupon_repository.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/create_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/operator_coupons_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/operator_coupons_state.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/pages/create_coupon_page.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/pages/update_coupon_page.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

/// Promotional Coupons Management view for Tour Operator (UC-38 & UC-39, SRS #84/#86).
class OperatorCouponsView extends StatefulWidget {
  const OperatorCouponsView({
    this.isDemoMode = false,
    this.repository,
    this.cubit,
    super.key,
  });

  final bool isDemoMode;
  final CouponRepository? repository;
  final OperatorCouponsCubit? cubit;

  @override
  State<OperatorCouponsView> createState() => _OperatorCouponsViewState();
}

class _OperatorCouponsViewState extends State<OperatorCouponsView> {
  OperatorCouponsCubit? _cubit;
  CouponRepository? _resolvedRepository;
  bool _ownsCubit = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isDemoMode) {
      if (widget.cubit != null) {
        _cubit = widget.cubit;
        _resolvedRepository =
            widget.repository ?? locateOptional<CouponRepository>();
      } else {
        final repo = widget.repository ?? locateOptional<CouponRepository>();
        _resolvedRepository = repo;
        if (repo != null) {
          _cubit = OperatorCouponsCubit(repository: repo)..load();
          _ownsCubit = true;
        }
      }
    }
  }

  @override
  void dispose() {
    if (_ownsCubit) {
      _cubit?.close();
    }
    super.dispose();
  }

  Future<void> _openCreate(BuildContext context) async {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      await router.push(AppRoutes.createCoupon);
    } else if (_resolvedRepository != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => BlocProvider(
            create: (_) => CreateCouponCubit(repository: _resolvedRepository!),
            child: const CreateCouponPage(),
          ),
        ),
      );
    }
    if (mounted && _cubit != null) {
      await _cubit!.load();
    }
  }

  Future<void> _openEdit(BuildContext context, OperatorCoupon coupon) async {
    OperatorCoupon? updated;
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      updated = await router.push<OperatorCoupon>(
        AppRoutes.editCoupon(coupon.couponId),
      );
    } else if (_resolvedRepository != null) {
      updated = await Navigator.of(context).push<OperatorCoupon>(
        MaterialPageRoute<OperatorCoupon>(
          builder: (_) => BlocProvider(
            create: (_) => UpdateCouponCubit(repository: _resolvedRepository!),
            child: UpdateCouponPage(couponId: coupon.couponId),
          ),
        ),
      );
    }
    if (mounted && updated != null) {
      _cubit?.replaceCoupon(updated);
    }
  }

  Future<void> _confirmDeactivate(
    BuildContext context,
    OperatorCoupon coupon,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tạm ngưng mã giảm giá?'),
        content: Text(
          'Mã ${coupon.code} sẽ ngừng áp dụng cho các đơn đặt tour mới. '
          'Đơn đặt đã áp dụng mã trước đó vẫn được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: Key('confirm_deactivate_coupon_${coupon.couponId}'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Tạm ngưng'),
          ),
        ],
      ),
    );
    if ((confirmed ?? false) && mounted) {
      await _cubit?.setActivation(coupon, activate: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tm = context.tmColors;
    if (widget.isDemoMode) {
      return _buildDemoView(context, tm);
    }

    final cubit = _cubit;
    if (cubit == null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: _createFab(context, tm),
        body: const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: AppEmptyState(
              icon: Icons.confirmation_number_outlined,
              title: 'Chưa có mã khuyến mãi',
              message:
                  'Hiện chưa có mã khuyến mãi nào. Bạn có thể tạo mã ưu đãi mới cho các gói tour của mình.',
            ),
          ),
        ),
      );
    }

    return BlocProvider.value(
      value: cubit,
      child: BlocConsumer<OperatorCouponsCubit, OperatorCouponsState>(
        listenWhen: (previous, current) =>
            previous.noticeMessage != current.noticeMessage ||
            previous.actionErrorMessage != current.actionErrorMessage,
        listener: (context, state) {
          final message = state.noticeMessage ?? state.actionErrorMessage;
          if (message != null) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(message)));
            cubit.clearFeedback();
          }
        },
        builder: (context, state) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            floatingActionButton: _createFab(context, tm),
            body: switch (state.status) {
              OperatorCouponsLoadStatus.initial ||
              OperatorCouponsLoadStatus.loading => const Center(
                child: CircularProgressIndicator(),
              ),
              OperatorCouponsLoadStatus.failure => Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppAlert(
                        type: AppAlertType.error,
                        message:
                            state.failure?.message ??
                            'Không thể tải danh sách mã khuyến mãi.',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: cubit.load,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              ),
              OperatorCouponsLoadStatus.loaded when state.coupons.isEmpty =>
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Center(
                    child: AppEmptyState(
                      icon: Icons.confirmation_number_outlined,
                      title: 'Chưa có mã khuyến mãi',
                      message:
                          'Hiện chưa có mã khuyến mãi nào. Bạn có thể tạo mã ưu đãi mới cho các gói tour của mình.',
                    ),
                  ),
                ),
              OperatorCouponsLoadStatus.loaded => RefreshIndicator(
                onRefresh: cubit.load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    96,
                  ),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Mã khuyến mãi',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: tm.textPrimary,
                              ),
                        ),
                        Text(
                          '${state.coupons.length} mã giảm giá',
                          style: TextStyle(fontSize: 12, color: tm.textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final coupon in state.coupons)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _buildLiveCouponCard(
                          context,
                          tm,
                          coupon,
                          isBusy: state.updatingCouponId == coupon.couponId,
                        ),
                      ),
                  ],
                ),
              ),
            },
          );
        },
      ),
    );
  }

  Widget _createFab(BuildContext context, TripMateColors tm) =>
      FloatingActionButton.extended(
        onPressed: () => _openCreate(context),
        icon: const Icon(Icons.add),
        label: const Text('Tạo mã giảm giá'),
        backgroundColor: tm.brandTeal,
        foregroundColor: tm.textOnBrand,
      );

  Widget _buildLiveCouponCard(
    BuildContext context,
    TripMateColors tm,
    OperatorCoupon coupon, {
    required bool isBusy,
  }) {
    final nowUtc = DateTime.now().toUtc();
    final isExpired = coupon.isEffectivelyExpired(nowUtc);
    final isActive = coupon.status == OperatorCouponStatus.active && !isExpired;
    final badge = isExpired
        ? ('HẾT HẠN', StatusBadgeType.neutral)
        : coupon.status == OperatorCouponStatus.disabled
        ? ('TẠM NGƯNG', StatusBadgeType.warning)
        : coupon.isScheduled(nowUtc)
        ? ('SẮP DIỄN RA', StatusBadgeType.info)
        : ('ĐANG ÁP DỤNG', StatusBadgeType.success);
    final discountText = coupon.discountType == CouponDiscountType.percentage
        ? 'Giảm ${_formatPlainNumber(coupon.discountValue)}%'
              '${coupon.maxDiscountAmount != null ? ' (tối đa ${_formatVnd(coupon.maxDiscountAmount!)})' : ''}'
        : 'Giảm ${_formatVnd(coupon.discountValue)}';
    final usageText = coupon.usageLimit != null
        ? 'Đã dùng ${coupon.usedCount} / ${coupon.usageLimit} lượt'
        : 'Đã dùng ${coupon.usedCount} lượt';
    final localEnd = coupon.validToUtc.toLocal();
    final validUntil =
        '${isExpired ? 'Đã hết hạn' : 'Hạn dùng'}: '
        '${MaterialLocalizations.of(context).formatMediumDate(localEnd)}';

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isActive ? tm.tealSoftContainer : tm.surfaceElevated,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isActive
                        ? tm.brandTeal.withValues(alpha: 0.3)
                        : tm.borderSubtle,
                  ),
                ),
                child: Text(
                  coupon.code,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: isActive ? tm.brandTeal : tm.textMuted,
                  ),
                ),
              ),
              StatusBadge(label: badge.$1, type: badge.$2),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            coupon.name,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: tm.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            discountText,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: tm.brandTeal,
            ),
          ),
          Divider(height: 18, color: tm.borderSubtle),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                validUntil,
                style: TextStyle(fontSize: 11, color: tm.textMuted),
              ),
              Text(
                usageText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: tm.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                key: Key('edit_coupon_${coupon.couponId}'),
                onPressed: isBusy ? null : () => _openEdit(context, coupon),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Chỉnh sửa'),
              ),
              if (coupon.canDeactivate(nowUtc)) ...[
                const SizedBox(width: AppSpacing.xs),
                TextButton.icon(
                  key: Key('deactivate_coupon_${coupon.couponId}'),
                  onPressed: isBusy
                      ? null
                      : () => _confirmDeactivate(context, coupon),
                  icon: const Icon(Icons.pause_circle_outline, size: 16),
                  label: const Text('Tạm ngưng'),
                ),
              ] else if (coupon.canActivate(nowUtc)) ...[
                const SizedBox(width: AppSpacing.xs),
                FilledButton.tonalIcon(
                  key: Key('activate_coupon_${coupon.couponId}'),
                  onPressed: isBusy
                      ? null
                      : () => _cubit?.setActivation(coupon, activate: true),
                  icon: const Icon(Icons.play_circle_outline, size: 16),
                  label: const Text('Kích hoạt'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDemoView(BuildContext context, TripMateColors tm) {
    final coupons = [
      _CouponData(
        code: 'DANANG2026',
        discount: 'Giảm 15%',
        description: 'Áp dụng cho tất cả các tour khởi hành từ Đà Nẵng',
        validUntil: 'Hạn dùng: 31/12/2026',
        usage: 'Đã dùng 24 / 50 lượt',
        isActive: true,
      ),
      _CouponData(
        code: 'SUMMERTRIP',
        discount: 'Giảm 100.000 đ',
        description: 'Đơn đặt từ 2 khách trở lên cho Tour Hội An',
        validUntil: 'Hạn dùng: 30/11/2026',
        usage: 'Đã dùng 48 / 50 lượt',
        isActive: true,
      ),
      _CouponData(
        code: 'EARLYBIRD',
        discount: 'Giảm 10%',
        description: 'Đặt tour trước 7 ngày khởi hành',
        validUntil: 'Đã hết hạn: 30/09/2026',
        usage: 'Đã dùng 30 / 30 lượt',
        isActive: false,
      ),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.createCoupon),
        icon: const Icon(Icons.add),
        label: const Text('Tạo mã giảm giá'),
        backgroundColor: tm.brandTeal,
        foregroundColor: tm.textOnBrand,
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.md),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: tm.warningContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tm.warning.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: tm.warning, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '[DỮ LIỆU THỬ NGHIỆM - DEMO] Danh sách mã giảm giá dưới đây là dữ liệu mẫu.',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: tm.warning,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Mã khuyến mãi',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tm.textPrimary,
                ),
              ),
              Text(
                '${coupons.length} mã giảm giá',
                style: TextStyle(fontSize: 12, color: tm.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final c in coupons)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: c.isActive
                                ? tm.tealSoftContainer
                                : tm.surfaceElevated,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: c.isActive
                                  ? tm.brandTeal.withValues(alpha: 0.3)
                                  : tm.borderSubtle,
                            ),
                          ),
                          child: Text(
                            c.code,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: c.isActive ? tm.brandTeal : tm.textMuted,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: c.isActive ? 'ĐANG ÁP DỤNG' : 'HẾT HẠN',
                          type: c.isActive
                              ? StatusBadgeType.success
                              : StatusBadgeType.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      c.discount,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: tm.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.description,
                      style: TextStyle(fontSize: 12, color: tm.textSecondary),
                    ),
                    Divider(height: 18, color: tm.borderSubtle),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          c.validUntil,
                          style: TextStyle(fontSize: 11, color: tm.textMuted),
                        ),
                        Text(
                          c.usage,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: tm.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _formatPlainNumber(num value) =>
      value == value.toInt() ? value.toInt().toString() : value.toString();

  static String _formatVnd(num value) {
    final digits = value.toStringAsFixed(0);
    final grouped = digits.replaceAllMapped(
      RegExp(r'(?<!^)(?=(\d{3})+$)'),
      (_) => ',',
    );
    return '$grouped đ';
  }
}

class _CouponData {
  const _CouponData({
    required this.code,
    required this.discount,
    required this.description,
    required this.validUntil,
    required this.usage,
    required this.isActive,
  });

  final String code;
  final String discount;
  final String description;
  final String validUntil;
  final String usage;
  final bool isActive;
}
