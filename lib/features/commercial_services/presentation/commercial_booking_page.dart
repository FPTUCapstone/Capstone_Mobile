import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/vehicle_booking_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_cancellation_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/vehicle_booking_terms_text.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';
import 'package:trip_mate_mobile/shared/widgets/app_section_card.dart';

/// TM-77 P2-TM77-3: a 404 (service/provider removed) or the booking-closed
/// conflict (MSG75) means the service will never have slots again — mirrors
/// Web PR #244's `isAvailabilityUnavailableError`. Any other failure (network,
/// server) stays retryable.
bool _isAvailabilityUnavailable(Object? error) =>
    error is NotFoundFailure || error is ConflictFailure;

final class CommercialBookingPage extends StatefulWidget {
  const CommercialBookingPage({
    required this.poiId,
    this.serviceId,
    this.itineraryId,
    super.key,
  });

  final int poiId;
  final int? serviceId;
  final int? itineraryId;

  @override
  State<CommercialBookingPage> createState() => _CommercialBookingPageState();
}

final class _CommercialBookingPageState extends State<CommercialBookingPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _notes = TextEditingController();
  late Future<List<CommercialOption>> _options = _loadOptions();
  Future<List<CommercialSlot>>? _slots;
  CommercialOption? _option;
  CommercialSlot? _slot;
  var _quantity = 1;
  var _rentalHours = 12;
  var _busy = false;

  static const _vehicleDurationPresets = <(int, String)>[
    (12, '12 giờ (trong ngày)'),
    (24, '1 ngày (24h)'),
    (48, '2 ngày'),
    (72, '3 ngày'),
  ];

  static const _restaurantQuickNotes = <String>[
    'Ăn chay',
    'Dị ứng hải sản',
    'Ghế trẻ em',
    'Phòng riêng',
  ];

  bool get _isVehicle => _option?.category == 'Vehicle';
  VehicleBookingTerms? get _terms => _isVehicle
      ? VehicleBookingTerms(
          _option!.refundableDepositAmount,
          _option!.attributes,
        )
      : null;
  bool get _isRestaurant => _option?.category == 'Restaurant';
  bool get _isPrepaid => _option?.prepaid ?? false;

  Future<List<CommercialOption>> _loadOptions() async {
    final options = await context.read<CommercialBookingCubit>().options(
      widget.poiId,
    );
    final serviceId = widget.serviceId;
    return serviceId == null
        ? options
        : options.where((option) => option.id == serviceId).toList();
  }

  DateTime? get _computedEndsAt {
    final slot = _slot;
    if (slot == null || !_isVehicle) return null;
    return slot.startsAt.add(Duration(hours: _rentalHours));
  }

  int get _billingDays {
    if (!_isVehicle || _option?.priceUnit != 'PerDay') return 1;
    return (_rentalHours / 24).ceil().clamp(1, 30);
  }

  static final _phonePattern = RegExp(r'^\+?[0-9\s\-\(\)\.]+$');
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  String? _validatePhone(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Thông tin bắt buộc';
    final digits = trimmed.replaceAll(RegExp(r'\D'), '').length;
    if (!_phonePattern.hasMatch(trimmed) || digits < 8 || digits > 15) {
      return 'Số điện thoại không hợp lệ (8–15 chữ số)';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Thông tin bắt buộc';
    if (!_emailPattern.hasMatch(trimmed)) return 'Email không hợp lệ';
    return null;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final option = _option;
    final slot = _slot;
    if (_busy ||
        option == null ||
        slot == null ||
        !_form.currentState!.validate()) {
      return;
    }
    final terms = _terms;
    final request = (
      expectedTerms: terms?.code,
      expectedPriceAmount: option.priceAmount,
      expectedPriceUnit: option.priceUnit,
      serviceId: option.id,
      startsAt: slot.startsAt,
      endsAt: _computedEndsAt,
      quantity: _quantity,
      contactName: _name.text.trim(),
      contactPhone: _phone.text.trim(),
      contactEmail: _email.text.trim(),
      specialRequest: _notes.text.trim(),
      itineraryId: widget.itineraryId,
    );
    setState(() => _busy = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            _isVehicle
                ? 'Gửi yêu cầu thuê xe?'
                : _isRestaurant
                ? 'Gửi yêu cầu đặt bàn?'
                : 'Gửi yêu cầu đặt dịch vụ?',
          ),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isPrepaid
                    ? '$prepaidNotice\n\n$serviceRefundPolicyNotice'
                    : _isVehicle
                    ? 'Bạn thanh toán tiền thuê và tiền bảo đảm (nếu có) trực tiếp khi nhận xe.'
                    : _isRestaurant
                    ? 'Bạn thanh toán theo hóa đơn thực tế tại nhà hàng.'
                    : 'Bạn thanh toán trực tiếp khi sử dụng dịch vụ.',
              ),
              const SizedBox(height: 12),
              // TM-253 (D4): the deadline the provider gets for this request.
              Text(
                'Đối tác trả lời trước ${_vietnamTime(responseDeadlineFor(slot.startsAt))}. Quá hạn này yêu cầu tự hết hạn.',
              ),
              const SizedBox(height: 12),
              ServiceCancellationTerms(
                rule: cancellationRuleFor(prepaid: _isPrepaid),
                providerNote: option.cancellationPolicySummary,
              ),
              if (terms != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Cọc bảo đảm khi nhận $_quantity xe: ${formatServiceVnd(terms.security * _quantity)}. Hoàn phần còn lại sau khi đối chiếu.',
                ),
                if (vehicleLateNotice(terms) case final notice?) Text(notice),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận gửi'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final cubit = context.read<CommercialBookingCubit>();
      await cubit.submit(request);
      if (!mounted || !cubit.state.refreshAvailability) return;
      setState(() {
        _slot = null;
        _quantity = 1;
        if (terms != null) {
          // A conflict can mean changed security or late fees. A slot refresh
          // alone would keep submitting the same stale terms.
          _option = null;
          _slots = null;
          _options = _loadOptions();
        } else {
          _slots = cubit.availability(option.id);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _select(CommercialOption? option) {
    context.read<CommercialBookingCubit>().clearError();
    setState(() {
      _option = option;
      _slot = null;
      _quantity = 1;
      _slots = option == null || option.contactOnly
          ? null
          : context.read<CommercialBookingCubit>().availability(option.id);
    });
  }

  Widget _field(
    String label,
    TextEditingController controller,
    int length, {
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: TextFormField(
      controller: controller,
      maxLength: length,
      keyboardType: keyboard,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator:
          validator ??
          (value) => value == null || value.trim().isEmpty
              ? 'Thông tin bắt buộc'
              : null,
    ),
  );

  String _vietnamTime(DateTime value) {
    final time = value.toUtc().add(const Duration(hours: 7));
    return '${time.day}/${time.month}/${time.year} · ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final booking = context.watch<CommercialBookingCubit>().state;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppCoastalAppBar(
        title: 'Đặt dịch vụ',
        actions: [
          IconButton(
            tooltip: 'Yêu cầu của tôi',
            onPressed: _busy
                ? null
                : () => context.push(
                    AppRoutes.serviceRequests(itineraryId: widget.itineraryId),
                  ),
            icon: const Icon(Icons.receipt_long_outlined),
          ),
        ],
      ),
      body: switch (booking.receipt) {
        final receipt? => SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: c.successContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_circle_outline_rounded,
                      size: 32,
                      color: c.success,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Yêu cầu ${receipt.requestCode}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.displayFont,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: c.warningContainer,
                      borderRadius: BorderRadius.circular(TripMateRadius.pill),
                      border: Border.all(
                        color: c.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      'Chờ nhà cung cấp xác nhận',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: c.warning,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: c.tealSoftContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_isPrepaid ? 'Cần thanh toán sau khi được xác nhận' : 'Giá ước tính'}: ${formatServiceVnd(receipt.estimatedAmount)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.brandTeal,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: () =>
                      context.push(AppRoutes.serviceRequest(receipt.id)),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Xem chi tiết đơn'),
                ),
              ],
            ),
          ),
        ),
        null => FutureBuilder<List<CommercialOption>>(
          future: _options,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Center(
                child: CircularProgressIndicator(color: c.brandTeal),
              );
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cloud_off_outlined, size: 42, color: c.error),
                      const SizedBox(height: AppSpacing.sm),
                      TextButton(
                        onPressed: () =>
                            setState(() => _options = _loadOptions()),
                        child: const Text('Không tải được dịch vụ · Thử lại'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final options = snapshot.data!;
            if (options.isEmpty) {
              return const AppEmptyState(
                icon: Icons.storefront_outlined,
                title: 'Chưa có dịch vụ mở đặt tại địa điểm này.',
              );
            }
            final slot = _slot;
            return Form(
              key: _form,
              child: SingleChildScrollView(
                key: const Key('commercial_booking_form_scroll'),
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSectionCard(
                      title: 'Dịch vụ & khung giờ',
                      icon: Icons.event_available_outlined,
                      trailing: _option != null
                          ? TextButton(
                              onPressed: _busy ? null : () => _select(_option),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              child: const Text('Làm mới lịch'),
                            )
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: c.canvas,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: c.borderSubtle),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<CommercialOption>(
                                isExpanded: true,
                                hint: const Text('Chọn dịch vụ'),
                                value: _option,
                                onChanged: _busy ? null : _select,
                                items: options
                                    .map(
                                      (item) => DropdownMenuItem(
                                        value: item,
                                        child: Text(item.name),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ),
                          ),
                          if (_option?.contactOnly ?? false) ...[
                            const SizedBox(height: AppSpacing.sm),
                            const AppAlert(
                              type: AppAlertType.warning,
                              message: contactOnlyNotice,
                            ),
                          ] else if (_isPrepaid) ...[
                            const SizedBox(height: AppSpacing.sm),
                            const AppAlert(
                              type: AppAlertType.info,
                              message: prepaidNotice,
                            ),
                          ],
                          if (_slots != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            FutureBuilder<List<CommercialSlot>>(
                              future: _slots,
                              builder: (context, snapshot) {
                                if (snapshot.connectionState !=
                                    ConnectionState.done) {
                                  return LinearProgressIndicator(
                                    color: c.brandTeal,
                                    backgroundColor: c.surfaceElevated,
                                  );
                                }
                                if (snapshot.hasError) {
                                  if (_isAvailabilityUnavailable(
                                    snapshot.error,
                                  )) {
                                    return Text(
                                      key: const Key(
                                        'commercial_service_unavailable_notice',
                                      ),
                                      'Dịch vụ hiện không khả dụng. Vui lòng chọn dịch vụ khác.',
                                      style: TextStyle(color: c.error),
                                    );
                                  }
                                  return TextButton(
                                    onPressed: () => _select(_option),
                                    child: const Text(
                                      'Không tải được lịch · Thử lại',
                                    ),
                                  );
                                }
                                // TM-253 (D4): a request needs an hour's notice.
                                final slots = snapshot.data!
                                    .where(
                                      (item) =>
                                          isRequestableStart(item.startsAt),
                                    )
                                    .toList();
                                if (slots.isEmpty) {
                                  return Text(
                                    'Chưa có khung giờ còn chỗ.',
                                    style: TextStyle(color: c.textSecondary),
                                  );
                                }
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.canvas,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: c.borderSubtle),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<CommercialSlot>(
                                      isExpanded: true,
                                      hint: const Text('Ngày giờ (Việt Nam)'),
                                      value: _slot,
                                      items: slots
                                          .map(
                                            (item) => DropdownMenuItem(
                                              value: item,
                                              child: Text(
                                                _vietnamTime(item.startsAt),
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: _busy
                                          ? null
                                          : (value) => setState(() {
                                              _slot = value;
                                              _quantity = 1;
                                            }),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                          if (slot != null) ...[
                            if (_isVehicle) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'Thời lượng thuê xe',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: c.textPrimary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  for (final (hours, label)
                                      in _vehicleDurationPresets)
                                    ChoiceChip(
                                      label: Text(label),
                                      selected: _rentalHours == hours,
                                      onSelected: _busy
                                          ? null
                                          : (_) => setState(
                                              () => _rentalHours = hours,
                                            ),
                                    ),
                                ],
                              ),
                              if (_computedEndsAt != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Trả xe dự kiến: ${_vietnamTime(_computedEndsAt!)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${_isVehicle
                                      ? 'Số lượng xe'
                                      : _isRestaurant
                                      ? 'Số lượng khách'
                                      : 'Số lượng'} · còn ${slot.remainingQuantity}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    color: c.canvas,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: c.borderSubtle),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Giảm số lượng',
                                        onPressed: _busy || _quantity == 1
                                            ? null
                                            : () => setState(() => _quantity--),
                                        icon: const Icon(Icons.remove),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        child: Text(
                                          '$_quantity',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: c.textPrimary,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Tăng số lượng',
                                        onPressed:
                                            _busy ||
                                                _quantity ==
                                                    slot.remainingQuantity
                                            ? null
                                            : () => setState(() => _quantity++),
                                        icon: const Icon(Icons.add),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: c.tealSoftContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_isPrepaid
                                        ? 'Thanh toán trực tuyến'
                                        : _isRestaurant
                                        ? 'Ngân sách ước tính'
                                        : 'Giá ước tính'}: ${formatServiceVnd(_option!.priceAmount * _quantity * _billingDays)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                      color: c.brandTeal,
                                    ),
                                  ),
                                  if (_isVehicle &&
                                      _option?.refundableDepositAmount != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'Tiền cọc hoàn lại khi trả xe: ${formatServiceVnd(_option!.refundableDepositAmount! * _quantity)}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    ),
                                  if (_terms case final terms?)
                                    if (vehicleLateNotice(terms)
                                        case final notice?)
                                      Text(notice),
                                  if (_isRestaurant && !_isPrepaid)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'Thanh toán theo hóa đơn thực tế tại nhà hàng.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (booking.error != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      AppAlert(
                        type: AppAlertType.error,
                        message: booking.error!,
                      ),
                    ],
                    if (slot != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      AppSectionCard(
                        title: 'Thông tin liên hệ',
                        icon: Icons.person_outline,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _field('Họ tên liên hệ', _name, 150),
                            _field(
                              'Số điện thoại',
                              _phone,
                              20,
                              keyboard: TextInputType.phone,
                              validator: _validatePhone,
                            ),
                            _field(
                              'Email',
                              _email,
                              256,
                              keyboard: TextInputType.emailAddress,
                              validator: _validateEmail,
                            ),
                            if (_isRestaurant) ...[
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final tag in _restaurantQuickNotes)
                                    ActionChip(
                                      label: Text('+ $tag'),
                                      onPressed: _busy
                                          ? null
                                          : () {
                                              if (_notes.text.contains(tag)) {
                                                return;
                                              }
                                              final next =
                                                  _notes.text.trim().isEmpty
                                                  ? tag
                                                  : '${_notes.text.trim()}; $tag';
                                              _notes.text = next;
                                            },
                                    ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                            ],
                            TextFormField(
                              controller: _notes,
                              maxLength: 1000,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'Ghi chú (không bắt buộc)',
                                counterText: '',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(_busy ? 'Đang xử lý…' : 'Gửi yêu cầu'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      },
    );
  }
}
