import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_changes.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_changes_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';

String _priceUnit(String unit) => switch (unit) {
  'PerNight' => '/đêm',
  'PerDay' => '/ngày',
  'PerItem' => '/lượt',
  'PerPerson' => '/khách',
  _ => '/$unit',
};

const _actions = {
  'accept': 'Đồng ý thay đổi',
  'reject': 'Từ chối',
  'withdraw': 'Rút đề xuất',
};
const _statuses = {
  'Pending': 'Chờ trả lời',
  'Rejected': 'Bị từ chối',
  'Accepted': 'Đã áp dụng',
  'Withdrawn': 'Đã rút',
  'Expired': 'Đã hết hạn',
};
String _unit(String category) => switch (category) {
  'Hotel' => 'phòng',
  'Vehicle' => 'xe',
  _ => 'khách',
};
String _time(DateTime date) => TripFormatters.formatVietnamDateTime(date);
String _details(ChangeDraft d, String category) =>
    '${_time(d.start)}${d.end == null ? '' : ' → ${_time(d.end!)}'}\n${d.quantity} ${_unit(category)}${d.guests == null ? '' : ' · ${d.guests} khách'}';

List<Widget> _terms(ChangeTerms? terms, int quantity, String category) {
  final policy = terms?.policy;
  final unit = _unit(category);
  return [
    if (terms != null && terms.security > 0)
      Text(
        'Bảo đảm khi nhận $unit ${formatServiceVnd(terms.security * quantity)} (${formatServiceVnd(terms.security)}/$unit). Thu riêng tại chỗ, hoàn phần còn lại sau khi đối chiếu.',
      ),
    if (policy != null)
      Text(
        'Trả trễ được miễn ${policy.grace} phút. Sau đó tính ${formatServiceVnd(policy.perHour)} cho mỗi giờ bắt đầu trên mỗi $unit${policy.cap == null ? '' : ', tối đa ${formatServiceVnd(policy.cap!)} mỗi $unit'}.',
      ),
  ];
}

List<Widget> _summary(ChangeView v, ChangeItem c) {
  final diff = c.amount - c.oldAmount;
  return [
    Text(
      'Trước thay đổi · ${_details(c.previous, v.category)}\n${formatServiceVnd(c.oldAmount)}',
    ),
    const SizedBox(height: 8),
    Text(
      'Đề xuất · ${c.name}\n${_details(c.proposed, v.category)}\n${formatServiceVnd(c.amount)}',
    ),
    Text(
      diff == 0
          ? 'Giữ nguyên giá'
          : '${diff > 0 ? 'Tăng' : 'Giảm'} ${formatServiceVnd(diff.abs())}',
    ),
    if (c.proposed.note.isNotEmpty) Text('Ghi chú · ${c.proposed.note}'),
    if (c.reason?.isNotEmpty == true) Text('Phản hồi · ${c.reason}'),
    if (c.status == 'Pending') ...[
      Text('Trả lời trước ${_time(c.expiresAt)} (giờ Việt Nam)'),
      ..._terms(c.terms, c.proposed.quantity, v.category),
    ],
    if (c.status == 'Accepted' && c.refund > 0)
      Text(
        'Đối tác cần hoàn ${formatServiceVnd(c.refund)} theo quy trình hoàn tiền.',
      ),
    if (c.status == 'Accepted' && c.due > 0)
      Text(
        c.extension
            ? 'Phí gia hạn tại chỗ: ${formatServiceVnd(c.due)}.'
            : 'Còn phải trả tại chỗ khi áp dụng: ${formatServiceVnd(c.due)}.',
      ),
  ];
}

class ServiceChangesPage extends StatefulWidget {
  const ServiceChangesPage({super.key});
  @override
  State<ServiceChangesPage> createState() => _ServiceChangesPageState();
}

class _ServiceChangesPageState extends State<ServiceChangesPage>
    with WidgetsBindingObserver {
  ServiceChangesCubit get cubit => context.read<ServiceChangesCubit>();
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(cubit.load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(cubit.load());
  }

  bool _ready(ChangeView v) {
    if (!mounted) return false;
    if (cubit.state.busy || cubit.state.view?.version != v.version) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đơn đang cập nhật. Hãy kiểm tra lại.')),
      );
      return false;
    }
    if (scroll.hasClients) scroll.jumpTo(0);
    return true;
  }

  Future<void> _edit(ChangeView v) async {
    final draft = await showDialog<ChangeDraft>(
      context: context,
      builder: (_) => _ChangeForm(v),
    );
    if (draft != null && _ready(v)) await cubit.propose(v, draft);
  }

  Future<void> _decide(ChangeView v, ChangeItem c, String action) async {
    var reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text('${_actions[action]} #${c.id}?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ..._summary(v, c),
            if (action == 'accept') ...[
              const Text(
                'Hệ thống kiểm tra lại chỗ trống. Nếu hết chỗ, đơn hiện tại được giữ nguyên.',
              ),
              if (c.amount > c.oldAmount)
                const Text(
                  'Phần tăng thanh toán tại chỗ, không thu trực tuyến.',
                ),
              if (c.amount < c.oldAmount && v.prepaid > c.amount)
                const Text(
                  'Phần đã trả vượt giá mới được hoàn theo chính sách của đơn.',
                ),
            ] else
              TextField(
                maxLength: 600,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Lý do (không bắt buộc)',
                ),
                onChanged: (s) => reason = s,
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (confirmed == true && _ready(v)) {
      await cubit.decide(v, c.id, action, reason);
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ServiceChangesCubit, ChangesState>(
    builder: (context, state) {
      final v = state.view;
      return Scaffold(
        appBar: AppCoastalAppBar(
          title: 'Thay đổi đơn',
          subtitle: 'SR-${cubit.id}',
          actions: [
            IconButton(
              tooltip: 'Tải lại',
              onPressed: state.busy ? null : cubit.load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (state.busy) const LinearProgressIndicator(),
                if (state.message != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(state.message!),
                  ),
                if (v == null && !state.busy)
                  OutlinedButton(
                    onPressed: cubit.load,
                    child: const Text('Thử lại'),
                  ),
                if (v != null) ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          v.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'Lịch hiện tại (giờ Việt Nam)\n${_details(v.current, v.category)}',
                        ),
                        Text(
                          'Tổng giá ${formatServiceVnd(v.total)} · Đã trả trước ${formatServiceVnd(v.prepaid)}',
                        ),
                        if (v.mode == 'any' || v.mode == 'extend')
                          FilledButton(
                            onPressed: state.busy ? null : () => _edit(v),
                            child: Text(
                              v.mode == 'extend'
                                  ? 'Đề nghị gia hạn'
                                  : 'Đề xuất thay đổi',
                            ),
                          )
                        else if (v.changes.isEmpty)
                          const Text('Đơn hiện không thể thay đổi.'),
                      ],
                    ),
                  ),
                  for (final c in v.changes.reversed)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '#${c.id} · ${c.by == 'traveler' ? 'Bạn' : 'Đối tác'} đề xuất · ${_statuses[c.status] ?? c.status}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            ..._summary(v, c),
                            for (final action in c.actions)
                              OutlinedButton(
                                onPressed: state.busy
                                    ? null
                                    : () => _decide(v, c, action),
                                child: Text(_actions[action]!),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _ChangeForm extends StatefulWidget {
  const _ChangeForm(this.view);
  final ChangeView view;
  @override
  State<_ChangeForm> createState() => _ChangeFormState();
}

class _ChangeFormState extends State<_ChangeForm> {
  ChangeView get v => widget.view;
  bool get hotel => v.category == 'Hotel';
  bool get extend => v.mode == 'extend';
  late DateTime start = v.current.start;
  late DateTime? end = v.current.end;
  late int service = v.current.serviceId;
  late int quantity = v.current.quantity;
  late int? guests = extend ? null : v.current.guests;
  String note = '';
  Future<void> _pick(bool ending) async {
    const offset = Duration(hours: 7);
    final vietnam = (ending ? end! : start).toUtc().add(offset);
    final today = DateTime.now().toUtc().add(offset);
    final first = DateTime(today.year, today.month, today.day);
    final date = await showDatePicker(
      context: context,
      initialDate: vietnam.isBefore(first)
          ? first
          : DateTime(vietnam.year, vietnam.month, vietnam.day),
      firstDate: first,
      lastDate: DateTime(9999, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = hotel
        ? TimeOfDay(hour: ending ? 12 : 14, minute: 0)
        : await showTimePicker(
            context: context,
            initialTime: TimeOfDay(hour: vietnam.hour, minute: vietnam.minute),
          );
    if (time == null || !mounted) return;
    final instant = DateTime.utc(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    ).subtract(offset);
    setState(() {
      if (ending) {
        end = instant;
      } else {
        start = instant;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final draft = (
      start: start,
      end: end,
      quantity: quantity,
      serviceId: service,
      guests: guests,
      note: note,
    );
    final error = ServiceChanges.validate(v, draft);
    final option = v.options.where((o) => o.id == service).firstOrNull;
    return AlertDialog(
      scrollable: true,
      title: Text(extend ? 'Gia hạn' : 'Thay đổi đơn'),
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Giờ Việt Nam · Đơn chỉ đổi sau khi đối tác đồng ý. Giá tính theo đơn giá của đơn hoặc bảng giá dịch vụ mới.',
            ),
            if (!extend) ...[
              OutlinedButton(
                onPressed: () => _pick(false),
                child: Text('Bắt đầu · ${_time(start)}'),
              ),
              TextFormField(
                initialValue: '$quantity',
                decoration: InputDecoration(
                  labelText: 'Số ${_unit(v.category)}',
                ),
                keyboardType: TextInputType.number,
                onChanged: (s) =>
                    setState(() => quantity = int.tryParse(s) ?? 0),
              ),
              if (hotel)
                TextFormField(
                  initialValue: guests?.toString() ?? '',
                  decoration: const InputDecoration(
                    labelText: 'Số khách lưu trú',
                    helperText: 'Đổi số khách không đổi số phòng.',
                    helperMaxLines: 2,
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (s) => setState(
                    () => guests = s.isEmpty ? null : int.tryParse(s) ?? 0,
                  ),
                ),
              if (v.options.any((o) => o.id != v.current.serviceId))
                DropdownButtonFormField<int>(
                  initialValue: service,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: hotel ? 'Loại phòng' : 'Dịch vụ',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: v.current.serviceId,
                      child: Text('${v.name} · Đã đặt'),
                    ),
                    for (final o in v.options.where(
                      (o) => o.id != v.current.serviceId,
                    ))
                      DropdownMenuItem(
                        value: o.id,
                        child: Text(
                          '${o.name} · ${formatServiceVnd(o.price)}${_priceUnit(o.unit)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null) setState(() => service = id);
                  },
                ),
              if (option != null && option.id != v.current.serviceId)
                Text(
                  'Đơn giá mới: ${formatServiceVnd(option.price)}${_priceUnit(option.unit)}',
                ),
            ],
            if (end != null)
              OutlinedButton(
                onPressed: () => _pick(true),
                child: Text('Kết thúc · ${_time(end!)}'),
              ),
            if (quantity > 0) ..._terms(option?.terms, quantity, v.category),
            TextField(
              maxLength: 600,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Ghi chú cho đối tác',
              ),
              onChanged: (s) => setState(() => note = s),
            ),
            if (error != null) Text(error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: error == null ? () => Navigator.pop(context, draft) : null,
          child: const Text('Gửi đề xuất'),
        ),
      ],
    );
  }
}
