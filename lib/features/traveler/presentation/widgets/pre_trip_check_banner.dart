import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';

/// TM-234: the stops at risk on the trip day, each with a way to swap it. Shows
/// only what the backend flagged and never edits the itinerary itself.
final class PreTripCheckBanner extends StatelessWidget {
  const PreTripCheckBanner({
    required this.check,
    required this.canReplace,
    required this.onFindIndoor,
    required this.onFindReplacement,
    super.key,
  });

  final ItineraryPreTripCheck check;

  /// Owner, not navigating, and not a manual itinerary (which cannot be
  /// adjusted).
  final bool canReplace;
  final ValueChanged<int> onFindIndoor;
  final ValueChanged<int> onFindReplacement;

  /// `2026-12-10` -> `10/12`, by string so the day never shifts.
  static String _dayAndMonth(String date) {
    final parts = date.split('-');
    return '${parts[2]}/${parts[1]}';
  }

  @override
  Widget build(BuildContext context) {
    if (check.stops.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final date = check.date;
    return Semantics(
      container: true,
      label: 'Kiểm tra trước chuyến đi',
      child: Card(
        key: const Key('pre_trip_check_banner'),
        margin: EdgeInsets.zero,
        elevation: 0,
        color: AppColors.warning.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.warning,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      date == null
                          ? 'Lịch trình cần xem lại'
                          : 'Lịch trình ngày ${_dayAndMonth(date)} cần xem lại',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              if (!check.weatherAvailable) ...[
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Chưa kiểm tra được dự báo thời tiết; chỉ kiểm tra giờ mở cửa.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.muted,
                  ),
                ),
              ],
              for (final stop in check.stops) ...[
                const SizedBox(height: AppSpacing.xs),
                _StopRisk(
                  stop: stop,
                  canReplace: canReplace,
                  onFindIndoor: onFindIndoor,
                  onFindReplacement: onFindReplacement,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

final class _StopRisk extends StatelessWidget {
  const _StopRisk({
    required this.stop,
    required this.canReplace,
    required this.onFindIndoor,
    required this.onFindReplacement,
  });

  final PreTripStopRisk stop;
  final bool canReplace;
  final ValueChanged<int> onFindIndoor;
  final ValueChanged<int> onFindReplacement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stop.name,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          for (final risk in stop.risks)
            Text(
              risk.text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.warning,
              ),
            ),
          if (canReplace && (stop.hasStorm || stop.hasClosure))
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                if (stop.hasStorm)
                  TextButton(
                    onPressed: () => onFindIndoor(stop.itineraryItemId),
                    child: Semantics(
                      label: 'Tìm điểm trong nhà thay ${stop.name}',
                      excludeSemantics: true,
                      child: const Text('Tìm điểm trong nhà'),
                    ),
                  ),
                if (stop.hasClosure)
                  TextButton(
                    onPressed: () => onFindReplacement(stop.itineraryItemId),
                    child: Semantics(
                      label: 'Tìm điểm thay thế cho ${stop.name}',
                      excludeSemantics: true,
                      child: const Text('Tìm điểm thay thế'),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
