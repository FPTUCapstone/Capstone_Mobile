import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_state.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/widgets/coupon_status_confirm_sheet.dart';
import 'package:trip_mate_mobile/features/coupon/resources/coupon_vi.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_section_card.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

/// UC-39: Update, deactivate, and reactivate an owned coupon (SRS #86).
final class UpdateCouponPage extends StatefulWidget {
  const UpdateCouponPage({required this.couponId, super.key});

  final int couponId;

  @override
  State<UpdateCouponPage> createState() => _UpdateCouponPageState();
}

final class _UpdateCouponPageState extends State<UpdateCouponPage> {
  static const _maximumMoneyAmount = 9999999999.99;
  static const _fieldScrollPadding = EdgeInsets.only(bottom: 120);
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _discount = TextEditingController();
  final _cap = TextEditingController();
  final _minimumOrder = TextEditingController();
  final _usageLimit = TextEditingController();
  final _perUserLimit = TextEditingController();
  final _tourSearch = TextEditingController();

  bool _hydrated = false;
  late DateTime _startsAt;
  late DateTime _endsAt;
  final Set<int> _tourIds = {};
  String _tourQuery = '';

  @override
  void initState() {
    super.initState();
    context.read<UpdateCouponCubit>().load(widget.couponId);
  }

  @override
  void dispose() {
    _name.dispose();
    _discount.dispose();
    _cap.dispose();
    _minimumOrder.dispose();
    _usageLimit.dispose();
    _perUserLimit.dispose();
    _tourSearch.dispose();
    super.dispose();
  }

  void _hydrateFrom(OperatorCoupon coupon) {
    if (_hydrated) return;
    _hydrated = true;
    _name.text = coupon.name;
    _discount.text = _formatInputNumber(coupon.discountValue);
    _cap.text = coupon.maxDiscountAmount == null
        ? ''
        : _formatInputNumber(coupon.maxDiscountAmount!);
    _minimumOrder.text = _formatInputNumber(coupon.minOrderAmount);
    _usageLimit.text = coupon.usageLimit?.toString() ?? '';
    _perUserLimit.text = coupon.usageLimitPerUser?.toString() ?? '';
    _startsAt = coupon.validFromUtc.toLocal();
    _endsAt = coupon.validToUtc.toLocal();
    _tourIds
      ..clear()
      ..addAll(coupon.applicableTourIds);
  }

  String _formatInputNumber(num value) =>
      value == value.toInt() ? value.toInt().toString() : value.toString();

  static String _formatVnd(num value) {
    final digits = value.toStringAsFixed(0);
    final grouped = digits.replaceAllMapped(
      RegExp(r'(?<!^)(?=(\d{3})+$)'),
      (_) => '.',
    );
    return '$grouped ₫';
  }

  Future<void> _pickDateTime({required bool starts}) async {
    final initial = starts ? _startsAt : _endsAt;
    final now = DateTime.now();
    final safeInitial = !starts && initial.isBefore(now)
        ? now.add(const Duration(days: 7))
        : initial;
    final date = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
      helpText: starts ? CouponVi.pickStartDateHelp : CouponVi.pickEndDateHelp,
      cancelText: CouponVi.cancelButton,
      confirmText: CouponVi.pickerConfirm,
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: CouponVi.pickTimeHelp,
      cancelText: CouponVi.cancelButton,
      confirmText: CouponVi.pickerConfirm,
    );
    if (!mounted || time == null) return;
    setState(() {
      final value = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      if (starts) {
        _startsAt = value;
      } else {
        _endsAt = value;
      }
    });
  }

  int? _optionalLimit(TextEditingController controller) =>
      controller.text.trim().isEmpty
      ? null
      : int.tryParse(controller.text.trim());

  num? _number(TextEditingController controller) =>
      num.tryParse(controller.text.trim());

  bool _isSupportedMoney(
    TextEditingController controller, {
    bool allowZero = false,
  }) {
    final text = controller.text.trim();
    final amount = _number(controller);
    return RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text) &&
        amount != null &&
        amount <= _maximumMoneyAmount &&
        (allowZero ? amount >= 0 : amount > 0);
  }

  String? _optionalUsageLimit(int usedCount) {
    final text = _usageLimit.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    if (value == null || value <= 0) {
      return CouponVi.errorPositiveIntegerOptional;
    }
    if (value < usedCount) {
      return CouponVi.errorUsageLimitBelowUsed(usedCount);
    }
    return null;
  }

  String? _optionalPositiveInteger(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    return value == null || value <= 0
        ? CouponVi.errorPositiveIntegerOptional
        : null;
  }

  String? _positiveNumber(
    TextEditingController controller,
    String label, {
    num? max,
  }) {
    final value = _number(controller);
    if (!_isSupportedMoney(controller) ||
        value == null ||
        (max != null && value > max)) {
      return max == null
          ? CouponVi.errorPositiveRequired(label)
          : CouponVi.errorPositiveRange(label, max);
    }
    return null;
  }

  void _submit(OperatorCoupon coupon) {
    if (!_formKey.currentState!.validate()) return;
    final nowUtc = DateTime.now().toUtc();
    final validFromUtc = coupon.isStartElapsed(nowUtc)
        ? coupon.validFromUtc
        : _startsAt.toUtc();
    final validToUtc = _endsAt.toUtc();
    if (!validToUtc.isAfter(validFromUtc) || !validToUtc.isAfter(nowUtc)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(CouponVi.errorInvalidDateRange)),
      );
      return;
    }
    final minimumOrder = _number(_minimumOrder) ?? 0;
    if (coupon.discountType == CouponDiscountType.flat &&
        minimumOrder > 0 &&
        _number(_discount)! > minimumOrder) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(CouponVi.errorFlatExceedsMinOrder)),
      );
      return;
    }
    if (_tourIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(CouponVi.errorSelectAtLeastOneTour)),
      );
      return;
    }

    context.read<UpdateCouponCubit>().save(
      UpdateCouponInput(
        name: _name.text.trim(),
        discountType: coupon.discountType,
        discountValue: _number(_discount)!,
        maxDiscountAmount: coupon.discountType == CouponDiscountType.percentage
            ? _number(_cap)
            : null,
        minOrderAmount: minimumOrder,
        usageLimit: _optionalLimit(_usageLimit),
        usageLimitPerUser: _optionalLimit(_perUserLimit),
        validFromUtc: validFromUtc,
        validFromUtcRaw: coupon.isStartElapsed(nowUtc)
            ? coupon.validFromUtcRaw
            : null,
        validToUtc: validToUtc,
        applicableTourIds: _tourIds.toList(growable: false),
      ),
    );
  }

  Future<void> _confirmStatusToggle(
    OperatorCoupon coupon, {
    required bool activate,
  }) async {
    final cubit = context.read<UpdateCouponCubit>();
    final confirmed = await showCouponStatusConfirmSheet(
      context,
      coupon: coupon,
      activate: activate,
      confirmKey: Key(
        activate ? 'confirm_activate_coupon' : 'confirm_deactivate_coupon',
      ),
    );
    if (confirmed ?? false) {
      await cubit.setActivation(activate: activate);
    }
  }

  String _liveDiscountHeadline(OperatorCoupon coupon) {
    final val = _number(_discount) ?? coupon.discountValue;
    if (coupon.discountType == CouponDiscountType.percentage) {
      final capVal = _number(_cap) ?? coupon.maxDiscountAmount;
      final capStr = capVal != null ? ' · Tối đa ${_formatVnd(capVal)}' : '';
      return 'Giảm ${_formatInputNumber(val)}%$capStr';
    }
    return 'Giảm ${_formatVnd(val)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return BlocConsumer<UpdateCouponCubit, UpdateCouponState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.noticeMessage != current.noticeMessage ||
          previous.failure != current.failure,
      listener: (context, state) {
        if (state.status == UpdateCouponStatus.ready && state.coupon != null) {
          _hydrateFrom(state.coupon!);
        }
        if (state.status == UpdateCouponStatus.submissionFailure &&
            state.failure != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.failure!.message)));
        }
        if (state.noticeMessage != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.noticeMessage!)));
        }
        if (state.status == UpdateCouponStatus.saved && state.coupon != null) {
          Navigator.of(context).pop(state.coupon);
        }
      },
      builder: (context, state) {
        if (state.coupon != null && !_hydrated) {
          _hydrateFrom(state.coupon!);
        }
        final coupon = state.coupon;
        final busy = state.status == UpdateCouponStatus.submitting;
        return Scaffold(
          backgroundColor: c.canvas,
          appBar: const AppCoastalAppBar(title: CouponVi.updateTitle),
          bottomNavigationBar: coupon == null
              ? null
              : Container(
                  decoration: BoxDecoration(
                    color: c.surfaceCard,
                    border: Border(top: BorderSide(color: c.borderSubtle)),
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
                      child: Row(
                        children: [
                          OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => Navigator.of(context).maybePop(),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(88, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(CouponVi.cancelButton),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: FilledButton(
                              key: const Key('update_coupon_save_button'),
                              onPressed: busy ? null : () => _submit(coupon),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                backgroundColor: c.brandTeal,
                                foregroundColor: c.textOnBrand,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: Text(
                                busy
                                    ? CouponVi.savingButton
                                    : CouponVi.saveButton,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          body: SafeArea(
            child: switch (state.status) {
              UpdateCouponStatus.initial || UpdateCouponStatus.loading
                  when coupon == null =>
                const Center(child: CircularProgressIndicator()),
              UpdateCouponStatus.loadFailure when coupon == null => Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppAlert(
                        type: AppAlertType.error,
                        message:
                            state.failure?.message ?? CouponVi.loadDetailError,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: () => context.read<UpdateCouponCubit>().load(
                          widget.couponId,
                        ),
                        icon: const Icon(Icons.refresh),
                        label: const Text(CouponVi.retry),
                      ),
                    ],
                  ),
                ),
              ),
              _ when coupon != null => _buildForm(context, state, coupon),
              _ => const SizedBox.shrink(),
            },
          ),
        );
      },
    );
  }

  Widget _buildForm(
    BuildContext context,
    UpdateCouponState state,
    OperatorCoupon coupon,
  ) {
    final c = context.tmColors;
    final busy = state.status == UpdateCouponStatus.submitting;
    final nowUtc = DateTime.now().toUtc();
    final startLocked = coupon.isStartElapsed(nowUtc);
    final isExpired = coupon.isEffectivelyExpired(nowUtc);
    final badge = _statusBadge(coupon, nowUtc);
    final normalizedQuery = _tourQuery.trim().toLowerCase();
    final visibleTours = normalizedQuery.isEmpty
        ? state.tours
        : state.tours
              .where(
                (tour) => '${tour.title} ${tour.destination ?? ''}'
                    .toLowerCase()
                    .contains(normalizedQuery),
              )
              .toList(growable: false);
    final progress = (coupon.usageLimit != null && coupon.usageLimit! > 0)
        ? (coupon.usedCount / coupon.usageLimit!).clamp(0.0, 1.0)
        : null;
    final localEndText = MaterialLocalizations.of(
      context,
    ).formatMediumDate(coupon.validToUtc.toLocal());
    final allSelected =
        state.tours.isNotEmpty && _tourIds.length == state.tours.length;
    final parsedCap = _number(_cap);
    final parsedMinOrder = _number(_minimumOrder);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        children: [
          // Coastal Ticket Hero Card
          AppCard(
            padding: EdgeInsets.zero,
            borderRadius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        c.brandNavy,
                        c.brandTeal,
                        AppColors.primaryBright,
                      ],
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(17),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            coupon.code,
                            key: const Key('update_coupon_code_readonly'),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: Colors.white,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                            ),
                            child: Text(
                              badge.$1,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _liveDiscountHeadline(coupon),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.lock_outline,
                            size: 13,
                            color: Colors.white.withValues(alpha: 0.78),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              CouponVi.immutableNote,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            CouponVi.usageProgressLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textMuted,
                            ),
                          ),
                          Text(
                            CouponVi.usageProgressCompact(
                              coupon.usedCount,
                              coupon.usageLimit,
                            ),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      if (progress != null) ...[
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: progress == 0
                                ? 0
                                : progress.clamp(0.06, 1.0),
                            minHeight: 6,
                            backgroundColor: c.surfaceElevated,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isExpired ? c.textMuted : c.brandTeal,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      if (coupon.canDeactivate(nowUtc))
                        OutlinedButton.icon(
                          key: const Key('update_coupon_deactivate_button'),
                          onPressed: busy
                              ? null
                              : () => _confirmStatusToggle(
                                  coupon,
                                  activate: false,
                                ),
                          icon: Icon(
                            Icons.pause_circle_outline,
                            size: 18,
                            color: c.error,
                          ),
                          label: Text(
                            CouponVi.deactivateCouponAction,
                            style: TextStyle(
                              color: c.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: c.errorContainer,
                            side: BorderSide(
                              color: c.error.withValues(alpha: 0.25),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      if (coupon.canActivate(nowUtc))
                        FilledButton.tonalIcon(
                          key: const Key('update_coupon_activate_button'),
                          onPressed: busy
                              ? null
                              : () => _confirmStatusToggle(
                                  coupon,
                                  activate: true,
                                ),
                          icon: const Icon(Icons.play_circle_outline, size: 18),
                          label: const Text(CouponVi.reactivateCouponAction),
                          style: FilledButton.styleFrom(
                            backgroundColor: c.successContainer,
                            foregroundColor: c.success,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      if (isExpired)
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.warningContainer,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: c.warning.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  CouponVi.expiredGuidance(localEndText),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: busy
                                    ? null
                                    : () => _pickDateTime(starts: false),
                                style: FilledButton.styleFrom(
                                  backgroundColor: c.warning,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  minimumSize: const Size(0, 34),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: const Text(
                                  CouponVi.extendQuickAction,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Booking Preservation Banner (đồng bộ Web FE khi usedCount > 0)
          if (coupon.usedCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              key: const Key('update_coupon_preservation_banner'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.warningContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.warning.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: c.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      CouponVi.bookingPreservationBanner(coupon.usedCount),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.md),
          _section(
            context,
            CouponVi.sectionOfferInfo,
            Icons.local_offer_outlined,
            [
              TextFormField(
                key: const Key('update_coupon_name_field'),
                controller: _name,
                maxLength: couponNameMaxLength,
                scrollPadding: _fieldScrollPadding,
                decoration: const InputDecoration(
                  labelText: CouponVi.fieldCampaignName,
                  errorMaxLines: 2,
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) return CouponVi.errorNameRequired;
                  if (trimmed.length > couponNameMaxLength) {
                    return CouponVi.errorNameMaxLength(couponNameMaxLength);
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${CouponVi.fieldDiscountTypePrefix}'
                '${coupon.discountType == CouponDiscountType.percentage ? CouponVi.discountTypePercentage : CouponVi.discountTypeFlat}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('update_coupon_discount_field'),
                controller: _discount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                scrollPadding: _fieldScrollPadding,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText:
                      coupon.discountType == CouponDiscountType.percentage
                      ? CouponVi.fieldDiscountPercent
                      : CouponVi.fieldDiscountFlat,
                  suffixText:
                      coupon.discountType == CouponDiscountType.percentage
                      ? '%'
                      : '₫',
                  errorMaxLines: 2,
                ),
                validator: (_) => _positiveNumber(
                  _discount,
                  CouponVi.labelDiscount,
                  max: coupon.discountType == CouponDiscountType.percentage
                      ? 100
                      : null,
                ),
              ),
              if (coupon.discountType == CouponDiscountType.percentage) ...[
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  key: const Key('update_coupon_cap_field'),
                  controller: _cap,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  scrollPadding: _fieldScrollPadding,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: CouponVi.fieldMaxDiscount,
                    suffixText: '₫',
                    helperText: parsedCap != null
                        ? '= ${_formatVnd(parsedCap)}'
                        : null,
                    errorMaxLines: 2,
                  ),
                  validator: (_) =>
                      _positiveNumber(_cap, CouponVi.labelMaxDiscount),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('update_coupon_min_order_field'),
                controller: _minimumOrder,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                scrollPadding: _fieldScrollPadding,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: CouponVi.fieldMinOrder,
                  suffixText: '₫',
                  helperText: parsedMinOrder != null
                      ? '= ${_formatVnd(parsedMinOrder)}'
                      : null,
                  errorMaxLines: 2,
                ),
                validator: (_) =>
                    !_isSupportedMoney(_minimumOrder, allowZero: true)
                    ? CouponVi.errorNonNegativeMoney
                    : null,
              ),
            ],
          ),
          _section(
            context,
            CouponVi.sectionScheduleLimits,
            Icons.event_outlined,
            [
              _dateButton(
                context,
                startLocked ? CouponVi.startLabelLocked : CouponVi.startLabel,
                _startsAt,
                startLocked ? null : () => _pickDateTime(starts: true),
                locked: startLocked,
              ),
              const SizedBox(height: AppSpacing.sm),
              _dateButton(
                context,
                CouponVi.endLabel,
                _endsAt,
                () => _pickDateTime(starts: false),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('update_coupon_usage_limit_field'),
                controller: _usageLimit,
                keyboardType: TextInputType.number,
                scrollPadding: _fieldScrollPadding,
                decoration: const InputDecoration(
                  labelText: CouponVi.fieldUsageLimit,
                  hintText: CouponVi.unlimitedHint,
                  errorMaxLines: 2,
                ),
                validator: (_) => _optionalUsageLimit(coupon.usedCount),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('update_coupon_per_user_limit_field'),
                controller: _perUserLimit,
                keyboardType: TextInputType.number,
                scrollPadding: _fieldScrollPadding,
                decoration: const InputDecoration(
                  labelText: CouponVi.fieldPerUserLimit,
                  hintText: CouponVi.unlimitedHint,
                  errorMaxLines: 2,
                ),
                validator: (_) => _optionalPositiveInteger(_perUserLimit),
              ),
            ],
          ),
          _section(
            context,
            CouponVi.sectionTours(_tourIds.length),
            Icons.tour_outlined,
            [
              if (state.tours.isEmpty)
                const Text(CouponVi.noEligibleTours)
              else ...[
                TextField(
                  controller: _tourSearch,
                  onChanged: (value) => setState(() => _tourQuery = value),
                  decoration: const InputDecoration(
                    labelText: CouponVi.searchToursLabel,
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ...visibleTours.map((tour) {
                  final dest = tour.destination?.trim();
                  final priceStr = _formatVnd(tour.basePrice);
                  final subtitleText = (dest != null && dest.isNotEmpty)
                      ? '$dest · $priceStr'
                      : CouponVi.tourBasePriceOnly(priceStr);
                  return CheckboxListTile(
                    value: _tourIds.contains(tour.id),
                    activeColor: c.brandTeal,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (selected) => setState(() {
                      if (selected ?? false) {
                        _tourIds.add(tour.id);
                      } else {
                        _tourIds.remove(tour.id);
                      }
                    }),
                    title: Text(
                      tour.title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      subtitleText,
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  );
                }),
              ],
            ],
            trailing: state.tours.isEmpty
                ? null
                : TextButton(
                    key: const Key('update_coupon_toggle_all_tours_button'),
                    onPressed: () => setState(() {
                      if (allSelected) {
                        _tourIds.clear();
                      } else {
                        _tourIds.addAll(state.tours.map((t) => t.id));
                      }
                    }),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: c.brandTeal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      allSelected
                          ? CouponVi.clearAllTours
                          : CouponVi.selectAllTours,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    IconData icon,
    List<Widget> children, {
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: AppSectionCard(
      title: title,
      icon: icon,
      trailing: trailing,
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ),
  );

  Widget _dateButton(
    BuildContext context,
    String label,
    DateTime value,
    VoidCallback? onPressed, {
    bool locked = false,
  }) {
    final c = context.tmColors;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(locked ? Icons.lock_outline : Icons.schedule, size: 18),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        backgroundColor: locked ? c.surfaceElevated : c.surfaceCard,
        side: BorderSide(
          color: locked ? c.borderSubtle : c.brandTeal.withValues(alpha: 0.45),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      label: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          '$label: ${MaterialLocalizations.of(context).formatMediumDate(value)} '
          '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(value))}',
        ),
      ),
    );
  }

  static (String, StatusBadgeType) _statusBadge(
    OperatorCoupon coupon,
    DateTime nowUtc,
  ) {
    if (coupon.isEffectivelyExpired(nowUtc)) {
      return (CouponVi.statusExpired, StatusBadgeType.neutral);
    }
    if (coupon.status == OperatorCouponStatus.disabled) {
      return (CouponVi.statusInactive, StatusBadgeType.warning);
    }
    if (coupon.isScheduled(nowUtc)) {
      return (CouponVi.statusScheduled, StatusBadgeType.info);
    }
    return (CouponVi.statusActive, StatusBadgeType.success);
  }
}
