import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_cubits.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_widgets.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/poi_cover_image.dart';

final class StayDetailPage extends StatelessWidget {
  const StayDetailPage({
    required this.repository,
    required this.poiId,
    this.itineraryId,
    super.key,
  });

  final StayRepository repository;
  final int poiId;
  final int? itineraryId;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey((poiId, itineraryId)),
    create: (_) => StayDetailCubit(repository, poiId)..load(),
    child: _StayDetailView(itineraryId: itineraryId),
  );
}

final class _StayDetailView extends StatelessWidget {
  const _StayDetailView({this.itineraryId});

  final int? itineraryId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppCoastalAppBar(title: 'Chi tiết nơi lưu trú'),
    body: BlocBuilder<StayDetailCubit, StayDetailState>(
      builder: (context, state) {
        final cubit = context.read<StayDetailCubit>();
        final facility = state.facility;
        final receipt = state.receipt;
        return SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                if (state.loading) const LinearProgressIndicator(),
                if (state.loadError case final error?)
                  StayRetry(message: error, onRetry: cubit.load),
                if (facility != null) ...[
                  _FacilityInformation(facility: facility),
                  const SizedBox(height: AppSpacing.sm),
                  if (facility.startPoint == null)
                    const Text('Cơ sở chưa có tọa độ dùng để lập lịch.')
                  else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StayStartingPointButton(facility: facility),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  const StayDirectContactNotice(),
                  if (receipt != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    StayInquiryCard(inquiry: receipt, showDetails: true),
                    const SizedBox(height: AppSpacing.xs),
                    OutlinedButton(
                      onPressed: () => context.push(
                        AppRoutes.stayInquiry(
                          receipt.id,
                          itineraryId: itineraryId,
                        ),
                      ),
                      child: const Text('Xem chi tiết yêu cầu'),
                    ),
                  ] else if (facility.acceptingRequests) ...[
                    const SizedBox(height: AppSpacing.lg),
                    _StayInquiryForm(
                      poiId: facility.poiId,
                      itineraryId: itineraryId,
                      submitting: state.submitting,
                      error: state.submitError,
                      onSubmit: cubit.submit,
                    ),
                  ] else if (state.submitError case final error?) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(error),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

final class _FacilityInformation extends StatelessWidget {
  const _FacilityInformation({required this.facility});

  final StayFacility facility;

  @override
  Widget build(BuildContext context) {
    final address = facility.address?.trim();
    final description = facility.description?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 164,
            width: double.infinity,
            child: PoiCoverImage(
              name: facility.name,
              extraContext: address,
              imageUrl: facility.imageUrl,
              fallback: const PoiCoverPlaceholder(
                icon: Icons.hotel_outlined,
                iconSize: 42,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(facility.name, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.xs),
        if (address != null && address.isNotEmpty) ...[
          Text(address),
          const SizedBox(height: AppSpacing.xs),
        ],
        StayAvailabilityBadge(accepting: facility.acceptingRequests),
        if (description != null && description.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(description),
        ],
      ],
    );
  }
}

final class _StayInquiryForm extends StatefulWidget {
  const _StayInquiryForm({
    required this.poiId,
    required this.itineraryId,
    required this.submitting,
    required this.error,
    required this.onSubmit,
  });

  final int poiId;
  final int? itineraryId;
  final bool submitting;
  final String? error;
  final ValueChanged<StayInquiryDraft> onSubmit;

  @override
  State<_StayInquiryForm> createState() => _StayInquiryFormState();
}

final class _StayInquiryFormState extends State<_StayInquiryForm> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _phonePattern = RegExp(r'^\+?[0-9() .-]+$');

  final _formKey = GlobalKey<FormState>();
  final _guests = TextEditingController(text: '1');
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _note = TextEditingController();
  DateTime? _arrival;
  DateTime? _departure;
  String? _dateError;

  DateTime get _todayInVietnam {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _guests.dispose();
    _name.dispose();
    _contact.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool arrival}) async {
    final today = _todayInVietnam;
    final earliest = arrival || _arrival == null
        ? today
        : DateTime(_arrival!.year, _arrival!.month, _arrival!.day + 1);
    final current = arrival ? _arrival : _departure;
    final picked = await showDatePicker(
      context: context,
      firstDate: earliest,
      lastDate: DateTime(9999, 12, arrival ? 30 : 31),
      initialDate: current != null && !current.isBefore(earliest)
          ? current
          : earliest,
      currentDate: today,
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (arrival) {
        _arrival = picked;
        if (_departure?.isAfter(picked) == false) _departure = null;
      } else {
        _departure = picked;
      }
      _dateError = null;
    });
  }

  void _submit() {
    final arrival = _arrival;
    final departure = _departure;
    final error = switch ((arrival, departure)) {
      (null, _) || (_, null) => 'Vui lòng chọn ngày nhận và ngày trả phòng.',
      (final start?, final end?)
          when start.isBefore(_todayInVietnam) || !end.isAfter(start) =>
        'Ngày nhận phòng phải từ hôm nay và ngày trả phải sau ngày nhận.',
      _ => null,
    };
    setState(() => _dateError = error);
    if (!_formKey.currentState!.validate() || error != null) return;
    FocusScope.of(context).unfocus();
    final note = _note.text.trim();
    widget.onSubmit(
      StayInquiryDraft(
        poiId: widget.poiId,
        itineraryId: widget.itineraryId,
        arrival: arrival!,
        departure: departure!,
        guests: int.parse(_guests.text),
        contactName: _name.text.trim(),
        contact: _contact.text.trim(),
        note: note.isEmpty ? null : note,
      ),
    );
  }

  String? _validateContact(String? value) {
    final contact = value?.trim() ?? '';
    final phone = contact.replaceAll(RegExp(r'[^0-9]'), '');
    if (_emailPattern.hasMatch(contact) ||
        (_phonePattern.hasMatch(contact) &&
            phone.length >= 7 &&
            phone.length <= 15)) {
      return null;
    }
    return 'Nhập email hoặc số điện thoại hợp lệ.';
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Yêu cầu lưu trú', style: Theme.of(context).textTheme.titleLarge),
        if (widget.itineraryId != null)
          const Text('Yêu cầu này sẽ được gắn với lịch trình đang xem.'),
        const SizedBox(height: AppSpacing.sm),
        _DateButton(
          label: 'Ngày nhận phòng dự kiến',
          value: _arrival,
          onPressed: widget.submitting ? null : () => _pickDate(arrival: true),
        ),
        _DateButton(
          label: 'Ngày trả phòng dự kiến',
          value: _departure,
          onPressed: widget.submitting || _arrival == null
              ? null
              : () => _pickDate(arrival: false),
        ),
        if (_dateError case final message?)
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _guests,
          readOnly: widget.submitting,
          decoration: const InputDecoration(labelText: 'Số khách'),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          validator: (value) {
            final guests = int.tryParse(value ?? '');
            return guests == null || guests <= 0 || guests > 2147483647
                ? 'Nhập số khách hợp lệ.'
                : null;
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _name,
          readOnly: widget.submitting,
          decoration: const InputDecoration(labelText: 'Tên người liên hệ'),
          textCapitalization: TextCapitalization.words,
          maxLength: 150,
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Nhập tên người liên hệ.'
              : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _contact,
          readOnly: widget.submitting,
          decoration: const InputDecoration(
            labelText: 'Email hoặc số điện thoại',
          ),
          maxLength: 254,
          validator: _validateContact,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _note,
          readOnly: widget.submitting,
          decoration: const InputDecoration(labelText: 'Ghi chú (tùy chọn)'),
          minLines: 2,
          maxLines: 4,
          maxLength: 1000,
        ),
        if (widget.error case final message?) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        FilledButton(
          onPressed: widget.submitting ? null : _submit,
          child: Text(widget.submitting ? 'Đang gửi…' : 'Gửi yêu cầu lưu trú'),
        ),
      ],
    ),
  );
}

final class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.value,
    required this.onPressed,
  });

  final String label;
  final DateTime? value;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.calendar_today_outlined),
    style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
    label: Text(value == null ? label : '$label · ${formatStayDate(value!)}'),
  );
}
