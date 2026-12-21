import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_cancellation_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:url_launcher/url_launcher.dart';

extension ServiceAmounts on TravelerServiceRequest {
  num get netPaid => math.max(0, amountPaid - refundAmount);
  num get onlineRemaining => math.max(0, amountDueOnline - netPaid);
  num get total => slip?.actualAmount ?? estimatedAmount;
  num get atVenue => math.max(0, total - math.max(amountDueOnline, netPaid));
}

class ServiceConfirmationSlip extends StatelessWidget {
  const ServiceConfirmationSlip({required this.request, super.key});
  final TravelerServiceRequest request;

  @override
  Widget build(BuildContext context) {
    final s = request.slip!;
    final fee = s.lateFee;
    final unit = request.serviceCategory == 'Hotel' ? 'phòng' : 'xe';
    final location = [
      s.location,
      s.address,
    ].whereType<String>().where((e) => e.trim().isNotEmpty).toSet().join(' · ');
    final info = <String, String?>{
      'Đối tác': s.provider,
      'Người đặt': s.contact,
      'Số khách': s.guests?.toString(),
      'Địa điểm': location,
      'Hướng dẫn': s.instructions,
      'Điện thoại': s.phone,
      'Email': s.email,
      'Ghi chú': s.note,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        Text(switch (request.status) {
          'AwaitingPayment' => 'Giữ chỗ chờ thanh toán',
          'Completed' => 'Tổng kết dịch vụ',
          _ => 'Phiếu xác nhận',
        }, style: Theme.of(context).textTheme.titleMedium),
        for (final entry in info.entries)
          if (entry.value?.trim().isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SelectableText('${entry.key}: ${entry.value}'),
            ),
        if (location.isNotEmpty)
          TextButton.icon(
            icon: const Icon(Icons.map_outlined),
            label: const Text('Xem trên bản đồ'),
            onPressed: () async {
              try {
                if (await launchUrl(
                  Uri.https('www.google.com', '/maps/search/', {
                    'api': '1',
                    'query': location,
                  }),
                )) {
                  return;
                }
              } catch (_) {
                /* Keep the address available for copying. */
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Không mở được bản đồ. Bạn có thể sao chép địa chỉ.',
                    ),
                  ),
                );
              }
            },
          ),
        const Divider(),
        Text(
          '${s.actualAmount == null ? 'Tổng dự kiến' : 'Chi phí thực tế'}: ${formatServiceVnd(request.total)}',
        ),
        if (request.netPaid > 0)
          Text(
            'Đã trả trực tuyến cho đơn: ${formatServiceVnd(request.netPaid)}',
          ),
        if (request.status != 'Completed' && request.atVenue > 0)
          Text(
            'Phần thanh toán tại chỗ theo đơn: ${formatServiceVnd(request.atVenue)}',
          ),
        if (s.security > 0)
          Text('Cọc bảo đảm theo đơn: ${formatServiceVnd(s.security)}'),
        if (fee != null && fee.perHour > 0)
          Text(
            'Trả trễ: miễn ${fee.graceMinutes} phút đầu, sau đó ${formatServiceVnd(fee.perHour)}/giờ cho mỗi $unit, làm tròn lên từng giờ${fee.cap == null ? '' : ', tối đa ${formatServiceVnd(fee.cap!)}/$unit'}.',
          ),
        if (request.hasServiceUse)
          const Text(
            'Xem biên bản để kiểm tra khoản đã thu, phụ phí và tiền cọc thực nhận.',
          ),
        const SizedBox(height: 8),
        ServiceCancellationTerms(
          rule: s.cancellationRule,
          providerNote: s.policy,
        ),
        const SizedBox(height: 4),
        Text(
          s.termsSavedAt == null
              ? 'Đơn đặt trước khi TripMate lưu điều kiện theo đơn: địa điểm, hướng dẫn và lưu ý hiển thị theo thông tin hiện tại của đối tác.'
              : 'Điều kiện đã chốt lúc ${_vietnam(s.termsSavedAt!)}. Đối tác sửa dịch vụ sau đó không làm thay đổi đơn này.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// `HH:mm dd/MM/yyyy` in Vietnam time (UTC+7, no daylight saving).
String _vietnam(DateTime instant) {
  final t = instant.toUtc().add(const Duration(hours: 7));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}/${t.year}';
}
