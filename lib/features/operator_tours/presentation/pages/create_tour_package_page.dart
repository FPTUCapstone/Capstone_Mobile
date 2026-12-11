import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/utils/calendar_date_format.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/domain/entities/payment_channel_status.dart';
import 'package:trip_mate_mobile/features/operator_payment_channel/domain/usecases/operator_payment_channel_usecases.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_draft.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/create_tour_package_cubit.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/create_tour_package_state.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/pages/operator_tours_page.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/widgets/submit_tour_dialog.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/widgets/tour_authoring_sections.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/widgets/tour_package_widgets.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_state.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';

const _photosStep = 3;
const _reviewStep = 4;

/// Four-step-plus-photos editor for one tour package. With [initial] it edits (or, for a package
/// that is no longer a Draft/Rejected, only shows) an existing package; without it, it creates one.
final class CreateTourPackagePage extends StatefulWidget {
  const CreateTourPackagePage({
    this.initial,
    this.cloneFrom,
    this.openReview = false,
    super.key,
  });
  final TourPackageDetail? initial;
  final TourPackageDetail? cloneFrom;
  final bool openReview;
  @override
  State<CreateTourPackagePage> createState() => _CreateTourPackagePageState();
}

final class _CreateTourPackagePageState extends State<CreateTourPackagePage> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _duration = TextEditingController(text: '1');
  int _itineraryDay = 1;

  int get _itineraryDayCount =>
      (_positiveInt(_duration.text) ?? 1).clamp(1, 365);

  int get _selectedItineraryDay => _itineraryDay.clamp(1, _itineraryDayCount);
  final _inclusions = TextEditingController();
  final _exclusions = TextEditingController();
  final _highlights = TextEditingController();
  final _requirements = TextEditingController();
  final _depositPercent = TextEditingController(text: '30');
  final _balanceDueDays = TextEditingController(text: '7');
  final List<_TourStop> _stops = [];
  final List<_Departure> _departures = [];
  // Catalogue ids in the order the operator chose them (the order is the display order).
  final List<int> _destinationIds = [];
  int? _policyId;
  int? _categoryId;
  int? _sourceTourId;
  TourTransportMode? _transportMode;
  var _allowDeposit = false;
  var _step = 0;

  bool get _isEditing => widget.initial != null;
  bool get _hasPendingChange =>
      context.read<CreateTourPackageCubit>().state.pendingChangeId != null;

  /// A package that is awaiting review, approved or published cannot be changed.
  bool _confirming = false;
  bool get _readOnly =>
      _isEditing &&
      (context.read<CreateTourPackageCubit>().state.locked ||
          !widget.initial!.status.isEditable);

  PaymentChannelState? _paymentChannel;
  bool _paymentCheckFailed = false;
  bool _checkingPayment = false;

  Future<void> _checkPaymentChannel() async {
    if (!serviceLocator.isRegistered<GetPaymentChannelUseCase>()) return;
    setState(() {
      _checkingPayment = true;
      _paymentCheckFailed = false;
    });
    try {
      final channel = await serviceLocator<GetPaymentChannelUseCase>()();
      if (mounted) setState(() => _paymentChannel = channel.status);
    } on Object {
      if (mounted) {
        setState(() {
          _paymentChannel = null;
          _paymentCheckFailed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _checkingPayment = false);
    }
  }

  Widget _paymentNotice() {
    final message = _checkingPayment
        ? 'Đang kiểm tra kênh thanh toán payOS…'
        : _paymentCheckFailed
        ? 'Chưa kiểm tra được kênh payOS. Bạn vẫn có thể lưu bản nháp.'
        : switch (_paymentChannel) {
            PaymentChannelState.noChannel => 'Bạn chưa kết nối payOS.',
            PaymentChannelState.pendingVerification =>
              'Kênh payOS đang chờ xác minh.',
            PaymentChannelState.pendingAdminApproval =>
              'Kênh payOS đang chờ quản trị viên phê duyệt.',
            PaymentChannelState.disabled => 'Kênh payOS đang bị vô hiệu hóa.',
            _ => null,
          };
    if (message == null) return const SizedBox.shrink();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          if (!_checkingPayment && !_paymentCheckFailed)
            const Text(
              'Bạn vẫn có thể lưu bản nháp. Kênh payOS cần sẵn sàng trước khi gửi phê duyệt.',
            ),
          if (!_checkingPayment)
            TextButton(
              onPressed: _paymentCheckFailed
                  ? _checkPaymentChannel
                  : () async {
                      await context.push(AppRoutes.operatorPaymentSettings);
                      if (mounted) await _checkPaymentChannel();
                    },
              child: Text(
                _paymentCheckFailed ? 'Kiểm tra lại' : 'Kết nối payOS',
              ),
            ),
        ],
      ),
    );
  }

  bool _autoAlignStops = true;
  bool _allowExit = false;
  bool _askingToExit = false;
  late int _savedForm;

  List<TextEditingController> get _formControllers => [
    _title,
    _description,
    _price,
    _duration,
    _inclusions,
    _exclusions,
    _highlights,
    _requirements,
    _depositPercent,
    _balanceDueDays,
  ];

  int get _formSignature => Object.hash(
    Object.hashAll(_formControllers.map((controller) => controller.text)),
    Object.hashAll(_stops),
    Object.hashAll(_departures),
    Object.hashAll(_destinationIds),
    _policyId,
    _categoryId,
    _transportMode,
    _allowDeposit,
  );

  void _trackForm() {
    _savedForm = _formSignature;
    for (final controller in _formControllers) {
      controller.addListener(_refreshFormState);
    }
  }

  void _refreshFormState() {
    if (mounted) setState(() {});
  }

  Future<void> _confirmExit() async {
    if (_askingToExit) return;
    _askingToExit = true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rời trang tạo tour?'),
        content: const Text('Các thay đổi chưa lưu sẽ bị mất.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Tiếp tục chỉnh sửa'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Rời trang'),
          ),
        ],
      ),
    );
    _askingToExit = false;
    if (!mounted || discard != true) return;
    setState(() => _allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  void _alignFollowingStops(int changedIndex, List<TourItineraryLeg> legs) {
    final day = _stops[changedIndex].dayNo;
    final indices = [
      for (final (index, stop) in _stops.indexed)
        if (stop.dayNo == day) index,
    ];
    for (var i = indices.indexOf(changedIndex); i + 1 < indices.length; i++) {
      final from = _stops[indices[i]];
      final to = _stops[indices[i + 1]];
      final start = _parseTimeMinutes(from.plannedTime);
      final travel = legs
          .where(
            (leg) =>
                leg.dayNo == day &&
                leg.fromSequenceNo == i + 1 &&
                leg.toSequenceNo == i + 2 &&
                leg.fromPoiId == from.poiId &&
                leg.toPoiId == to.poiId &&
                leg.transportMode ==
                    (from.transportModeToNext ?? _transportMode),
          )
          .firstOrNull
          ?.travelMinutes;
      if (start == null || travel == null) break;
      final next = start + from.stayMinutes + travel;
      if (next >= 1440) break;
      _stops[indices[i + 1]] = to.copyWith(
        plannedTime: _formatTimeMinutes(next),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.openReview) _step = _reviewStep;
    if (!_isEditing) _checkPaymentChannel();
    final seed = widget.initial ?? widget.cloneFrom;
    if (seed == null) {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day + 1, 8, 0);
      _departures.add(
        _Departure(start: start, end: start.add(const Duration(hours: 8))),
      );
      _trackForm();
      return;
    }
    final isClone = widget.initial == null && widget.cloneFrom != null;
    if (isClone) {
      _sourceTourId = seed.id;
    }
    final names = context.read<CreateTourPackageCubit>().state.poiNames;
    _title.text = seed.title;
    _description.text = seed.description;
    _price.text = seed.basePrice.toString();
    _duration.text = '${seed.durationDays}';
    _inclusions.text = seed.inclusions ?? '';
    _exclusions.text = seed.exclusions ?? '';
    _highlights.text = seed.highlights ?? '';
    _requirements.text = seed.travellerRequirements ?? '';
    _categoryId = seed.categoryId;
    _transportMode = seed.transportMode;
    _allowDeposit = seed.allowDeposit;
    _depositPercent.text = (seed.depositPercent ?? 30).toString();
    _balanceDueDays.text = (seed.balanceDueDaysBeforeDeparture ?? 7).toString();
    _destinationIds.addAll(seed.destinationIds);
    _policyId = seed.cancellationPolicyTemplateId;
    final ordered = [...seed.itineraryItems]
      ..sort((a, b) {
        final byDay = a.dayNo.compareTo(b.dayNo);
        return byDay != 0 ? byDay : a.sequenceNo.compareTo(b.sequenceNo);
      });
    for (final item in ordered) {
      _stops.add(
        _TourStop(
          poiId: item.poiId,
          name: names[item.poiId] ?? 'Địa điểm #${item.poiId}',
          dayNo: item.dayNo,
          stayMinutes: item.stayDurationMinutes,
          plannedTime: item.plannedTime,
          transportModeToNext: item.transportModeToNext,
          notes: item.notes,
        ),
      );
    }
    final nowUtc = DateTime.now().toUtc();
    for (final departure in seed.departures) {
      if (isClone &&
          (departure.status == 'Cancelled' ||
              !departure.startAtUtc.isAfter(nowUtc))) {
        continue;
      }
      _departures.add(
        _Departure(
          scheduleId: departure.id,
          start: departure.startAtUtc.toLocal(),
          end: departure.endAtUtc.toLocal(),
          status: isClone ? 'Scheduled' : departure.status,
          capacity: departure.totalCapacity,
          minimumCapacity: departure.minimumCapacity,
          adultPrice: departure.adultPrice,
          childPrice: departure.childPrice,
          infantPrice: departure.infantPrice,
          meetingPoint: departure.meetingPoint ?? '',
          registrationDeadline: departure.registrationDeadlineAtUtc?.toLocal(),
          meetingLatitude: departure.meetingLatitude,
          meetingLongitude: departure.meetingLongitude,
        ),
      );
    }
    if (isClone && _departures.isEmpty) {
      final start = DateTime.now().add(const Duration(days: 7));
      _departures.add(
        _Departure(
          start: DateTime(start.year, start.month, start.day, 8),
          end: DateTime(start.year, start.month, start.day, 8).add(
            Duration(
              days: seed.durationDays > 1 ? seed.durationDays - 1 : 0,
              hours: 8,
            ),
          ),
          adultPrice: seed.basePrice,
        ),
      );
    }
    _trackForm();
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _description,
      _price,
      _duration,
      _inclusions,
      _exclusions,
      _highlights,
      _requirements,
      _depositPercent,
      _balanceDueDays,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  int? _positiveInt(String value) {
    final number = int.tryParse(value.trim());
    return number != null && number > 0 ? number : null;
  }

  String? _required(String? value, String label) =>
      value == null || value.trim().isEmpty ? '$label là bắt buộc.' : null;

  static const _tourTimeOffset = Duration(hours: 7);

  DateTime _tourCalendarTime(DateTime time) =>
      time.toUtc().add(_tourTimeOffset);

  DateTime _endForNewDeparture(DateTime start) {
    final vietnamStart = _tourCalendarTime(start);
    return DateTime.utc(
      vietnamStart.year,
      vietnamStart.month,
      vietnamStart.day + _itineraryDayCount - 1,
      23,
      59,
      59,
      999,
    ).subtract(_tourTimeOffset).toLocal();
  }

  DateTime _departureEnd(_Departure departure) => departure.scheduleId == null
      ? _endForNewDeparture(departure.start)
      : departure.end;

  String _departureDates(BuildContext context, _Departure departure) {
    final format = MaterialLocalizations.of(context).formatMediumDate;
    final end = _departureEnd(departure);
    return '${format(departure.start)} → ${format(end)}';
  }

  bool _isWholeVnd(num? value) => value == null || value == value.truncate();

  bool _validStep() {
    if (_step == 0) {
      if (!_formKey.currentState!.validate()) return false;
      if (_destinationIds.isEmpty) {
        return _notice('Vui lòng chọn ít nhất một điểm đến.');
      }
      if (_policyId == null) {
        return _notice('Vui lòng chọn chính sách hủy.');
      }
      return true;
    }
    if (_step == 1 && _stops.isEmpty) {
      return _notice('Vui lòng thêm ít nhất một điểm tham quan.');
    }
    if (_step == 1) {
      final duration = _positiveInt(_duration.text) ?? 1;
      if (_stops.any((stop) => stop.dayNo > duration)) {
        return _notice('Mỗi điểm dừng phải nằm trong số ngày của tour.');
      }
    }
    if (_step == 2 && _departures.isEmpty) {
      return _notice('Vui lòng thêm ít nhất một lịch khởi hành.');
    }
    return true;
  }

  bool _notice(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    return false;
  }

  Future<void> _choosePoi() async {
    final day = _selectedItineraryDay;
    final poi = await showModalBottomSheet<PoiSummary>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BlocProvider(
        create: (_) => serviceLocator<PoiListCubit>()..loadInitial(),
        child: const _PoiPickerSheet(),
      ),
    );
    if (mounted && poi != null) {
      final stayMinutes = poi.averageVisitDurationMinutes > 0
          ? poi.averageVisitDurationMinutes
          : 60;
      setState(
        () => _stops.add(
          _TourStop(
            poiId: poi.id,
            name: poi.name,
            isOpenNow: poi.isOpenNow,
            stayMinutes: stayMinutes,
            dayNo: day,
            plannedTime: _defaultPlannedTimeForDay(day),
          ),
        ),
      );
      _scheduleWarningsEvaluation();
    }
  }

  List<TourItineraryStopDraft> _buildItineraryStopDrafts() {
    final sequenceByDay = <int, int>{};
    return [
      for (final stop in _stops)
        TourItineraryStopDraft(
          poiId: stop.poiId,
          dayNo: stop.dayNo,
          sequenceNo: sequenceByDay.update(
            stop.dayNo,
            (value) => value + 1,
            ifAbsent: () => 1,
          ),
          stayDurationMinutes: stop.stayMinutes,
          plannedTime: stop.plannedTime,
          transportModeToNext: stop.transportModeToNext,
          notes: stop.notes,
        ),
    ];
  }

  void _scheduleWarningsEvaluation({bool immediate = false}) {
    if (!mounted || _readOnly) return;
    final seed = widget.initial ?? widget.cloneFrom;
    final scheduledDepartures = _departures.where(
      (departure) => departure.status == 'Scheduled',
    );
    final request = TourItineraryWarningsEvaluationRequest(
      itineraryItems: _buildItineraryStopDrafts(),
      durationDays: _positiveInt(_duration.text) ?? 1,
      transportMode: _transportMode,
      timeZoneId: seed?.timeZoneId ?? 'Asia/Ho_Chi_Minh',
      firstDepartureStartAtUtc: scheduledDepartures.isNotEmpty
          ? scheduledDepartures
                .map((departure) => departure.start)
                .reduce((a, b) => a.isBefore(b) ? a : b)
          : null,
    );
    final cubit = context.read<CreateTourPackageCubit>();
    if (immediate) {
      cubit.evaluateItineraryWarningsNow(request);
    } else {
      cubit.scheduleItineraryWarnings(request);
    }
  }

  void _moveStop(int index, int delta) {
    final target = index + delta;
    if (_readOnly || target < 0 || target >= _stops.length) return;
    setState(() {
      final moved = _stops.removeAt(index);
      _stops.insert(target, moved);
    });
    _scheduleWarningsEvaluation();
  }

  String _defaultPlannedTimeForDay(int dayNo) {
    var nextMinutes = 9 * 60;
    for (final stop in _stops.where((item) => item.dayNo == dayNo)) {
      final startMinutes = _parsePlannedMinutes(stop.plannedTime);
      if (startMinutes != null) {
        final candidateEnd = startMinutes + stop.stayMinutes + 15;
        if (candidateEnd > nextMinutes) {
          nextMinutes = candidateEnd;
        }
      }
    }
    final clamped = nextMinutes.clamp(8 * 60, 22 * 60);
    final hh = (clamped ~/ 60).toString().padLeft(2, '0');
    final mm = (clamped % 60).toString().padLeft(2, '0');
    return '$hh:$mm:00';
  }

  int? _parsePlannedMinutes(String? value) {
    if (value == null) return null;
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})(?::\d{2})?$',
    ).firstMatch(value.trim());
    if (match == null) return null;
    final hh = int.tryParse(match.group(1)!);
    final mm = int.tryParse(match.group(2)!);
    if (hh == null || mm == null || hh < 0 || hh > 23 || mm < 0 || mm > 59) {
      return null;
    }
    return hh * 60 + mm;
  }

  String? _normalizePlannedTime(String raw, String? fallback) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    final mins = _parsePlannedMinutes(trimmed);
    if (mins == null) return fallback;
    final hh = (mins ~/ 60).toString().padLeft(2, '0');
    final mm = (mins % 60).toString().padLeft(2, '0');
    return '$hh:$mm:00';
  }

  Future<T?> _showEditorDialog<T>({required WidgetBuilder builder}) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<T>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: builder,
    );
    final result = await navigator.push(route);
    // Field controllers remain attached until the dialog's exit animation ends.
    await route.completed;
    return result;
  }

  Future<void> _editStop(int index) async {
    if (_readOnly) return;
    final old = _stops[index];
    final day = TextEditingController(text: '${old.dayNo}');
    final stay = TextEditingController(text: '${old.stayMinutes}');
    final planned = TextEditingController(
      text: old.plannedTime != null && old.plannedTime!.length >= 5
          ? old.plannedTime!.substring(0, 5)
          : '09:00',
    );
    TourTransportMode? transportModeToNext = old.transportModeToNext;
    final result = await _showEditorDialog<_TourStop>(
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(old.name),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: day,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Ngày thứ'),
                ),
                TextField(
                  controller: planned,
                  keyboardType: TextInputType.datetime,
                  decoration: const InputDecoration(
                    labelText: 'Giờ bắt đầu dự kiến (HH:mm)',
                    hintText: '09:00',
                  ),
                ),
                TextField(
                  controller: stay,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Thời lượng dừng (phút)',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<TourTransportMode?>(
                  initialValue: transportModeToNext,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Phương tiện tới điểm sau',
                  ),
                  items: [
                    const DropdownMenuItem<TourTransportMode?>(
                      value: null,
                      child: Text('Theo phương tiện chung của tour'),
                    ),
                    for (final mode in TourTransportMode.values)
                      DropdownMenuItem<TourTransportMode?>(
                        value: mode,
                        child: Text(mode.label),
                      ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => transportModeToNext = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                old.copyWith(
                  dayNo: _positiveInt(day.text) ?? old.dayNo,
                  stayMinutes: _positiveInt(stay.text) ?? old.stayMinutes,
                  plannedTime: _normalizePlannedTime(
                    planned.text,
                    old.plannedTime,
                  ),
                  transportModeToNext: transportModeToNext,
                  clearTransportModeToNext: transportModeToNext == null,
                ),
              ),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    day.dispose();
    stay.dispose();
    planned.dispose();
    if (mounted && result != null) {
      final legs = context.read<CreateTourPackageCubit>().state.effectiveLegs;
      setState(() {
        _stops[index] = result;
        if (_autoAlignStops &&
            result.dayNo == old.dayNo &&
            (result.plannedTime != old.plannedTime ||
                result.stayMinutes != old.stayMinutes)) {
          _alignFollowingStops(index, legs);
        }
      });
      _scheduleWarningsEvaluation();
    }
  }

  Future<void> _editDeparture(int index) async {
    if (_readOnly) return;
    final old = _departures[index];
    if (_lockedDeparture(old)) return;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: old.start.isBefore(now) ? now : old.start,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
    );
    if (!mounted || date == null) return;
    final capacity = TextEditingController(text: '${old.capacity}');
    final meeting = TextEditingController(text: old.meetingPoint);
    final meetingLat = TextEditingController(
      text: old.meetingLatitude?.toString() ?? '',
    );
    final meetingLng = TextEditingController(
      text: old.meetingLongitude?.toString() ?? '',
    );
    final minimumCapacity = TextEditingController(
      text: '${old.minimumCapacity}',
    );
    final usesOptionalPrice = _usesOptionalDeparturePrice(old);
    final adultPrice = TextEditingController(
      text:
          old.adultPrice?.toString() ?? (usesOptionalPrice ? '' : _price.text),
    );
    final childPrice = TextEditingController(
      text: old.childPrice?.toString() ?? '',
    );
    final infantPrice = TextEditingController(
      text: old.infantPrice?.toString() ?? '',
    );
    DateTime? deadline = old.registrationDeadline;
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<_Departure>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Lịch khởi hành'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [
                Text(
                  'Khởi hành: ${MaterialLocalizations.of(context).formatMediumDate(date)}',
                ),
                Text(
                  'Kết thúc: ${MaterialLocalizations.of(context).formatMediumDate(old.scheduleId == null ? _endForNewDeparture(date.copyWith(hour: old.start.hour, minute: old.start.minute)) : date.add(old.end.difference(DateUtils.dateOnly(old.start))))}',
                ),
                TextField(
                  controller: capacity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tổng số chỗ'),
                ),
                TextField(
                  controller: minimumCapacity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Số khách tối thiểu',
                  ),
                ),
                TextField(
                  controller: adultPrice,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Giá người lớn (VND nguyên)',
                    hintText: usesOptionalPrice
                        ? 'Để trống để dùng giá tour'
                        : null,
                  ),
                ),
                TextField(
                  controller: childPrice,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Giá trẻ em (tùy chọn)',
                  ),
                ),
                TextField(
                  controller: infantPrice,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Giá em bé (tùy chọn)',
                  ),
                ),
                TextField(
                  controller: meeting,
                  decoration: const InputDecoration(labelText: 'Điểm đón'),
                ),
                TextField(
                  controller: meetingLat,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Vĩ độ (tùy chọn)',
                  ),
                ),
                TextField(
                  controller: meetingLng,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Kinh độ (tùy chọn)',
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        deadline == null
                            ? 'Không có hạn đăng ký'
                            : 'Hạn đăng ký: ${MaterialLocalizations.of(context).formatMediumDate(deadline!)}',
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate: date.subtract(const Duration(days: 1)),
                          firstDate: now,
                          lastDate: date.subtract(const Duration(days: 1)),
                        );
                        if (picked != null) {
                          setDialogState(() => deadline = picked);
                        }
                      },
                      child: const Text('Đặt'),
                    ),
                    if (deadline != null)
                      TextButton(
                        onPressed: () => setDialogState(() => deadline = null),
                        child: const Text('Xóa'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                final adultPriceText = adultPrice.text.trim();
                final start = DateUtils.isSameDay(old.start, date)
                    ? old.start
                    : old.start.copyWith(
                        year: date.year,
                        month: date.month,
                        day: date.day,
                      );
                Navigator.pop(
                  dialogContext,
                  _Departure(
                    scheduleId: old.scheduleId,
                    start: start,
                    end: old.scheduleId == null
                        ? _endForNewDeparture(start)
                        : start.add(old.end.difference(old.start)),
                    status: old.status,
                    capacity: _positiveInt(capacity.text) ?? old.capacity,
                    minimumCapacity:
                        _positiveInt(minimumCapacity.text) ??
                        old.minimumCapacity,
                    adultPrice: usesOptionalPrice && adultPriceText.isEmpty
                        ? null
                        : num.tryParse(adultPriceText) ?? old.adultPrice,
                    childPrice: childPrice.text.trim().isEmpty
                        ? null
                        : num.tryParse(childPrice.text.trim()),
                    infantPrice: infantPrice.text.trim().isEmpty
                        ? null
                        : num.tryParse(infantPrice.text.trim()),
                    meetingPoint: meeting.text,
                    registrationDeadline: deadline,
                    meetingLatitude: meetingLat.text.trim().isEmpty
                        ? null
                        : double.tryParse(meetingLat.text.trim()),
                    meetingLongitude: meetingLng.text.trim().isEmpty
                        ? null
                        : double.tryParse(meetingLng.text.trim()),
                  ),
                );
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    final result = await navigator.push(route);
    await route.completed;
    capacity.dispose();
    meeting.dispose();
    meetingLat.dispose();
    meetingLng.dispose();
    minimumCapacity.dispose();
    adultPrice.dispose();
    childPrice.dispose();
    infantPrice.dispose();
    if (mounted && result != null) {
      setState(() => _departures[index] = result);
      _scheduleWarningsEvaluation();
    }
  }

  /// Validates the whole form and builds the request, or explains what is wrong and returns null.
  TourPackageDraft? _buildDraft() {
    final policyId = _policyId;
    final price = num.tryParse(_price.text.trim());
    final duration = _positiveInt(_duration.text);
    if (_title.text.trim().isEmpty ||
        _description.text.trim().isEmpty ||
        price == null ||
        price <= 0 ||
        duration == null ||
        policyId == null) {
      _jumpToRequirement(0, _basicTarget);
      _notice('Vui lòng hoàn thiện thông tin cơ bản trước.');
      return null;
    }
    if (_destinationIds.isEmpty) {
      _jumpToRequirement(0, _basicTarget);
      _notice('Vui lòng chọn ít nhất một điểm đến.');
      return null;
    }
    if (_stops.isEmpty || _departures.isEmpty) {
      if (_stops.isEmpty) {
        _jumpToRequirement(1, _itineraryTarget);
      } else {
        _jumpToRequirement(2, _departureTarget);
      }
      _notice(
        'Vui lòng thêm ít nhất một điểm dừng lịch trình và một lịch khởi hành.',
      );
      return null;
    }
    if (_stops.any((stop) => stop.dayNo > duration)) {
      _jumpToRequirement(1, _itineraryTarget);
      _notice('Mỗi điểm dừng phải nằm trong số ngày của tour.');
      return null;
    }
    final editableDepartures = _departures.where(
      (departure) => !_lockedDeparture(departure),
    );
    if (editableDepartures.any((departure) {
      final end = _departureEnd(departure);
      final start = departure.start;
      final lastDay = DateTime(
        start.year,
        start.month,
        start.day + duration - 1,
      );
      return !end.isAfter(start) || DateUtils.dateOnly(end).isBefore(lastDay);
    })) {
      _jumpToRequirement(2, _departureTarget);
      _notice('Lịch khởi hành phải bao phủ đủ $duration ngày của tour.');
      return null;
    }
    final invalidDeparture = editableDepartures.any(
      (departure) =>
          departure.minimumCapacity > departure.capacity ||
          (departure.adultPrice != null && departure.adultPrice! <= 0) ||
          (departure.childPrice != null && departure.childPrice! < 0) ||
          (departure.infantPrice != null && departure.infantPrice! < 0) ||
          (departure.registrationDeadline != null &&
              !departure.registrationDeadline!.isBefore(departure.start)),
    );
    if (invalidDeparture) {
      _jumpToRequirement(2, _departureTarget);
      _notice(
        'Mỗi lịch khởi hành cần có giá người lớn lớn hơn 0, số khách tối thiểu không vượt quá tổng số chỗ và hạn đăng ký trước ngày khởi hành.',
      );
      return null;
    }
    final prices = [
      price,
      for (final departure in editableDepartures) ...[
        departure.adultPrice,
        departure.childPrice,
        departure.infantPrice,
      ],
    ];
    if (!prices.every(_isWholeVnd)) {
      _notice('Giá phải là số tiền VND nguyên.');
      return null;
    }
    num? depositPercentValue;
    int? balanceDaysValue;
    if (_allowDeposit) {
      depositPercentValue = num.tryParse(_depositPercent.text.trim());
      balanceDaysValue = int.tryParse(_balanceDueDays.text.trim());
      if (depositPercentValue == null ||
          depositPercentValue < 10 ||
          depositPercentValue > 90) {
        _notice('Tỷ lệ đặt cọc phải từ 10% đến 90%.');
        return null;
      }
      if (balanceDaysValue == null ||
          balanceDaysValue < 4 ||
          balanceDaysValue > 180) {
        _notice(
          'Hạn thanh toán phần còn lại phải từ 4 đến 180 ngày trước khởi hành.',
        );
        return null;
      }
    }
    // Stops keep the order the operator arranged; sequence is per day, starting at 1.
    final initial = widget.initial;
    return TourPackageDraft(
      title: _title.text,
      description: _description.text,
      basePrice: price,
      durationDays: duration,
      categoryId: _categoryId ?? initial?.categoryId,
      timeZoneId: initial?.timeZoneId ?? widget.cloneFrom?.timeZoneId,
      transportMode: _transportMode,
      sourceTourId: _sourceTourId,
      allowDeposit: _allowDeposit,
      depositPercent: depositPercentValue,
      balanceDueDaysBeforeDeparture: balanceDaysValue,
      inclusions: _inclusions.text,
      exclusions: _exclusions.text,
      highlights: _highlights.text,
      travellerRequirements: _requirements.text,
      destinationIds: List.unmodifiable(_destinationIds),
      cancellationPolicyTemplateId: policyId,
      itineraryItems: _buildItineraryStopDrafts(),
      schedules: [
        for (final item in _departures)
          TourScheduleDraft(
            scheduleId: item.scheduleId,
            startAtUtc: item.start,
            endAtUtc: _departureEnd(item),
            totalCapacity: item.capacity,
            minimumCapacity: item.minimumCapacity,
            registrationDeadlineAtUtc: item.registrationDeadline,
            adultPrice: _usesOptionalDeparturePrice(item)
                ? item.adultPrice
                : item.adultPrice ?? price,
            childPrice: item.childPrice,
            infantPrice: item.infantPrice,
            meetingPoint: item.meetingPoint,
            meetingLatitude: item.meetingLatitude,
            meetingLongitude: item.meetingLongitude,
          ),
      ],
    );
  }

  void _save() {
    final draft = _buildDraft();
    if (draft != null) context.read<CreateTourPackageCubit>().submit(draft);
  }

  final _basicTarget = GlobalKey();
  final _itineraryTarget = GlobalKey();
  final _departureTarget = GlobalKey();
  final _photoTarget = GlobalKey();
  final _readinessTarget = GlobalKey();

  void _jumpToRequirement(int step, GlobalKey target) {
    setState(() => _step = step);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final destination = target.currentContext;
      if (!mounted || destination == null) return;
      Scrollable.ensureVisible(
        destination,
        alignment: 0.08,
        duration: const Duration(milliseconds: 280),
      );
    });
  }

  void _showReviewRequirement(String code) {
    final (step, target) = switch (code) {
      'itinerary_missing' => (1, _itineraryTarget),
      'future_departure_missing' => (2, _departureTarget),
      'primary_image_missing' => (_photosStep, _photoTarget),
      'payment_channel_not_ready' => (_reviewStep, _readinessTarget),
      _ => (0, _basicTarget),
    };
    _jumpToRequirement(step, target);
    _notice(tourBlockerMessage(code));
  }

  Future<void> _submitForReview() async {
    final cubit = context.read<CreateTourPackageCubit>();
    if (_confirming || _readOnly || cubit.state.mutationBusy) return;
    final draft = _buildDraft();
    if (draft == null) return;
    final tour = cubit.state.detail;
    if (!_hasPendingChange &&
        (tour?.reviewBlockers.contains('payment_channel_not_ready') ?? false)) {
      _showReviewRequirement('payment_channel_not_ready');
      return;
    }
    _confirming = true;
    final confirmed = await showDialog<({String? note})>(
      context: context,
      builder: (_) => SubmitTourDialog(
        title: draft.title,
        pendingChange: _hasPendingChange,
      ),
    );
    _confirming = false;
    if (confirmed != null && mounted) {
      await cubit.saveAndSubmitForReview(draft, submissionNote: confirmed.note);
    }
  }

  Future<void> _reopenDeparture(TourPackageDetail detail) async {
    final draft = await showAddTourDepartureDialog(context, detail: detail);
    if (!mounted || draft == null) return;
    final added = await context.read<CreateTourPackageCubit>().reopenDeparture(
      draft,
    );
    if (!mounted || added == null) return;
    setState(() {
      _departures.add(
        _Departure(
          start: added.startAtUtc.toLocal(),
          end: added.endAtUtc.toLocal(),
          status: added.status,
          capacity: added.totalCapacity,
          minimumCapacity: added.minimumCapacity,
          adultPrice: added.adultPrice,
          childPrice: added.childPrice,
          infantPrice: added.infantPrice,
          meetingPoint: added.meetingPoint ?? '',
          registrationDeadline: added.registrationDeadlineAtUtc?.toLocal(),
          meetingLatitude: added.meetingLatitude,
          meetingLongitude: added.meetingLongitude,
        ),
      );
    });
    _notice('Đã mở lịch khởi hành mới.');
  }

  Future<void> _confirmDeleteDraft(TourPackageDetail detail) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa bản nháp tour?'),
        content: Text(
          _hasPendingChange
              ? 'Xóa bản nháp chỉnh sửa của "${detail.title}"?'
              : 'Xóa "${detail.title}"? Bản nháp chưa đăng này sẽ bị xóa vĩnh viễn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      final pending = _hasPendingChange;
      final deleted = await context
          .read<CreateTourPackageCubit>()
          .deleteDraft();
      if (mounted && pending && deleted) _notice('Đã xóa bản nháp chỉnh sửa.');
    }
  }

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<CreateTourPackageCubit, CreateTourPackageState>(
        listenWhen: (previous, current) => previous.status != current.status,
        listener: (context, state) {
          if (state.status == CreateTourPackageStatus.failure &&
              state.failure != null) {
            _notice(state.failure!.message);
          }
          if (state.status == CreateTourPackageStatus.success) {
            setState(() => _savedForm = _formSignature);
            if (_isEditing) {
              _notice('Đã lưu thay đổi.');
            } else {
              _notice(
                'Đã lưu bản nháp tour. Bạn có thể kiểm tra và gửi phê duyệt.',
              );
              context.pushReplacement(
                AppRoutes.editTourPackagePath(state.tourId!),
                extra: true,
              );
            }
          }
        },
      ),
      BlocListener<CreateTourPackageCubit, CreateTourPackageState>(
        listenWhen: (previous, current) =>
            previous.reviewStatus != current.reviewStatus,
        listener: (context, state) {
          if ((state.reviewStatus == TourReviewStatus.failure ||
                  state.reviewStatus == TourReviewStatus.uncertain) &&
              state.reviewFailure != null) {
            final blockers = state.detail?.reviewBlockers ?? const <String>[];
            if (state.reviewStatus == TourReviewStatus.failure &&
                blockers.isNotEmpty) {
              _showReviewRequirement(blockers.first);
            } else {
              _notice(state.reviewFailure!.message);
            }
          }
          if (state.reviewStatus == TourReviewStatus.submitted) {
            _savedForm = _formSignature;
            _allowExit = true;
            _notice('Đã gửi phê duyệt.');
            if (state.pendingChangeId == null && context.canPop()) {
              context.pop();
            }
          }
        },
      ),
      BlocListener<CreateTourPackageCubit, CreateTourPackageState>(
        listenWhen: (previous, current) =>
            previous.mediaFailure != current.mediaFailure &&
            current.mediaFailure != null,
        listener: (context, state) => _notice(state.mediaFailure!.message),
      ),
      BlocListener<CreateTourPackageCubit, CreateTourPackageState>(
        listenWhen: (previous, current) =>
            previous.departureFailure != current.departureFailure &&
            current.departureFailure != null,
        listener: (context, state) => _notice(state.departureFailure!.message),
      ),
      BlocListener<CreateTourPackageCubit, CreateTourPackageState>(
        listenWhen: (previous, current) =>
            previous.deleteFailure != current.deleteFailure &&
            current.deleteFailure != null,
        listener: (context, state) => _notice(state.deleteFailure!.message),
      ),
      BlocListener<CreateTourPackageCubit, CreateTourPackageState>(
        listenWhen: (previous, current) => !previous.deleted && current.deleted,
        listener: (context, state) {
          _allowExit = true;
          _notice('Đã xóa bản nháp.');
          if (context.canPop()) context.pop();
        },
      ),
    ],
    child: BlocBuilder<CreateTourPackageCubit, CreateTourPackageState>(
      builder: (context, state) {
        final c = context.tmColors;
        final activeDetail = state.detail ?? widget.initial;
        final cubit = context.read<CreateTourPackageCubit>();
        return PopScope(
          canPop:
              _allowExit ||
              (!state.mutationBusy &&
                  (_readOnly ||
                      (_savedForm == _formSignature &&
                          cubit.queuedPhotos.isEmpty))),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && !state.mutationBusy) _confirmExit();
          },
          child: Scaffold(
            backgroundColor: c.canvas,
            appBar: AppCoastalAppBar(
              title: _hasPendingChange
                  ? 'Bản nháp chỉnh sửa'
                  : _isEditing
                  ? 'Chỉnh sửa gói tour'
                  : 'Tạo gói tour',
            ),
            body: SafeArea(
              child: Column(
                children: [
                  if (widget.cloneFrom != null && !_isEditing)
                    TourPackageBanner(
                      icon: Icons.copy_all_outlined,
                      message:
                          'Đang tạo bản nháp v${widget.cloneFrom!.versionNo + 1} từ v${widget.cloneFrom!.versionNo}. Khi phiên bản này được duyệt sẽ thay thế phiên bản trước.',
                    ),
                  if (activeDetail != null &&
                      activeDetail.status == TourPackageStatus.rejected &&
                      activeDetail.rejectionReason != null)
                    TourPackageBanner(
                      icon: Icons.report_gmailerrorred_outlined,
                      message:
                          'Bị từ chối: ${activeDetail.rejectionReason}. Vui lòng chỉnh sửa và gửi duyệt lại.',
                    ),
                  if (_hasPendingChange &&
                      activeDetail?.status == TourPackageStatus.pending)
                    const TourPackageBanner(
                      icon: Icons.lock_outline,
                      message:
                          'Bản nháp đang chờ duyệt. Gói tour hiện tại vẫn được giữ nguyên.',
                    ),
                  if (!_hasPendingChange && _readOnly && activeDetail != null)
                    TourPackageBanner(
                      icon: Icons.lock_outline,
                      message:
                          'Gói tour này (v${activeDetail.versionNo}) đang ở trạng thái ${effectiveTourStatusLabel(activeDetail.status, activeDetail.publishedAtUtc).toLowerCase()} và không thể chỉnh sửa. Nhân viên sẽ xét duyệt các gói đã gửi trước khi phê duyệt và đăng bán.',
                    ),
                  if (activeDetail != null &&
                      (activeDetail.isLivePublished ||
                          activeDetail.canCreateNewVersion ||
                          activeDetail.status == TourPackageStatus.draft ||
                          (_hasPendingChange &&
                              activeDetail.status.isEditable)))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.xs,
                        AppSpacing.md,
                        0,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            if (activeDetail.isLivePublished)
                              OutlinedButton.icon(
                                onPressed: state.mutationBusy
                                    ? null
                                    : () => _reopenDeparture(activeDetail),
                                icon: const Icon(
                                  Icons.event_available_outlined,
                                ),
                                label: Text(
                                  state.departureBusy
                                      ? 'Đang mở bán...'
                                      : 'Mở lịch khởi hành mới',
                                ),
                              ),
                            if (!_hasPendingChange &&
                                activeDetail.status.supportsPendingChange)
                              OutlinedButton.icon(
                                onPressed: state.mutationBusy
                                    ? null
                                    : context
                                          .read<CreateTourPackageCubit>()
                                          .openPendingChange,
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Mở bản nháp chỉnh sửa'),
                              ),
                            if (!_hasPendingChange &&
                                activeDetail.canCreateNewVersion)
                              OutlinedButton.icon(
                                onPressed: state.mutationBusy
                                    ? null
                                    : () => context.push(
                                        AppRoutes.createTourPackage,
                                        extra: activeDetail,
                                      ),
                                icon: const Icon(Icons.copy_all_outlined),
                                label: Text(
                                  'Tạo bản nháp v${activeDetail.versionNo + 1}',
                                ),
                              ),
                            if ((_hasPendingChange && !_readOnly) ||
                                (!_hasPendingChange &&
                                    activeDetail.status ==
                                        TourPackageStatus.draft))
                              TextButton.icon(
                                onPressed: state.mutationBusy
                                    ? null
                                    : () => _confirmDeleteDraft(activeDetail),
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Xóa bản nháp'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (state.reviewStatus == TourReviewStatus.uncertain)
                    TextButton.icon(
                      onPressed: () => context
                          .read<CreateTourPackageCubit>()
                          .loadDetail(state.detail!.id),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tải lại trạng thái gửi duyệt'),
                    ),
                  Expanded(child: _stepper(context, state)),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _stepper(BuildContext context, CreateTourPackageState state) {
    final saving = state.status == CreateTourPackageStatus.submitting;
    final submittingReview = state.reviewStatus == TourReviewStatus.submitting;
    final busy = state.mutationBusy;
    return Stepper(
      currentStep: _step,
      onStepTapped: (value) {
        if (value <= _step || _validStep()) setState(() => _step = value);
      },
      onStepContinue: () {
        if (_step < _reviewStep) {
          if (_validStep()) setState(() => _step++);
        }
      },
      onStepCancel: _step == 0
          ? () => Navigator.of(context).maybePop()
          : () => setState(() => _step--),
      controlsBuilder: (_, details) => details.stepIndex != _step
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (_step < _reviewStep)
                    FilledButton(
                      onPressed: details.onStepContinue,
                      child: const Text('Tiếp tục'),
                    )
                  else if (!_readOnly) ...[
                    FilledButton(
                      onPressed: busy ? null : _save,
                      child: Text(
                        saving
                            ? 'Đang lưu...'
                            : !_isEditing &&
                                  state.tourId != null &&
                                  context
                                      .read<CreateTourPackageCubit>()
                                      .queuedPhotos
                                      .isNotEmpty
                            ? 'Thử tải ảnh lại'
                            : 'Lưu bản nháp',
                      ),
                    ),
                    if (_isEditing)
                      OutlinedButton(
                        onPressed: busy ? null : _submitForReview,
                        child: Text(
                          submittingReview ? 'Đang gửi...' : 'Gửi phê duyệt',
                        ),
                      ),
                  ],
                  TextButton(
                    onPressed: details.onStepCancel,
                    child: Text(_step == 0 ? 'Hủy' : 'Quay lại'),
                  ),
                ],
              ),
            ),
      steps: [
        Step(
          title: const Text('Thông tin cơ bản'),
          content: KeyedSubtree(key: _basicTarget, child: _basicStep(state)),
          isActive: _step >= 0,
        ),
        Step(
          title: Text('Lịch trình (${_stops.length})'),
          content: KeyedSubtree(key: _itineraryTarget, child: _itineraryStep()),
          isActive: _step >= 1,
        ),
        Step(
          title: Text('Lịch khởi hành (${_departures.length})'),
          content: KeyedSubtree(
            key: _departureTarget,
            child: _scheduleStep(state.detail ?? widget.initial),
          ),
          isActive: _step >= 2,
        ),
        Step(
          title: Text('Hình ảnh', key: _photoTarget),
          content: _hasPendingChange
              ? const Text('Bản nháp sử dụng ảnh của gói tour hiện tại.')
              : _isEditing
              ? TourPhotosSection(
                  media: state.media,
                  busy: busy,
                  readOnly: _readOnly,
                  onAdd: () =>
                      context.read<CreateTourPackageCubit>().addImage(),
                  onSetPrimary: (id) => context
                      .read<CreateTourPackageCubit>()
                      .setPrimaryImage(id),
                  onDelete: (id) =>
                      context.read<CreateTourPackageCubit>().deleteImage(id),
                )
              : _draftPhotosStep(busy),
          isActive: _step >= _photosStep,
        ),
        Step(
          title: const Text('Xem trước & lưu'),
          content: _reviewStep_(state),
          isActive: _step >= _reviewStep,
        ),
      ],
    );
  }

  Widget _draftPhotosStep(bool busy) {
    final cubit = context.read<CreateTourPackageCubit>();
    final photos = cubit.queuedPhotos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          cubit.draftCoverUploaded
              ? 'Ảnh bìa đã tải lên. Lưu bản nháp để tải các ảnh còn lại.'
              : 'Ảnh đầu tiên là ảnh bìa. Ảnh sẽ được tải lên khi lưu bản nháp.',
        ),
        for (final (index, photo) in photos.indexed)
          Padding(
            key: ValueKey(photo.key),
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.memory(
                    Uint8List.fromList(photo.image.bytes),
                    height: 120,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const Text('Không xem trước được ảnh.'),
                  ),
                  Text(
                    index == 0 && !cubit.draftCoverUploaded
                        ? 'Ảnh bìa'
                        : 'Ảnh ${index + 1}',
                  ),
                  TextFormField(
                    initialValue: photo.caption,
                    enabled: !busy && !photo.attempted,
                    maxLength: 500,
                    onChanged: (value) => photo.caption = value,
                    decoration: const InputDecoration(
                      labelText: 'Chú thích ảnh',
                    ),
                  ),
                  Wrap(
                    children: [
                      if (index > 0 && !cubit.draftCoverUploaded)
                        TextButton(
                          onPressed:
                              busy || photo.attempted || photos.first.attempted
                              ? null
                              : () => setState(
                                  () => cubit.reorderDraftPhoto(index, 0),
                                ),
                          child: const Text('Đặt làm ảnh bìa'),
                        ),
                      for (final (offset, icon, label) in [
                        (-1, Icons.arrow_upward, 'Di chuyển ảnh lên'),
                        (1, Icons.arrow_downward, 'Di chuyển ảnh xuống'),
                      ])
                        if (index + offset >= 0 &&
                            index + offset < photos.length)
                          IconButton(
                            tooltip: label,
                            icon: Icon(icon),
                            onPressed:
                                busy ||
                                    photo.attempted ||
                                    photos[index + offset].attempted
                                ? null
                                : () => setState(
                                    () => cubit.reorderDraftPhoto(
                                      index,
                                      index + offset,
                                    ),
                                  ),
                          ),
                      IconButton(
                        tooltip: 'Bỏ ảnh',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: busy || photo.attempted
                            ? null
                            : () =>
                                  setState(() => cubit.removeDraftPhoto(index)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: busy || photos.length >= 10 ? null : cubit.pickDraftPhoto,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Chọn ảnh'),
        ),
      ],
    );
  }

  Widget _basicStep(CreateTourPackageState state) => Form(
    key: _formKey,
    child: Column(
      children: [
        if (!_isEditing) _paymentNotice(),
        TextFormField(
          controller: _title,
          enabled: !_readOnly,
          decoration: const InputDecoration(labelText: 'Tên gói tour'),
          validator: (value) => _required(value, 'Tên gói tour'),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _description,
          enabled: !_readOnly,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Mô tả'),
          validator: (value) => _required(value, 'Mô tả'),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _price,
          enabled: !_readOnly,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Giá cơ bản (VND)'),
          validator: (value) {
            final price = num.tryParse(value ?? '');
            if (price == null || price <= 0) {
              return 'Vui lòng nhập mức giá lớn hơn 0.';
            }
            return _isWholeVnd(price)
                ? null
                : 'Vui lòng nhập số tiền VND nguyên.';
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _duration,
          enabled: !_readOnly,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Thời lượng (ngày)'),
          onChanged: (_) => _scheduleWarningsEvaluation(),
          validator: (value) => _positiveInt(value ?? '') == null
              ? 'Vui lòng nhập số ngày lớn hơn 0.'
              : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final (controller, label) in [
          (_highlights, 'Điểm nổi bật (tùy chọn)'),
          (_inclusions, 'Bao gồm (tùy chọn)'),
          (_exclusions, 'Không bao gồm (tùy chọn)'),
          (_requirements, 'Yêu cầu đối với du khách (tùy chọn)'),
        ]) ...[
          TextFormField(
            controller: controller,
            enabled: !_readOnly,
            minLines: 1,
            maxLines: 4,
            maxLength: 4000,
            decoration: InputDecoration(labelText: label),
          ),
          if (controller == _requirements) ...[
            TourPackingChecklistTags(
              requirementsText: _requirements.text,
              enabled: !_readOnly,
              onToggleTag: (tag) => setState(() {
                _requirements.text = togglePackingChecklistTag(
                  _requirements.text,
                  tag,
                );
              }),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          const SizedBox(height: AppSpacing.xs),
        ],
        const SizedBox(height: AppSpacing.sm),
        TourOptionsSection(
          state: state,
          enabled: !_readOnly,
          selectedDestinationIds: _destinationIds,
          selectedPolicyId: _policyId,
          selectedCategoryId: _categoryId,
          onToggleDestination: (id) => setState(() {
            if (_destinationIds.contains(id)) {
              _destinationIds.remove(id);
            } else if (_destinationIds.length < maxTourDestinations) {
              _destinationIds.add(id);
            }
          }),
          onPolicyChanged: (id) => setState(() => _policyId = id),
          onCategoryChanged: (id) => setState(() => _categoryId = id),
          onRetry: () => context.read<CreateTourPackageCubit>().loadOptions(),
        ),
        const SizedBox(height: AppSpacing.md),
        if (!_hasPendingChange)
          TourDepositSettingsSection(
            allowDeposit: _allowDeposit,
            depositPercentController: _depositPercent,
            balanceDueDaysController: _balanceDueDays,
            basePrice: num.tryParse(_price.text.trim()),
            enabled: !_readOnly,
            onAllowDepositChanged: (value) => setState(() {
              _allowDeposit = value;
              if (value) {
                if (_depositPercent.text.trim().isEmpty) {
                  _depositPercent.text = '30';
                }
                if (_balanceDueDays.text.trim().isEmpty) {
                  _balanceDueDays.text = '7';
                }
              }
            }),
            onSelectPercentPreset: (percent) =>
                setState(() => _depositPercent.text = '$percent'),
            onSelectBalanceDaysPreset: (days) =>
                setState(() => _balanceDueDays.text = '$days'),
          ),
      ],
    ),
  );

  Widget _itineraryStep() {
    final c = context.tmColors;
    return BlocBuilder<CreateTourPackageCubit, CreateTourPackageState>(
      builder: (context, cubitState) {
        final day = _selectedItineraryDay;
        final dayStops = _stops
            .asMap()
            .entries
            .where((entry) => entry.value.dayNo == day)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Chọn các địa điểm đang hoạt động từ danh mục TripMate rồi điều chỉnh từng chặng.',
              style: TextStyle(
                fontSize: 13,
                color: c.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<TourTransportMode?>(
              initialValue: _transportMode,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Phương tiện di chuyển chính của tour',
              ),
              items: [
                const DropdownMenuItem<TourTransportMode?>(
                  value: null,
                  child: Text('Chưa chọn phương tiện'),
                ),
                for (final mode in TourTransportMode.values)
                  DropdownMenuItem<TourTransportMode?>(
                    value: mode,
                    child: Text(mode.label),
                  ),
              ],
              onChanged: _readOnly
                  ? null
                  : (value) {
                      setState(() => _transportMode = value);
                      _scheduleWarningsEvaluation();
                    },
            ),
            if (!_readOnly)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tự căn giờ các điểm sau'),
                subtitle: const Text(
                  'Áp dụng trong cùng ngày khi đã có thời gian di chuyển.',
                ),
                value: _autoAlignStops,
                onChanged: (value) => setState(() => _autoAlignStops = value),
              ),
            if (cubitState.warningsChecking) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.brandTeal,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Đang kiểm tra thời gian di chuyển giữa các điểm dừng...',
                      style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ],
            if (cubitState.warningsFailure != null ||
                cubitState.effectiveWarnings.any(
                  (warning) => warning.canRetry,
                )) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.errorContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(TripMateRadius.md),
                  border: Border.all(color: c.error),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Chưa thể kiểm tra thời gian di chuyển. Bản nháp vẫn có thể lưu.',
                        style: TextStyle(fontSize: 12.5, color: c.textPrimary),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          _scheduleWarningsEvaluation(immediate: true),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<int>(
              key: ValueKey(('itinerary-day', day)),
              initialValue: day,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ngày lịch trình'),
              items: [
                for (var number = 1; number <= _itineraryDayCount; number++)
                  DropdownMenuItem(value: number, child: Text('Ngày $number')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _itineraryDay = value);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            if (dayStops.isEmpty)
              const Text('Ngày này chưa có điểm tham quan.'),
            for (final (index, entry) in dayStops.indexed)
              Builder(
                builder: (_) {
                  final seqNo = index + 1;
                  final stopWarnings = cubitState.effectiveWarnings
                      .where(
                        (w) =>
                            w.dayNo == entry.value.dayNo &&
                            w.sequenceNo == seqNo,
                      )
                      .toList(growable: false);
                  final timeText = entry.value.plannedTime == null
                      ? ''
                      : ' · ${entry.value.plannedTime!.length >= 5 ? entry.value.plannedTime!.substring(0, 5) : entry.value.plannedTime}';
                  final modeText = entry.value.transportModeToNext == null
                      ? ''
                      : ' · ${entry.value.transportModeToNext!.label}';
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: AppCard(
                          padding: EdgeInsets.zero,
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              TripMateRadius.lg,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: c.tealSoftContainer,
                                    foregroundColor: c.brandTeal,
                                    child: Text(
                                      '$seqNo',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    entry.value.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Ngày ${entry.value.dayNo}$timeText · ${entry.value.stayMinutes} phút$modeText${entry.value.isOpenNow ? ' · Đang mở cửa' : ''}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                  onTap: () => _editStop(entry.key),
                                ),
                                if (!_readOnly)
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    children: [
                                      if (index > 0)
                                        IconButton(
                                          icon: const Icon(
                                            Icons.arrow_upward,
                                            size: 18,
                                          ),
                                          tooltip: 'Di chuyển lên',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => _moveStop(
                                            entry.key,
                                            dayStops[index - 1].key - entry.key,
                                          ),
                                        ),
                                      if (index < dayStops.length - 1)
                                        IconButton(
                                          icon: const Icon(
                                            Icons.arrow_downward,
                                            size: 18,
                                          ),
                                          tooltip: 'Di chuyển xuống',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => _moveStop(
                                            entry.key,
                                            dayStops[index + 1].key - entry.key,
                                          ),
                                        ),
                                      IconButton(
                                        icon: Icon(
                                          Icons.delete_outline,
                                          color: c.error,
                                        ),
                                        tooltip: 'Xóa điểm dừng',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () {
                                          setState(
                                            () => _stops.removeAt(entry.key),
                                          );
                                          _scheduleWarningsEvaluation();
                                        },
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (stopWarnings.isNotEmpty)
                        TourLegWarningInlineCard(
                          warnings: stopWarnings,
                          poiNames: cubitState.poiNames,
                        ),
                      if (index + 1 < dayStops.length)
                        _legTravelConnector(
                          fromStop: entry.value,
                          toIndex: dayStops[index + 1].key,
                          toStop: dayStops[index + 1].value,
                          leg: cubitState.effectiveLegs
                              .where(
                                (item) =>
                                    item.dayNo == entry.value.dayNo &&
                                    item.fromSequenceNo == seqNo &&
                                    item.toSequenceNo == seqNo + 1,
                              )
                              .firstOrNull,
                        ),
                    ],
                  );
                },
              ),
            if (!_readOnly)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _choosePoi,
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Thêm điểm tham quan'),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _legTravelConnector({
    required _TourStop fromStop,
    required int toIndex,
    required _TourStop toStop,
    required TourItineraryLeg? leg,
  }) {
    if (leg == null || leg.travelMinutes == null) {
      return const SizedBox.shrink();
    }
    final c = context.tmColors;
    final travelMinutes = leg.travelMinutes!;
    final modeText = leg.transportMode == null
        ? ''
        : ' (${leg.transportMode!.label})';
    String gapText = '';
    if (leg.availableMinutes != null && leg.availableMinutes! < travelMinutes) {
      gapText = ' · Thiếu ${travelMinutes - leg.availableMinutes!} phút';
    } else if (leg.idleMinutes != null && leg.idleMinutes! > 0) {
      gapText = ' · Dư ${leg.idleMinutes!} phút';
    }
    String? suggestionLabel;
    String? suggestedTime;
    final fromMinutes = _parseTimeMinutes(fromStop.plannedTime);
    final toMinutes = _parseTimeMinutes(toStop.plannedTime);
    if (!_readOnly && fromMinutes != null && toMinutes != null) {
      final targetMinutes = fromMinutes + fromStop.stayMinutes + travelMinutes;
      if (targetMinutes >= 0 &&
          targetMinutes < 24 * 60 &&
          targetMinutes != toMinutes) {
        final formatted = _formatTimeMinutes(targetMinutes);
        suggestedTime = formatted;
        suggestionLabel = toMinutes < targetMinutes
            ? 'Dời điểm sau sang $formatted'
            : 'Kéo điểm sau lên $formatted';
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs, left: 16),
      child: Row(
        children: [
          Icon(Icons.directions_outlined, size: 15, color: c.brandTeal),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Di chuyển ~$travelMinutes phút$modeText$gapText',
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
          ),
          if (suggestionLabel != null && suggestedTime != null)
            TextButton(
              key: Key('leg-sync-$toIndex'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                setState(
                  () => _stops[toIndex] = toStop.copyWith(
                    plannedTime: suggestedTime,
                  ),
                );
                _scheduleWarningsEvaluation();
              },
              child: Text(
                suggestionLabel,
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  static int? _parseTimeMinutes(String? value) {
    if (value == null) return null;
    final parts = value.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h >= 24 || m < 0 || m >= 60) {
      return null;
    }
    return h * 60 + m;
  }

  static String _formatTimeMinutes(int totalMinutes) {
    final h = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final m = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _departureStatusLabel(String? status) => switch (status) {
    'Cancelled' => ' · Đã hủy',
    'InProgress' => ' · Đang chạy',
    'Completed' => ' · Đã hoàn thành',
    _ => '',
  };

  Widget _scheduleStep(TourPackageDetail? activeDetail) {
    final c = context.tmColors;
    final canEmergencyCancel =
        activeDetail != null &&
        activeDetail.isLivePublished &&
        !_hasPendingChange;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Thêm tất cả lịch khởi hành bạn dự định mở bán. Sức chứa được quản lý theo từng đợt khởi hành.',
          style: TextStyle(fontSize: 13, color: c.textSecondary, height: 1.4),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final entry in _departures.asMap().entries)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(TripMateRadius.lg),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.tealSoftContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.event_outlined,
                      size: 18,
                      color: c.brandTeal,
                    ),
                  ),
                  title: Text(
                    _departureDates(context, entry.value),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${entry.value.capacity} chỗ · Người lớn ${entry.value.adultPrice ?? _price.text} VND${entry.value.meetingPoint.trim().isEmpty ? '' : ' · ${entry.value.meetingPoint}'}${_departureStatusLabel(entry.value.status)}',
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                  ),
                  onTap: _lockedDeparture(entry.value)
                      ? null
                      : () => _editDeparture(entry.key),
                  trailing:
                      canEmergencyCancel &&
                          entry.value.scheduleId != null &&
                          entry.value.status == 'Scheduled'
                      ? TextButton(
                          key: Key(
                            'tour-schedule-cancel-${entry.value.scheduleId}',
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: c.error,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () async {
                            final cubit = context
                                .read<CreateTourPackageCubit>();
                            await context.push(
                              AppRoutes.operatorEmergencyDecisionPath(
                                tourId: activeDetail.id,
                                scheduleId: entry.value.scheduleId!,
                              ),
                            );
                            if (mounted) {
                              await cubit.loadDetail(activeDetail.id);
                              final refreshed = cubit.state.detail;
                              if (mounted && refreshed != null) {
                                setState(() {
                                  _departures
                                    ..clear()
                                    ..addAll(
                                      refreshed.departures.map(
                                        (dep) => _Departure(
                                          scheduleId: dep.id,
                                          start: dep.startAtUtc.toLocal(),
                                          end: dep.endAtUtc.toLocal(),
                                          status: dep.status,
                                          capacity: dep.totalCapacity,
                                          minimumCapacity: dep.minimumCapacity,
                                          adultPrice: dep.adultPrice,
                                          childPrice: dep.childPrice,
                                          infantPrice: dep.infantPrice,
                                          meetingPoint: dep.meetingPoint ?? '',
                                          registrationDeadline: dep
                                              .registrationDeadlineAtUtc
                                              ?.toLocal(),
                                          meetingLatitude: dep.meetingLatitude,
                                          meetingLongitude:
                                              dep.meetingLongitude,
                                        ),
                                      ),
                                    );
                                });
                              }
                            }
                          },
                          child: const Text('Hủy chuyến'),
                        )
                      : _readOnly ||
                            _lockedDeparture(entry.value) ||
                            _departures.length == 1
                      ? null
                      : IconButton(
                          icon: Icon(Icons.delete_outline, color: c.error),
                          tooltip: 'Xóa lịch khởi hành',
                          onPressed: () {
                            setState(() => _departures.removeAt(entry.key));
                            _scheduleWarningsEvaluation();
                          },
                        ),
                ),
              ),
            ),
          ),
        if (!_readOnly)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () {
                final now = DateTime.now();
                final last = _departures.lastOrNull?.start;
                final start = last != null && last.isAfter(now)
                    ? last.add(const Duration(days: 7))
                    : now.add(const Duration(days: 1));
                setState(
                  () => _departures.add(
                    _Departure(start: start, end: _endForNewDeparture(start)),
                  ),
                );
                _scheduleWarningsEvaluation();
              },
              icon: const Icon(Icons.add),
              label: const Text('Thêm lịch khởi hành'),
            ),
          ),
      ],
    );
  }

  Widget _reviewStep_(CreateTourPackageState state) {
    final detail = state.detail;
    final options = state.options;
    final destinationNames = [
      for (final id in _destinationIds)
        options?.destinations
                .where((destination) => destination.id == id)
                .map((destination) => destination.name)
                .firstOrNull ??
            'Điểm đến #$id',
    ];
    final policyName = options?.policies
        .where((policy) => policy.id == _policyId)
        .map((policy) => policy.name)
        .firstOrNull;
    final cover = state.media.where((item) => item.isPrimary).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TourPreviewCard(
          title: _title.text.trim().isEmpty ? 'Tour chưa đặt tên' : _title.text,
          coverUrl: cover?.url,
          destinations: destinationNames,
          durationDays: _positiveInt(_duration.text),
          basePrice: num.tryParse(_price.text.trim()),
          highlights: _highlights.text,
          inclusions: _inclusions.text,
          exclusions: _exclusions.text,
          travellerRequirements: _requirements.text,
          policyName: policyName,
          allowDeposit: _allowDeposit,
          depositPercent: num.tryParse(_depositPercent.text.trim()),
          balanceDueDaysBeforeDeparture: int.tryParse(
            _balanceDueDays.text.trim(),
          ),
          days: _previewDays(),
          departures: [
            for (final departure in _departures)
              '${_departureDates(context, departure)} · ${departure.capacity} chỗ · Người lớn ${departure.adultPrice ?? _price.text} VND',
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if ((detail != null ||
                state.effectiveWarnings.isNotEmpty ||
                state.warningsChecking ||
                state.warningsFailure != null) &&
            !_readOnly &&
            !_hasPendingChange) ...[
          TourReadinessSection(
            key: _readinessTarget,
            blockers: detail?.reviewBlockers ?? const [],
            warnings: state.effectiveWarnings,
            poiNames: state.poiNames,
            warningsChecking: state.warningsChecking,
            warningsFailure: state.warningsFailure,
            onRetryWarnings: () => _scheduleWarningsEvaluation(immediate: true),
            onJumpToItinerary: () => setState(() => _step = 1),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (detail != null && !_hasPendingChange) ...[
          TourVersionHistorySection(
            currentDetail: detail,
            statusLabelBuilder: effectiveTourStatusLabel,
            onOpenVersion: (tourId) =>
                context.push(AppRoutes.editTourPackagePath(tourId)),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (detail?.submissionNote != null)
          Text('Ghi chú gửi duyệt: ${detail!.submissionNote}'),
        if (detail?.submittedAtUtc != null)
          Text(
            'Thời điểm gửi duyệt: ${formatCalendarDateTime(detail!.submittedAtUtc!.toUtc())} (UTC)',
          ),
        Text(
          _hasPendingChange
              ? 'Các chỉnh sửa chỉ xuất hiện trên gói tour sau khi nhân viên phê duyệt.'
              : state.detail?.status == TourPackageStatus.pending
              ? 'Tour đang chờ duyệt sẽ chưa hiển thị công khai và chưa nhận đặt chỗ cho đến khi được nhân viên phê duyệt và đăng bán.'
              : _isEditing
              ? 'Mức độ sẵn sàng và các cảnh báo phản ánh phiên bản đã lưu gần nhất.'
              : 'Ảnh đã chọn sẽ được tải lên khi lưu bản nháp. Sau đó bạn có thể gửi phê duyệt.',
        ),
      ],
    );
  }

  Map<int, List<String>> _previewDays() {
    final days = <int, List<String>>{};
    for (final stop in _stops) {
      days.putIfAbsent(stop.dayNo, () => []).add(stop.name);
    }
    return Map.fromEntries(
      days.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  bool _usesOptionalDeparturePrice(_Departure departure) =>
      _hasPendingChange && departure.scheduleId != null;

  bool _lockedDeparture(_Departure departure) =>
      _usesOptionalDeparturePrice(departure) &&
      !departure.start.isAfter(DateTime.now());
}

final class _TourStop {
  const _TourStop({
    required this.poiId,
    required this.name,
    this.dayNo = 1,
    this.stayMinutes = 60,
    this.isOpenNow = false,
    this.plannedTime,
    this.transportModeToNext,
    this.notes,
  });
  final int poiId;
  final String name;
  final int dayNo;
  final int stayMinutes;
  final bool isOpenNow;
  final String? plannedTime;
  final TourTransportMode? transportModeToNext;
  final String? notes;
  _TourStop copyWith({
    int? dayNo,
    int? stayMinutes,
    String? plannedTime,
    TourTransportMode? transportModeToNext,
    bool clearTransportModeToNext = false,
  }) => _TourStop(
    poiId: poiId,
    name: name,
    dayNo: dayNo ?? this.dayNo,
    stayMinutes: stayMinutes ?? this.stayMinutes,
    isOpenNow: isOpenNow,
    plannedTime: plannedTime ?? this.plannedTime,
    transportModeToNext: clearTransportModeToNext
        ? null
        : (transportModeToNext ?? this.transportModeToNext),
    notes: notes,
  );
}

final class _Departure {
  const _Departure({
    required this.start,
    required this.end,
    this.status = 'Scheduled',
    this.capacity = 20,
    this.minimumCapacity = 1,
    this.adultPrice,
    this.childPrice,
    this.infantPrice,
    this.meetingPoint = '',
    this.registrationDeadline,
    this.meetingLatitude,
    this.meetingLongitude,
    this.scheduleId,
  });
  final DateTime start;
  final DateTime end;
  final String? status;
  final int capacity;
  final int minimumCapacity;
  final num? adultPrice;
  final num? childPrice;
  final num? infantPrice;
  final String meetingPoint;
  final DateTime? registrationDeadline;
  final double? meetingLatitude;
  final double? meetingLongitude;
  final int? scheduleId;
}

final class _PoiPickerSheet extends StatefulWidget {
  const _PoiPickerSheet();
  @override
  State<_PoiPickerSheet> createState() => _PoiPickerSheetState();
}

final class _PoiPickerSheetState extends State<_PoiPickerSheet> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(TripMateRadius.xl),
        ),
      ),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.borderStrong,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: 'Tìm điểm tham quan',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search),
                      onPressed: () => context
                          .read<PoiListCubit>()
                          .submitSearch(_search.text),
                    ),
                  ),
                  onSubmitted: context.read<PoiListCubit>().submitSearch,
                ),
              ),
              Expanded(
                child: BlocBuilder<PoiListCubit, PoiListState>(
                  builder: (_, state) {
                    if (state.status == PoiListStatus.loading) {
                      return Center(
                        child: CircularProgressIndicator(color: c.brandTeal),
                      );
                    }
                    if (state.status == PoiListStatus.failure) {
                      return Center(
                        child: Text(
                          state.failure?.message ??
                              'Không thể tải danh sách địa điểm.',
                        ),
                      );
                    }
                    if (state.items.isEmpty) {
                      return const Center(
                        child: Text(
                          'Không tìm thấy điểm tham quan đang hoạt động nào.',
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: state.items.length,
                      itemBuilder: (_, index) {
                        final poi = state.items[index];
                        return ListTile(
                          title: Text(poi.name),
                          subtitle: Text(
                            '${poi.categoryName}${poi.isOpenNow ? ' · Đang mở cửa' : ''}',
                          ),
                          trailing: Icon(
                            Icons.add_circle_outline,
                            color: c.brandTeal,
                          ),
                          onTap: () => Navigator.pop(context, poi),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
