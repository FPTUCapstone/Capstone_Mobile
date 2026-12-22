import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';
import 'package:trip_mate_mobile/shared/widgets/status_badge.dart';
import 'package:url_launcher/url_launcher.dart';

String formatStayDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

String _stayLocationText(String? address, String? label) {
  final a = address?.trim() ?? '';
  final l = label?.trim() ?? '';
  if (a.isEmpty && l.isEmpty) return '';
  if (l.isEmpty) return a;
  if (a.isEmpty) return l;
  final aLower = a.toLowerCase();
  final lLower = l.toLowerCase();
  if (aLower.contains(lLower)) return a;
  if (lLower.contains(aLower)) return l;
  return '$l · $a';
}

Uri? _stayMapsUri({
  double? latitude,
  double? longitude,
  String? address,
  String? label,
}) {
  if (latitude != null &&
      longitude != null &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      (latitude != 0 || longitude != 0)) {
    return Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '$latitude,$longitude',
    });
  }
  final query = (address?.trim().isNotEmpty == true ? address : label)?.trim();
  if (query == null || query.isEmpty) return null;
  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': query,
  });
}

Future<void> _openStayMap(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication) ||
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
      return;
    }
  } catch (_) {
    // Keep the address visible below for manual lookup.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Không mở được bản đồ. Bạn có thể xem địa chỉ bên trên.'),
      ),
    );
  }
}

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
          if (inquiry.facilityAddress case final address?
              when address.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(address.trim(), style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: AppSpacing.xxs),
          StatusBadge(label: label, type: type),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${formatStayDate(inquiry.arrival)} – '
            '${formatStayDate(inquiry.departure)} · ${inquiry.guests} khách',
          ),
          if (inquiry.offer case final offer?
              when !showDetails && offer.status == StayOfferStatus.open) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Có báo giá ${formatServiceVnd(offer.totalPrice)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
          if (showDetails) ...[
            const SizedBox(height: AppSpacing.xs),
            if (_stayMapsUri(
                  latitude: inquiry.facilityLatitude,
                  longitude: inquiry.facilityLongitude,
                  address: inquiry.facilityAddress,
                )
                case final mapUri?)
              TextButton.icon(
                icon: const Icon(Icons.map_outlined),
                label: const Text('Xem trên bản đồ'),
                onPressed: () => _openStayMap(context, mapUri),
              ),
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

/// The facility's offer and, while it is open, the action that accepts it.
final class StayOfferCard extends StatefulWidget {
  const StayOfferCard({
    required this.offer,
    required this.onAccept,
    required this.onChanged,
    this.facilityAddress,
    this.facilityLatitude,
    this.facilityLongitude,
    super.key,
  });

  final StayOffer offer;
  final String? facilityAddress;
  final double? facilityLatitude;
  final double? facilityLongitude;
  final Future<void> Function() onAccept;

  /// Reloads the inquiry: after accepting, and after a refusal because the
  /// offer may have been replaced or closed meanwhile.
  final Future<void> Function() onChanged;

  @override
  State<StayOfferCard> createState() => _StayOfferCardState();
}

final class _StayOfferCardState extends State<StayOfferCard> {
  bool _busy = false;
  String _conditions(StayOffer offer) {
    final terms = offer.terms;
    if (terms == null) return '';
    return [
      if (terms.securityPerRoom > 0)
        'Cọc khi nhận phòng: ${formatServiceVnd(terms.securityPerRoom * offer.quantity)} (${formatServiceVnd(terms.securityPerRoom)}/phòng), thu riêng và hoàn sau đối chiếu.',
      if (terms.perHour > 0)
        'Trả trễ: miễn ${terms.graceMinutes} phút đầu, sau đó ${formatServiceVnd(terms.perHour)}/giờ cho mỗi phòng, làm tròn lên từng giờ${terms.cap == null ? '' : ', tối đa ${formatServiceVnd(terms.cap!)}/phòng'}.',
    ].join('\n');
  }

  Future<void> _accept() async {
    if (_busy) return;
    final offer = widget.offer;
    final location = _stayLocationText(
      widget.facilityAddress,
      offer.fulfilmentLocationLabel,
    );
    final next = offer.amountDueOnline > 0
        ? 'Sau khi chấp nhận, bạn thanh toán trực tuyến '
              '${formatServiceVnd(offer.amountDueOnline)} trong vòng 24 giờ '
              '(và trước giờ nhận phòng) để giữ phòng.'
        : 'Phòng được xác nhận ngay. Bạn thanh toán tại cơ sở.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Xác nhận chấp nhận?'),
        scrollable: true,
        content: Text(
          [
            '${offer.quantity} phòng ${offer.serviceName}, tổng '
                '${formatServiceVnd(offer.totalPrice)}.',
            if (location.isNotEmpty) 'Địa điểm nhận phòng: $location.',
            if (_conditions(offer).isNotEmpty) _conditions(offer),
            next,
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Xem lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Chấp nhận'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (offer != widget.offer || !offer.expiresAt.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Báo giá đã thay đổi hoặc hết hạn. Hãy kiểm tra lại.'),
        ),
      );
      await widget.onChanged();
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.onAccept();
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã chấp nhận báo giá.')),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is Failure ? error.message : 'Không thể chấp nhận báo giá.',
          ),
        ),
      );
    }
    await widget.onChanged();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final prepaid = offer.amountDueOnline > 0;
    final location = _stayLocationText(
      widget.facilityAddress,
      offer.fulfilmentLocationLabel,
    );
    final mapUri = _stayMapsUri(
      latitude: widget.facilityLatitude,
      longitude: widget.facilityLongitude,
      address: widget.facilityAddress,
      label: offer.fulfilmentLocationLabel,
    );
    final (label, type) = switch (offer.status) {
      StayOfferStatus.open => ('Đang hiệu lực', StatusBadgeType.info),
      StayOfferStatus.accepted => ('Bạn đã chấp nhận', StatusBadgeType.success),
      StayOfferStatus.expired => ('Đã hết hạn', StatusBadgeType.neutral),
      StayOfferStatus.withdrawn => ('Đã rút', StatusBadgeType.neutral),
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Báo giá từ cơ sở',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(label: label, type: type),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text('${offer.quantity} phòng · ${offer.serviceName}'),
          Text('Tổng giá: ${formatServiceVnd(offer.totalPrice)}'),
          if (location.isNotEmpty) Text('Địa điểm nhận phòng: $location'),
          if (offer.pickupOrArrivalInstructions case final instructions?
              when instructions.trim().isNotEmpty)
            Text('Hướng dẫn khi đến: ${instructions.trim()}'),
          if (mapUri != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.map_outlined),
                label: const Text('Xem trên bản đồ'),
                onPressed: () => _openStayMap(context, mapUri),
              ),
            ),
          if (offer.status == StayOfferStatus.open &&
              _conditions(offer).isNotEmpty)
            Text(_conditions(offer)),
          Text(
            prepaid
                ? 'Thanh toán trực tuyến ${formatServiceVnd(offer.amountDueOnline)} sau khi chấp nhận'
                : 'Thanh toán tại cơ sở',
          ),
          if (offer.status == StayOfferStatus.open)
            Text(
              'Hiệu lực đến ${TripFormatters.formatVietnamDateTime(offer.expiresAt)}',
            ),
          if (offer.note case final note? when note.trim().isNotEmpty)
            Text('Ghi chú: $note'),
          if (offer.status == StayOfferStatus.open) ...[
            const SizedBox(height: AppSpacing.sm),
            FilledButton(
              onPressed: _busy ? null : _accept,
              child: Text(_busy ? 'Đang xử lý…' : 'Chấp nhận báo giá'),
            ),
          ],
          if (offer.status == StayOfferStatus.accepted) ...[
            const SizedBox(height: AppSpacing.sm),
            FilledButton(
              onPressed: () => context.push(
                (offer.bookingId ?? 0) > 0
                    ? AppRoutes.serviceRequest(offer.bookingId!)
                    : AppRoutes.serviceRequests(),
              ),
              child: Text(
                prepaid ? 'Xem đặt phòng và thanh toán' : 'Xem đặt phòng',
              ),
            ),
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
