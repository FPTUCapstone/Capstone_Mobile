import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';

String formatStayDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

final class StayAvailabilityBadge extends StatelessWidget {
  const StayAvailabilityBadge({required this.accepting, super.key});

  final bool accepting;

  @override
  Widget build(BuildContext context) => StatusBadge(
    label: accepting ? 'Đang nhận yêu cầu' : 'Chưa mở nhận yêu cầu',
    type: accepting ? StatusBadgeType.success : StatusBadgeType.neutral,
  );
}

final class StayStartingPointButton extends StatelessWidget {
  const StayStartingPointButton({required this.facility, super.key});

  final StayFacility facility;

  @override
  Widget build(BuildContext context) {
    if (facility.startPoint == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      icon: const Icon(Icons.my_location_outlined),
      onPressed: () =>
          context.push(AppRoutes.planFromStay(facility.poiId), extra: facility),
      label: const Text('Dùng làm điểm xuất phát'),
    );
  }
}

final class StayDirectContactNotice extends StatelessWidget {
  const StayDirectContactNotice({super.key});

  @override
  Widget build(BuildContext context) => const AppCard(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 20),
        SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            'Trao đổi với cơ sở về phòng trống, giá và giữ chỗ. '
            'Bạn thanh toán trực tiếp cho cơ sở.',
          ),
        ),
      ],
    ),
  );
}

final class StayInquiryCard extends StatelessWidget {
  const StayInquiryCard({
    required this.inquiry,
    this.onTap,
    this.showDetails = false,
    super.key,
  });

  final StayInquiry inquiry;
  final VoidCallback? onTap;
  final bool showDetails;

  @override
  Widget build(BuildContext context) {
    final (label, type) = switch (inquiry.status) {
      StayInquiryStatus.sent => ('Đã gửi', StatusBadgeType.info),
      StayInquiryStatus.replied => (
        'Cơ sở đã phản hồi',
        StatusBadgeType.success,
      ),
      StayInquiryStatus.declined => ('Đã từ chối', StatusBadgeType.error),
    };
    final reply = inquiry.reply?.trim();
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            inquiry.facilityName,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xxs),
          StatusBadge(label: label, type: type),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${formatStayDate(inquiry.arrival)} – '
            '${formatStayDate(inquiry.departure)} · ${inquiry.guests} khách',
          ),
          if (showDetails) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('Yêu cầu #${inquiry.id}'),
            if (inquiry.contactName case final name? when name.isNotEmpty)
              Text('Người liên hệ: $name'),
            if (inquiry.contact case final contact? when contact.isNotEmpty)
              Text('Email hoặc số điện thoại: $contact'),
            if (inquiry.note case final note? when note.isNotEmpty)
              Text('Ghi chú: $note'),
            if (reply != null && reply.isNotEmpty) ...[
              const Divider(),
              Text(
                inquiry.status == StayInquiryStatus.declined
                    ? 'Lý do từ chối'
                    : 'Phản hồi của cơ sở',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(reply),
            ],
          ],
        ],
      ),
    );
  }
}

final class StayRetry extends StatelessWidget {
  const StayRetry({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      TextButton(onPressed: onRetry, child: const Text('Thử lại')),
    ],
  );
}
