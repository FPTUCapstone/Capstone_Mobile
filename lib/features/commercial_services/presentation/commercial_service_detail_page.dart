import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/vehicle_booking_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/commercial_booking_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_cancellation_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/vehicle_booking_terms_text.dart';
import 'package:trip_mate_mobile/shared/widgets/app_card.dart';

/// UC-30 (Screen #74): Commercial Service Detail disclosure screen for
/// Traveler (Vehicle Rental / Restaurant / Commercial Service).
final class CommercialServiceDetailPage extends StatefulWidget {
  const CommercialServiceDetailPage({
    required this.serviceId,
    this.itineraryId,
    super.key,
  });

  final int serviceId;
  final int? itineraryId;

  @override
  State<CommercialServiceDetailPage> createState() =>
      _CommercialServiceDetailPageState();
}

final class _CommercialServiceDetailPageState
    extends State<CommercialServiceDetailPage> {
  CommercialServiceDetail? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await context.read<CommercialBookingCubit>().detail(
        widget.serviceId,
      );
      if (!mounted) return;
      setState(() {
        _detail = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is Failure
            ? error.message
            : 'Không tải được chi tiết dịch vụ.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final detail = _detail;
    final isVehicle = detail?.category == 'Vehicle';
    final attributes = detail?.attributes.entries.where(
      (entry) => !isVehicle || !VehicleBookingTerms.keys.contains(entry.key),
    );
    final notice = detail != null && isVehicle
        ? vehicleLateNotice(
            VehicleBookingTerms(
              detail.refundableDepositAmount,
              detail.attributes,
            ),
          )
        : null;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.brandTeal,
        foregroundColor: Colors.white,
        title: Text(detail?.name ?? 'Chi tiết dịch vụ'),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.brandTeal))
          : _error != null || detail == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error ?? 'Dịch vụ không tồn tại hoặc tạm ngừng.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.textSecondary),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                if (detail.coverImageUrl != null &&
                    detail.coverImageUrl!.trim().isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Image.network(
                        detail.coverImageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: c.surfaceCard,
                          alignment: Alignment.center,
                          child: Icon(
                            isVehicle
                                ? Icons.two_wheeler_outlined
                                : Icons.restaurant_outlined,
                            size: 40,
                            color: c.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        detail.providerName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        detail.name,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        '${detail.priceAmount} ${detail.currencyCode} / ${detail.priceUnit}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.brandTeal,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        detail.priceIncludesTax
                            ? 'Giá đã bao gồm thuế'
                            : 'Giá chưa bao gồm thuế',
                        style: TextStyle(fontSize: 12, color: c.textSecondary),
                      ),
                      if (detail.refundableDepositAmount != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Cọc hoàn lại: ${detail.refundableDepositAmount} ${detail.currencyCode}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                      if (notice != null) ...[
                        const SizedBox(height: 4),
                        Text(notice),
                      ],
                      if (detail.capacity != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Sức chứa / Số lượng tối đa: ${detail.capacity}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (detail.description != null &&
                    detail.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  _SectionCard(
                    title: 'Mô tả dịch vụ',
                    body: detail.description!.trim(),
                  ),
                ],
                if (detail.fulfilmentLocationLabel != null ||
                    detail.pickupOrArrivalInstructions != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _SectionCard(
                    title: 'Địa điểm & hướng dẫn nhận dịch vụ',
                    body: [
                      if (detail.fulfilmentLocationLabel != null &&
                          detail.fulfilmentLocationLabel!.trim().isNotEmpty)
                        'Địa điểm: ${detail.fulfilmentLocationLabel!.trim()}',
                      if (detail.pickupOrArrivalInstructions != null &&
                          detail.pickupOrArrivalInstructions!.trim().isNotEmpty)
                        detail.pickupOrArrivalInstructions!.trim(),
                    ].join('\n\n'),
                  ),
                ],
                // TM-253 (D2, D3): TripMate's table, with the provider text as a note.
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: ServiceCancellationTerms(
                    rule: cancellationRuleFor(prepaid: detail.prepaid),
                    providerNote: detail.cancellationPolicySummary,
                  ),
                ),
                if (attributes != null && attributes.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Thông số & tiện ích',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        for (final entry in attributes)
                          if (entry.value != null &&
                              entry.value.toString().trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      entry.key,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: c.textMuted,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      entry.value.toString(),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
                if (detail.providerContactPhone != null ||
                    detail.providerContactEmail != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _SectionCard(
                    title: 'Liên hệ nhà cung cấp',
                    body: [
                      if (detail.providerContactPhone != null &&
                          detail.providerContactPhone!.trim().isNotEmpty)
                        'Điện thoại: ${detail.providerContactPhone!.trim()}',
                      if (detail.providerContactEmail != null &&
                          detail.providerContactEmail!.trim().isNotEmpty)
                        'Email: ${detail.providerContactEmail!.trim()}',
                    ].join('\n'),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                _SectionCard(
                  title: 'Thanh toán',
                  body: detail.contactOnly
                      ? contactOnlyNotice
                      : detail.prepaid
                      ? '$prepaidNotice\n\n$serviceRefundPolicyNotice'
                      : 'Bạn thanh toán trực tiếp cho nhà cung cấp khi sử dụng dịch vụ.',
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: detail.poiId == null || detail.contactOnly
                      ? null
                      : () => context.push(
                          AppRoutes.commercialBooking(
                            detail.poiId!,
                            serviceId: detail.id,
                            itineraryId: widget.itineraryId,
                          ),
                        ),
                  child: Text(
                    isVehicle
                        ? 'Tiếp tục thuê xe'
                        : detail.category == 'Restaurant'
                        ? 'Tiếp tục đặt bàn'
                        : 'Đặt dịch vụ',
                  ),
                ),
              ],
            ),
    );
  }
}

final class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
