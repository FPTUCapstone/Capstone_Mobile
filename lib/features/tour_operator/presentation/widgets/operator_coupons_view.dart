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
import 'package:trip_mate_mobile/features/coupon/presentation/widgets/coupon_status_confirm_sheet.dart';
import 'package:trip_mate_mobile/features/coupon/resources/coupon_vi.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

enum _CouponFilter { all, active, inactive, scheduled, expired }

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
  _CouponFilter _activeFilter = _CouponFilter.all;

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
    if (!mounted) return;
    if (updated != null) {
      _cubit?.replaceCoupon(updated);
    } else {
      // Leaving without saving can still follow an activate/deactivate on the edit page.
      await _cubit?.load();
    }
  }

  Future<void> _confirmStatusToggle(
    BuildContext context,
    OperatorCoupon coupon, {
    required bool activate,
  }) async {
    final confirmed = await showCouponStatusConfirmSheet(
      context,
      coupon: coupon,
      activate: activate,
      confirmKey: Key(
        activate
            ? 'confirm_activate_coupon_${coupon.couponId}'
            : 'confirm_deactivate_coupon_${coupon.couponId}',
      ),
    );
    if ((confirmed ?? false) && mounted) {
      await _cubit?.setActivation(coupon, activate: activate);
    }
  }

  _CouponFilter _classifyCoupon(OperatorCoupon coupon, DateTime nowUtc) {
    if (coupon.isEffectivelyExpired(nowUtc)) return _CouponFilter.expired;
    if (coupon.status == OperatorCouponStatus.disabled) {
      return _CouponFilter.inactive;
    }
    if (coupon.isScheduled(nowUtc)) return _CouponFilter.scheduled;
    return _CouponFilter.active;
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
        bottomNavigationBar: _createBottomBar(
          context,
          tm,
          onPressed: () => _openCreate(context),
        ),
        body: const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: AppEmptyState(
              icon: Icons.confirmation_number_outlined,
              title: CouponVi.emptyTitle,
              message: CouponVi.emptyMessage,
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
            bottomNavigationBar: _createBottomBar(
              context,
              tm,
              onPressed: () => _openCreate(context),
            ),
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
                            state.failure?.message ?? CouponVi.loadListError,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: cubit.load,
                        icon: const Icon(Icons.refresh),
                        label: const Text(CouponVi.retry),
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
                      title: CouponVi.emptyTitle,
                      message: CouponVi.emptyMessage,
                    ),
                  ),
                ),
              OperatorCouponsLoadStatus.loaded => _buildLoadedList(
                context,
                tm,
                state,
                cubit,
              ),
            },
          );
        },
      ),
    );
  }

  Widget _buildLoadedList(
    BuildContext context,
    TripMateColors tm,
    OperatorCouponsState state,
    OperatorCouponsCubit cubit,
  ) {
    final nowUtc = DateTime.now().toUtc();
    final counts = <_CouponFilter, int>{
      _CouponFilter.all: state.coupons.length,
      _CouponFilter.active: 0,
      _CouponFilter.inactive: 0,
      _CouponFilter.scheduled: 0,
      _CouponFilter.expired: 0,
    };
    for (final coupon in state.coupons) {
      final bucket = _classifyCoupon(coupon, nowUtc);
      counts[bucket] = (counts[bucket] ?? 0) + 1;
    }

    final filteredCoupons = _activeFilter == _CouponFilter.all
        ? state.coupons
        : state.coupons
              .where((c) => _classifyCoupon(c, nowUtc) == _activeFilter)
              .toList(growable: false);

    final filterSpecs = [
      (
        _CouponFilter.all,
        '${CouponVi.filterAll} (${counts[_CouponFilter.all]})',
      ),
      (_CouponFilter.active, CouponVi.filterActive),
      (_CouponFilter.inactive, CouponVi.filterInactive),
      (_CouponFilter.scheduled, CouponVi.filterScheduled),
      (_CouponFilter.expired, CouponVi.filterExpired),
    ];

    return RefreshIndicator(
      onRefresh: cubit.load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        children: [
          // Horizontal Coastal Status Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                for (final (filter, label) in filterSpecs)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      key: Key('coupon_filter_${filter.name}'),
                      label: Text(label),
                      selected: _activeFilter == filter,
                      showCheckmark: false,
                      selectedColor: tm.brandTeal,
                      backgroundColor: tm.surfaceCard,
                      side: BorderSide(
                        color: _activeFilter == filter
                            ? tm.brandTeal
                            : tm.borderSubtle,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _activeFilter == filter
                            ? tm.textOnBrand
                            : tm.textSecondary,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      onSelected: (_) => setState(() => _activeFilter = filter),
                    ),
                  ),
              ],
            ),
          ),
          if (filteredCoupons.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: AppEmptyState(
                icon: Icons.filter_list_off_outlined,
                title: CouponVi.emptyFilteredTitle,
                message: CouponVi.emptyFilteredMessage,
              ),
            )
          else
            for (final coupon in filteredCoupons)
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
    );
  }

  Widget _createBottomBar(
    BuildContext context,
    TripMateColors tm, {
    required VoidCallback onPressed,
  }) => Container(
    decoration: BoxDecoration(
      color: tm.surfaceCard,
      border: Border(top: BorderSide(color: tm.borderSubtle)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: FilledButton.icon(
          key: const Key('create_coupon_cta_button'),
          onPressed: onPressed,
          icon: const Icon(Icons.add),
          label: const Text(
            CouponVi.createCouponButton,
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            backgroundColor: tm.brandTeal,
            foregroundColor: tm.textOnBrand,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    ),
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
        ? (CouponVi.statusExpired, StatusBadgeType.neutral)
        : coupon.status == OperatorCouponStatus.disabled
        ? (CouponVi.statusInactive, StatusBadgeType.warning)
        : coupon.isScheduled(nowUtc)
        ? (CouponVi.statusScheduled, StatusBadgeType.info)
        : (CouponVi.statusActive, StatusBadgeType.success);
    final discountText = coupon.discountType == CouponDiscountType.percentage
        ? 'Giảm ${_formatPlainNumber(coupon.discountValue)}%'
              '${coupon.maxDiscountAmount != null ? ' · Tối đa ${_formatVnd(coupon.maxDiscountAmount!)}' : ''}'
        : 'Giảm ${_formatVnd(coupon.discountValue)}';
    final usageText = CouponVi.usageProgress(
      coupon.usedCount,
      coupon.usageLimit,
    );
    final localEnd = coupon.validToUtc.toLocal();
    final formattedDate = MaterialLocalizations.of(
      context,
    ).formatMediumDate(localEnd);
    final validUntil = isExpired
        ? CouponVi.expiredPrefix(formattedDate)
        : CouponVi.validUntilPrefix(formattedDate);
    final progress = (coupon.usageLimit != null && coupon.usageLimit! > 0)
        ? (coupon.usedCount / coupon.usageLimit!).clamp(0.0, 1.0)
        : null;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isActive ? tm.tealSoftContainer : tm.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isActive
                        ? tm.brandTeal.withValues(alpha: 0.28)
                        : tm.borderSubtle,
                  ),
                ),
                child: Text(
                  coupon.code,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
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
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: tm.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            discountText,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: tm.brandTeal,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // Wraps on narrow phones or enlarged text instead of overflowing.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: 2,
            children: [
              Text(
                validUntil,
                style: TextStyle(fontSize: 11.5, color: tm.textMuted),
              ),
              Text(
                usageText,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: tm.textPrimary,
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress == 0 ? 0 : progress.clamp(0.06, 1.0),
                minHeight: 5,
                backgroundColor: tm.surfaceElevated,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isExpired ? tm.textMuted : tm.brandTeal,
                ),
              ),
            ),
          ],
          Divider(height: 20, color: tm.borderSubtle),
          Wrap(
            alignment: WrapAlignment.end,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                key: Key('edit_coupon_${coupon.couponId}'),
                onPressed: isBusy ? null : () => _openEdit(context, coupon),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text(CouponVi.editButton),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              if (coupon.canDeactivate(nowUtc)) ...[
                const SizedBox(width: AppSpacing.xs),
                TextButton.icon(
                  key: Key('deactivate_coupon_${coupon.couponId}'),
                  onPressed: isBusy
                      ? null
                      : () => _confirmStatusToggle(
                          context,
                          coupon,
                          activate: false,
                        ),
                  icon: Icon(
                    Icons.pause_circle_outline,
                    size: 16,
                    color: tm.error,
                  ),
                  label: Text(
                    CouponVi.deactivateButton,
                    style: TextStyle(
                      color: tm.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: tm.errorContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ] else if (coupon.canActivate(nowUtc)) ...[
                const SizedBox(width: AppSpacing.xs),
                FilledButton.icon(
                  key: Key('activate_coupon_${coupon.couponId}'),
                  onPressed: isBusy
                      ? null
                      : () => _confirmStatusToggle(
                          context,
                          coupon,
                          activate: true,
                        ),
                  icon: const Icon(Icons.play_circle_outline, size: 16),
                  label: const Text(CouponVi.activateButton),
                  style: FilledButton.styleFrom(
                    backgroundColor: tm.brandTeal,
                    foregroundColor: tm.textOnBrand,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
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
        discount: 'Giảm 100.000 ₫',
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
      bottomNavigationBar: _createBottomBar(
        context,
        tm,
        onPressed: () => context.push(AppRoutes.createCoupon),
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
                CouponVi.listTitle,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tm.textPrimary,
                ),
              ),
              Text(
                CouponVi.countSummary(coupons.length),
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
                          label: c.isActive
                              ? CouponVi.statusActive
                              : CouponVi.statusExpired,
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
      (_) => '.',
    );
    return '$grouped ₫';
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
