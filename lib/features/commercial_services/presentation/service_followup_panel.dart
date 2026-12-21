import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_followup_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';

String _comparison(SuggestedSlot s) {
  final time = TripFormatters.formatVietnamDateTime;
  final duration = s.end?.difference(s.start);
  final quote = s.quote;
  final difference = quote == null ? null : quote - s.original;
  return [
    'Giờ cũ: ${time(s.start)} · ${formatServiceVnd(s.original)}',
    'Giờ mới: ${time(s.proposed)}${duration == null ? '' : ' → ${time(s.proposed.add(duration))}'}',
    if (quote != null && difference != null)
      'Giá mới: ${formatServiceVnd(quote)} (${difference >= 0 ? '+' : '−'}${formatServiceVnd(difference.abs())})'
    else
      'Chưa có giá mới. Vui lòng tải lại đơn.',
    if (s.until != null) 'Trả lời trước ${time(s.until!)}',
  ].join('\n');
}

class ServiceFollowupPanel extends StatelessWidget {
  const ServiceFollowupPanel({super.key, required this.onChanged});
  final ValueChanged<int?> onChanged;
  Future<void> _confirm(BuildContext context, FollowupAction action) async {
    final cubit = context.read<ServiceFollowupCubit>();
    final data = cubit.data;
    final question = switch (action) {
      FollowupAction.accept =>
        '${_comparison(data.slot!)}\n\nĐồng ý sẽ tạo đơn mới. Hãy kiểm tra hạn thanh toán trên đơn mới.',
      FollowupAction.decline =>
        '${_comparison(data.slot!)}\n\nBạn muốn từ chối giờ này?',
      FollowupAction.received =>
        'Bạn đã kiểm tra tài khoản và nhận đủ ${formatServiceVnd(data.refund!.reported)} trong lần chuyển này?',
      FollowupAction.dispute =>
        'Bạn chưa nhận đủ tiền và muốn yêu cầu nhân viên đối soát?',
    };
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Đơn SR-${data.id}'),
        scrollable: true,
        content: Text(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (yes != true ||
        !context.mounted ||
        !identical(context.read<ServiceFollowupCubit>(), cubit) ||
        cubit.state.busy ||
        cubit.state.finished) {
      return;
    }
    await cubit.submit(action);
    if (!context.mounted ||
        !cubit.state.finished ||
        !identical(context.read<ServiceFollowupCubit>(), cubit)) {
      return;
    }
    final message =
        cubit.state.failure?.message ??
        switch (action) {
          FollowupAction.accept =>
            'Đã tạo đơn mới SR-${cubit.state.newBookingId}.',
          FollowupAction.decline => 'Đã từ chối giờ đề xuất.',
          FollowupAction.received => 'Đã ghi nhận số tiền bạn nhận.',
          FollowupAction.dispute => 'Đã gửi yêu cầu đối soát.',
        };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    onChanged(cubit.state.newBookingId);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<ServiceFollowupCubit>();
    final data = cubit.data;
    if (data.id != cubit.id) return const SizedBox.shrink();
    final slot = data.slot;
    final r = data.refund;
    final disabled = cubit.state.busy || cubit.state.finished;
    Widget action(FollowupAction type, String label) => OutlinedButton(
      onPressed: disabled ? null : () => _confirm(context, type),
      child: Text(label),
    );
    final title = Theme.of(context).textTheme.titleMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (slot != null) ...[
          Text('Giờ khác do đối tác đề xuất', style: title),
          Text(_comparison(slot)),
          if (data.allows(FollowupAction.accept))
            action(FollowupAction.accept, 'Đồng ý và tạo đơn mới'),
          if (data.allows(FollowupAction.decline))
            action(FollowupAction.decline, 'Từ chối giờ này')
          else
            const Text('Không còn thời hạn phản hồi hợp lệ. Vui lòng tải lại.'),
        ],
        if (r != null) ...[
          Text('Hoàn tiền đặt dịch vụ', style: title),
          if (!r.pending)
            Text('Đã hoàn ${formatServiceVnd(r.total)}')
          else ...[
            Text(
              r.disputed
                  ? 'Đã yêu cầu đối soát'
                  : r.reported > 0
                  ? 'Chờ bạn kiểm tra tài khoản'
                  : 'Chờ đối tác chuyển tiền',
            ),
            Text('Tổng cần hoàn: ${formatServiceVnd(r.total)}'),
            if (r.settled > 0)
              Text('Đã nhận trước đó: ${formatServiceVnd(r.settled)}'),
            if (r.total >= r.settled)
              Text(
                'Còn chờ xác nhận: ${formatServiceVnd(r.total - r.settled)}',
              ),
            if (r.reported > 0)
              Text('Đối tác báo đã chuyển: ${formatServiceVnd(r.reported)}'),
          ],
          if (r.reference?.isNotEmpty == true)
            Text('Mã giao dịch: ${r.reference}'),
          if (data.allows(FollowupAction.received))
            action(
              FollowupAction.received,
              'Đã nhận ${formatServiceVnd(r.reported)}',
            ),
          if (data.allows(FollowupAction.dispute))
            action(FollowupAction.dispute, 'Báo chưa nhận đủ tiền'),
        ],
        if (cubit.state.busy) const LinearProgressIndicator(),
      ],
    );
  }
}
