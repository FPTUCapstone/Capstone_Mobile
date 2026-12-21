import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_operations.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_operations_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';

const _labels = {
  'request': 'Đề nghị giao xe',
  'withdraw': 'Rút đề nghị giao xe',
  'unserved': 'Báo chưa được giao xe',
  'receive': 'Tôi đã nhận xe',
  'dispute': 'Phản đối biên bản',
  'agree': 'Đồng ý quyết toán',
  'paid': 'Tôi đã trả phần còn lại',
  'received': 'Tôi đã nhận lại cọc',
  'contest': 'Phản đối báo vắng',
  'complain': 'Khiếu nại chất lượng',
};
const _history = {
  'seat': 'Đã xếp bàn',
  'bill': 'Lập hóa đơn',
  'request': 'Đề nghị giao xe',
  'withdraw': 'Rút đề nghị',
  'unserved': 'Báo chưa được phục vụ',
  'receive': 'Xác nhận nhận xe',
  'dispute': 'Phản đối biên bản',
  'agree': 'Đồng ý quyết toán',
  'paid': 'Báo đã thanh toán',
  'received': 'Xác nhận nhận lại cọc',
  'contest': 'Phản đối báo vắng',
  'complain': 'Khiếu nại chất lượng',
  'start': 'Bàn giao xe',
  'finish': 'Ghi nhận trả xe',
  'repay': 'Báo đã hoàn cọc',
  'deliver': 'Đồng ý giao xe',
  'decline': 'Từ chối giao xe',
  'assess': 'Điều chỉnh quyết toán',
  'collect': 'Xác nhận thu tiền',
  'retry': 'Yêu cầu thực hiện lại',
  'verify': 'Xác minh',
  'noshow': 'Báo khách vắng',
  'resolve': 'Xử lý khiếu nại',
  'uphold': 'Giữ kết quả báo vắng',
  'overturn': 'Hủy kết quả báo vắng',
  'unpaid': 'Báo chưa nhận tiền',
  'collected': 'Xác minh đã thu',
  'escalate': 'Chuyển nhân viên hỗ trợ',
};

String _label(ServiceRecord r, String action, {bool history = false}) {
  if (r.hotel) {
    if (history && action == 'start') return 'Bàn giao phòng';
    if (history && action == 'finish') return 'Ghi nhận trả phòng';
    if (action == 'receive') {
      return history ? 'Xác nhận nhận phòng' : 'Tôi đã nhận phòng';
    }
    if (action == 'unserved') return 'Báo chưa được nhận phòng';
  }
  if (r.restaurant) {
    if (action == 'agree') return 'Đồng ý hóa đơn';
    if (action == 'unserved') return 'Báo chưa được xếp bàn';
  }
  return (history ? _history : _labels)[action] ?? 'Cập nhật biên bản';
}

String _status(ServiceRecord r) {
  if (r.issue != null) return 'Đang chờ nhân viên xử lý';
  return switch (r.stage) {
    'Ready' when r.restaurant => 'Chờ xếp bàn',
    'Seated' => 'Đã xếp bàn, chờ hóa đơn',
    'Bill' => 'Kiểm tra hóa đơn nhà hàng',
    'Ready' when r.hotel => 'Chờ nhận phòng',
    'Receipt' when r.hotel => 'Kiểm tra phòng và số tiền đã nộp',
    'Active' when r.hotel => 'Đang lưu trú',
    'Condition' when r.hotel => 'Kiểm tra quyết toán trả phòng',
    'Overturned' => 'Đã hủy kết quả báo vắng',
    'Ready' => 'Chờ giao xe',
    'Delivery' => 'Chờ duyệt đề nghị giao xe',
    'Receipt' => 'Kiểm tra xe và tiền cọc trước khi nhận',
    'Active' => 'Đang thuê xe',
    'Condition' => 'Kiểm tra quyết toán trả xe',
    'Payment' =>
      r.reported
          ? 'Chờ đối tác xác nhận đã thu tiền'
          : 'Còn khoản phải thanh toán',
    'Repay' => 'Chờ đối tác hoàn cọc',
    'Refund' => 'Kiểm tra tiền cọc đã nhận lại',
    'NoShow' => 'Đối tác đã báo khách vắng',
    'Closed' => 'Đã hoàn tất',
    'Correct' => 'Chờ đối tác sửa biên bản',
    'Resolved' => 'Đã xử lý khiếu nại',
    _ => 'Đang cập nhật trạng thái',
  };
}

class ServiceOperationsPage extends StatefulWidget {
  const ServiceOperationsPage({super.key});
  @override
  State<ServiceOperationsPage> createState() => _ServiceOperationsPageState();
}

class _ServiceOperationsPageState extends State<ServiceOperationsPage>
    with WidgetsBindingObserver {
  ServiceOperationsCubit get cubit => context.read<ServiceOperationsCubit>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(cubit.load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(cubit.load());
  }

  Future<void> _confirm(ServiceRecord r, String action) async {
    final needsNote = needsExplanation(action);
    var text = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(_label(r, action)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SR-${r.id} · ${r.name}'),
              const SizedBox(height: 12),
              Text(switch (action) {
                'received' =>
                  'Chỉ xác nhận khi bạn đã nhận lại ${formatServiceVnd(r.refundable)}.',
                'receive' when r.hotel =>
                  'Đối tác ghi nhận đã thu tiền phòng ${formatServiceVnd(r.collected)} và cọc ${formatServiceVnd(r.security)}. Chỉ xác nhận sau khi kiểm tra phòng và các khoản đã nộp.',
                'receive' =>
                  'Đối tác ghi nhận đã thu tiền thuê ${formatServiceVnd(r.collected)} và cọc ${formatServiceVnd(r.security)}. Chỉ xác nhận sau khi kiểm tra xe, giấy tờ và các khoản đã nộp.',
                'agree' when r.restaurant =>
                  'Hóa đơn ${formatServiceVnd(r.bill)}. Tiền trả trước được tính vào đơn ${formatServiceVnd(r.netPrepaid)}. ${r.excessPrepaid > 0 ? "Nhà hàng phải hoàn thêm ${formatServiceVnd(r.excessPrepaid)}." : "Bạn cần trả thêm ${formatServiceVnd(r.estimatedDue)}."}',
                'agree' =>
                  'Trừ vào cọc ${formatServiceVnd(r.deduction)}. Cọc còn lại ${formatServiceVnd(r.refundable)}. Dự kiến bạn cần trả thêm ${formatServiceVnd(r.estimatedDue)}.',
                'paid' =>
                  'Bạn đã thanh toán ${formatServiceVnd(r.due)} tại chỗ? Đối tác sẽ xác nhận khoản thu.',
                'request' =>
                  'Ghi rõ nơi và giờ muốn nhận xe. Đề nghị cần được đối tác đồng ý.',
                'withdraw' => 'Bạn muốn rút đề nghị giao xe cho đơn này?',
                _ => 'Mô tả sự việc để nhân viên có thể xác minh.',
              }),
              if (needsNote)
                TextField(
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 600,
                  decoration: InputDecoration(
                    labelText: action == 'paid'
                        ? 'Thông tin thanh toán'
                        : 'Nội dung',
                    helperText: 'Từ 5 đến 600 ký tự',
                  ),
                  onChanged: (value) => update(() => text = value.trim()),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              onPressed: needsNote && (text.length < 5 || text.length > 600)
                  ? null
                  : () => Navigator.pop(dialog, true),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ok != true) return;
    if (cubit.state.busy || cubit.state.record?.version != r.version) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng kiểm tra lại biên bản mới nhất.'),
        ),
      );
      return;
    }
    await cubit.submit(r.version, action, text);
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ServiceOperationsCubit, OperationsState>(
    builder: (context, state) {
      final r = state.record;
      return Scaffold(
        appBar: AppCoastalAppBar(
          title: switch (r?.category) {
            'Hotel' => 'Biên bản lưu trú',
            'Restaurant' => 'Biên bản đặt bàn',
            'Vehicle' => 'Biên bản thuê xe',
            _ => 'Biên bản dịch vụ',
          },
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
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (state.busy) const LinearProgressIndicator(),
                if (state.message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      state.message!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (r == null && !state.busy) ...[
                  if (state.message == null)
                    const Text(
                      'Đơn này chưa có biên bản. Bạn vẫn có thể xem thông tin trong danh sách yêu cầu.',
                    ),
                  OutlinedButton(
                    onPressed: cubit.load,
                    child: const Text('Tải lại biên bản'),
                  ),
                ],
                if (r != null) ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _status(r),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                        ),
                        if (r.hotel && r.guests != null)
                          Text('${r.guests} khách lưu trú'),
                        if (r.startsAt != null)
                          Text(
                            '${r.hotel
                                ? "Nhận phòng"
                                : r.restaurant
                                ? "Đặt bàn"
                                : "Nhận xe"} lúc ${TripFormatters.formatVietnamDateTime(r.startsAt!)}',
                          ),
                        if (r.restaurant &&
                            r.stage == 'Ready' &&
                            r.holdMinutes != null)
                          Text(
                            'Nhà hàng giữ bàn ${r.holdMinutes} phút sau giờ hẹn.',
                          ),
                        if (!r.restaurant && r.endsAt != null)
                          Text(
                            'Hẹn trả lúc ${TripFormatters.formatVietnamDateTime(r.endsAt!)}',
                          ),
                        if (!r.restaurant && r.policy != null) _LateTerms(r),
                        if (r.stage == 'Bill')
                          const Text(
                            'Kiểm tra từng món và khoản trả trước. Nhà hàng sẽ hoàn phần trả thừa sau khi chốt hóa đơn.',
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Amounts(r),
                  for (final action in r.actions.where(r.allows))
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton(
                        onPressed: state.busy
                            ? null
                            : () => _confirm(r, action),
                        child: Text(
                          _label(r, action),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  if (r.entries.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      'Lịch sử xử lý',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final e in r.entries.reversed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_label(r, e.action, history: true)),
                        subtitle: Text(
                          [
                            '${switch (e.role) {
                              'provider' => 'Đối tác',
                              'traveler' => 'Khách',
                              'admin' => 'Nhân viên',
                              _ => 'Hệ thống',
                            }} · ${TripFormatters.formatVietnamDateTime(e.at)}',
                            if (e.note.isNotEmpty) e.note,
                            if (e.amount != 0) formatServiceVnd(e.amount),
                          ].join('\n'),
                        ),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _LateTerms extends StatelessWidget {
  const _LateTerms(this.r);
  final ServiceRecord r;
  @override
  Widget build(BuildContext context) {
    final policy = r.policy!;
    final unit = r.hotel ? 'phòng' : 'xe';
    final cap = policy.cap;
    return Text(
      'Trả trễ được miễn ${policy.graceMinutes} phút, sau đó tính ${formatServiceVnd(policy.perHour)} cho mỗi giờ bắt đầu trên mỗi $unit${cap != null && cap > 0 ? ", tối đa ${formatServiceVnd(cap)} mỗi $unit" : ""}. Phí được chốt khi lập biên bản trả.',
    );
  }
}

class _Amounts extends StatelessWidget {
  const _Amounts(this.r);
  final ServiceRecord r;
  @override
  Widget build(BuildContext context) {
    final rows = <(String, num)>[
      (
        r.restaurant
            ? 'Giá dự kiến'
            : r.hotel
            ? 'Giá phòng'
            : 'Giá thuê',
        r.total,
      ),
      if (r.paid > 0) ('Đã trả trực tuyến', r.paid),
      if (r.pendingRefund > 0)
        ('Đối tác còn phải hoàn tiền đặt', r.pendingRefund),
      if (r.refundSettled > 0) ('Đã hoàn tiền đặt', r.refundSettled),
      if ({'Ready', 'Delivery'}.contains(r.stage))
        (
          r.restaurant
              ? 'Dự kiến trả tại nhà hàng'
              : r.hotel
              ? 'Tiền phòng tại nơi nhận'
              : 'Tiền thuê tại nơi nhận',
          r.balance,
        ),
      if (r.collected > 0)
        (
          r.restaurant
              ? 'Đã thu tại nhà hàng'
              : 'Đã thu tại chỗ (chưa gồm cọc)',
          r.collected,
        ),
      if (r.added > 0) ('Chi phí thay đổi đã duyệt', r.added),
      for (final line in r.lines)
        ('${line.name} × ${line.quantity}', line.total),
      if (r.restaurant &&
          const {'Bill', 'Payment', 'Closed', 'Resolved'}.contains(r.stage))
        ('Tổng hóa đơn', r.bill),
      if (!r.restaurant && r.bill > 0) ('Tổng phụ thu khi trả', r.bill),
      if ((r.preview > 0 || r.policy != null) && r.stage == 'Active')
        ('Phí trễ dự kiến nếu trả ngay', r.preview),
      if (r.lateFee > 0)
        ('Phí trả trễ đã tính trong bảng kê trước điều chỉnh', r.lateFee),
      if (r.stage == 'Condition' || r.stage == 'Bill')
        ('Dự kiến cần trả thêm', r.estimatedDue),
      if (r.stage == 'Bill' && r.excessPrepaid > 0)
        ('Dự kiến hoàn thêm', r.excessPrepaid),
      if (r.due > 0)
        (r.reported ? 'Chờ xác nhận khoản đã trả' : 'Còn phải trả', r.due),
      if (r.outstanding > 0) ('Chưa thu được', r.outstanding),
      if (!r.restaurant) ('Cọc bảo đảm', r.security),
      if (r.deduction > 0) ('Khấu trừ vào cọc', r.deduction),
      if (r.security > 0 &&
          {
            'Condition',
            'Payment',
            'Repay',
            'Refund',
            'Closed',
            'Resolved',
          }.contains(r.stage))
        (
          r.entries.any((e) => e.action == 'received')
              ? 'Đã nhận lại cọc'
              : 'Cọc sau khấu trừ',
          r.refundable,
        ),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(label),
                  Text(
                    formatServiceVnd(value),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
