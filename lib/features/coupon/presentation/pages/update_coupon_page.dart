import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_cubit.dart';
import 'package:trip_mate_mobile/features/coupon/presentation/cubit/update_coupon_state.dart';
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

  Future<void> _pickDateTime({required bool starts}) async {
    final initial = starts ? _startsAt : _endsAt;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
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
      return 'Nhập số nguyên lớn hơn 0, hoặc để trống.';
    }
    if (value < usedCount) {
      return 'Giới hạn lượt dùng không thể nhỏ hơn số lượt đã dùng ($usedCount).';
    }
    return null;
  }

  String? _optionalPositiveInteger(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    return value == null || value <= 0
        ? 'Nhập số nguyên lớn hơn 0, hoặc để trống.'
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
          ? '$label phải lớn hơn 0.'
          : '$label phải nằm trong khoảng từ 1 đến $max.';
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
        const SnackBar(
          content: Text(
            'Thời gian kết thúc phải sau thời gian bắt đầu và ở trong tương lai.',
          ),
        ),
      );
      return;
    }
    final minimumOrder = _number(_minimumOrder) ?? 0;
    if (coupon.discountType == CouponDiscountType.flat &&
        minimumOrder > 0 &&
        _number(_discount)! > minimumOrder) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Mức giảm cố định không thể vượt quá đơn hàng tối thiểu.',
          ),
        ),
      );
      return;
    }
    if (_tourIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn ít nhất một tour đã duyệt.'),
        ),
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
        validToUtc: validToUtc,
        applicableTourIds: _tourIds.toList(growable: false),
      ),
    );
  }

  Future<void> _confirmDeactivate(OperatorCoupon coupon) async {
    final cubit = context.read<UpdateCouponCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tạm ngưng mã giảm giá?'),
        content: Text(
          'Mã ${coupon.code} sẽ ngừng áp dụng cho các đơn mới. '
          'Các đơn đặt tour đã áp dụng mã trước đó không bị ảnh hưởng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('confirm_deactivate_coupon'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Tạm ngưng'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await cubit.setActivation(activate: false);
    }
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
        return Scaffold(
          backgroundColor: c.canvas,
          appBar: const AppCoastalAppBar(title: 'Cập nhật mã giảm giá'),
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
                            state.failure?.message ??
                            'Không thể tải thông tin mã giảm giá.',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: () => context.read<UpdateCouponCubit>().load(
                          widget.couponId,
                        ),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử lại'),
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

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      coupon.code,
                      key: const Key('update_coupon_code_readonly'),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: c.brandTeal,
                      ),
                    ),
                    StatusBadge(label: badge.$1, type: badge.$2),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Mã ưu đãi và loại giảm giá không thể thay đổi sau khi tạo · '
                  'Đã dùng: ${coupon.usedCount}${coupon.usageLimit != null ? ' / ${coupon.usageLimit}' : ''} lượt',
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (coupon.canDeactivate(nowUtc))
                      OutlinedButton.icon(
                        key: const Key('update_coupon_deactivate_button'),
                        onPressed: busy
                            ? null
                            : () => _confirmDeactivate(coupon),
                        icon: const Icon(Icons.pause_circle_outline, size: 18),
                        label: const Text('Tạm ngưng mã'),
                      ),
                    if (coupon.canActivate(nowUtc))
                      FilledButton.tonalIcon(
                        key: const Key('update_coupon_activate_button'),
                        onPressed: busy
                            ? null
                            : () => context
                                  .read<UpdateCouponCubit>()
                                  .setActivation(activate: true),
                        icon: const Icon(Icons.play_circle_outline, size: 18),
                        label: const Text('Kích hoạt lại'),
                      ),
                    if (isExpired)
                      Text(
                        'Mã đã hết hạn — gia hạn ngày kết thúc rồi lưu để kích hoạt lại.',
                        style: TextStyle(fontSize: 12, color: c.warning),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _section(context, 'Thông tin ưu đãi', Icons.local_offer_outlined, [
            TextFormField(
              key: const Key('update_coupon_name_field'),
              controller: _name,
              maxLength: couponNameMaxLength,
              decoration: const InputDecoration(labelText: 'Tên chương trình'),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) return 'Vui lòng nhập tên chương trình.';
                if (trimmed.length > couponNameMaxLength) {
                  return 'Tên tối đa $couponNameMaxLength ký tự.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Loại giảm giá: ${coupon.discountType == CouponDiscountType.percentage ? 'Theo phần trăm (%)' : 'Số tiền cố định (VND)'}',
              style: TextStyle(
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
              decoration: InputDecoration(
                labelText: coupon.discountType == CouponDiscountType.percentage
                    ? 'Mức giảm (%)'
                    : 'Mức giảm (VND)',
              ),
              validator: (_) => _positiveNumber(
                _discount,
                'Mức giảm',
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
                decoration: const InputDecoration(
                  labelText: 'Mức giảm tối đa (VND)',
                ),
                validator: (_) => _positiveNumber(_cap, 'Mức giảm tối đa'),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              key: const Key('update_coupon_min_order_field'),
              controller: _minimumOrder,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Đơn hàng tối thiểu (VND)',
              ),
              validator: (_) =>
                  !_isSupportedMoney(_minimumOrder, allowZero: true)
                  ? 'Nhập số tiền không âm với tối đa 2 chữ số thập phân.'
                  : null,
            ),
          ]),
          _section(context, 'Thời gian & giới hạn', Icons.event_outlined, [
            _dateButton(
              context,
              startLocked ? 'Bắt đầu (đã khóa)' : 'Bắt đầu',
              _startsAt,
              startLocked ? null : () => _pickDateTime(starts: true),
            ),
            const SizedBox(height: AppSpacing.sm),
            _dateButton(
              context,
              'Kết thúc',
              _endsAt,
              () => _pickDateTime(starts: false),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              key: const Key('update_coupon_usage_limit_field'),
              controller: _usageLimit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Tổng số lượt dùng',
                hintText: 'Không giới hạn',
              ),
              validator: (_) => _optionalUsageLimit(coupon.usedCount),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              key: const Key('update_coupon_per_user_limit_field'),
              controller: _perUserLimit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Giới hạn mỗi khách',
                hintText: 'Không giới hạn',
              ),
              validator: (_) => _optionalPositiveInteger(_perUserLimit),
            ),
          ]),
          _section(
            context,
            'Tour áp dụng (đã chọn ${_tourIds.length})',
            Icons.tour_outlined,
            [
              if (state.tours.isEmpty)
                const Text('Không có tour đã duyệt khả dụng.')
              else ...[
                TextField(
                  controller: _tourSearch,
                  onChanged: (value) => setState(() => _tourQuery = value),
                  decoration: const InputDecoration(
                    labelText: 'Tìm tour đã duyệt',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ...visibleTours.map(
                  (tour) => CheckboxListTile(
                    value: _tourIds.contains(tour.id),
                    onChanged: (selected) => setState(() {
                      if (selected ?? false) {
                        _tourIds.add(tour.id);
                      } else {
                        _tourIds.remove(tour.id);
                      }
                    }),
                    title: Text(tour.title),
                    subtitle: Text(tour.destination ?? 'Chưa rõ điểm đến'),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ),
              ],
            ],
          ),
          FilledButton(
            key: const Key('update_coupon_save_button'),
            onPressed: busy ? null : () => _submit(coupon),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Text(busy ? 'Đang lưu thay đổi…' : 'Lưu thay đổi'),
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
    List<Widget> children,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: AppSectionCard(
      title: title,
      icon: icon,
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
    VoidCallback? onPressed,
  ) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.schedule),
    label: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        '$label: ${MaterialLocalizations.of(context).formatMediumDate(value)} '
        '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(value))}',
      ),
    ),
  );

  static (String, StatusBadgeType) _statusBadge(
    OperatorCoupon coupon,
    DateTime nowUtc,
  ) {
    if (coupon.isEffectivelyExpired(nowUtc)) {
      return ('HẾT HẠN', StatusBadgeType.neutral);
    }
    if (coupon.status == OperatorCouponStatus.disabled) {
      return ('TẠM NGƯNG', StatusBadgeType.warning);
    }
    if (coupon.isScheduled(nowUtc)) {
      return ('SẮP DIỄN RA', StatusBadgeType.info);
    }
    return ('ĐANG ÁP DỤNG', StatusBadgeType.success);
  }
}
