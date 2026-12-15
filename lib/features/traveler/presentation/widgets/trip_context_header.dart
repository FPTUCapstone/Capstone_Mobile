import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';

/// Header card, unplaced places notice, reload error banner, and Day 1..N tab
/// strip displayed at the top of [ItineraryDetailPage] when viewing a day that
/// belongs to a multi-day trip.
final class TripContextHeader extends StatelessWidget {
  const TripContextHeader({
    required this.currentItineraryId,
    required this.currentDayNo,
    required this.isLoading,
    required this.onSelectDay,
    required this.onRetry,
    this.trip,
    this.errorMessage,
    super.key,
  });

  final MultiDayTrip? trip;
  final int currentItineraryId;
  final int? currentDayNo;
  final bool isLoading;
  final String? errorMessage;
  final ValueChanged<TripDaySummary> onSelectDay;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    final currentTrip = trip;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (currentTrip != null) ...[
          _TripSummaryCard(
            palette: palette,
            trip: currentTrip,
            isRefreshing: isLoading,
          ),
          if (currentTrip.unplacedPlaces.isNotEmpty) ...[
            const SizedBox(height: 8),
            _UnplacedPlacesBanner(
              palette: palette,
              places: currentTrip.unplacedPlaces,
            ),
          ],
          if (currentTrip.days.isNotEmpty) ...[
            const SizedBox(height: 8),
            _DayTabStrip(
              palette: palette,
              days: currentTrip.days,
              currentItineraryId: currentItineraryId,
              currentDayNo: currentDayNo,
              onSelectDay: onSelectDay,
            ),
          ],
        ] else if (isLoading) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(
                  'Đang tải thông tin chuyến đi nhiều ngày...',
                  style: TextStyle(fontSize: 12.5, color: palette.secondary),
                ),
              ],
            ),
          ),
        ],
        if (errorMessage != null) ...[
          if (currentTrip != null || isLoading) const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.warningBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.warningBorder),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  size: 18,
                  color: palette.warningText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    errorMessage!,
                    style: TextStyle(fontSize: 12, color: palette.warningText),
                  ),
                ),
                TextButton(
                  key: const Key('retry_trip_load_button'),
                  onPressed: isLoading ? null : onRetry,
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

final class _TripSummaryCard extends StatelessWidget {
  const _TripSummaryCard({
    required this.palette,
    required this.trip,
    required this.isRefreshing,
  });

  final CoastalPalette palette;
  final MultiDayTrip trip;
  final bool isRefreshing;

  @override
  Widget build(BuildContext context) {
    final title = trip.title?.trim();
    final displayTitle = (title != null && title.isNotEmpty)
        ? title
        : 'Chuyến đi ${trip.dayCount} ngày';
    final firstDate = trip.days.isNotEmpty
        ? trip.days.first.date
        : trip.startDate;
    final lastDate = trip.days.isNotEmpty
        ? trip.days.last.date
        : trip.startDate.add(Duration(days: trip.dayCount - 1));
    final dateRange =
        '${_shortDay(firstDate)} – ${_shortDay(lastDate)} · ${trip.dayCount} ngày';
    final totalCost = trip.days.fold<double>(
      0,
      (sum, day) => sum + day.totalEstimatedCost,
    );

    return Container(
      key: const Key('trip_context_summary_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.primary.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.softAccent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${trip.dayCount} ngày',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: palette.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dateRange,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.secondary,
                  ),
                ),
              ),
              if (isRefreshing)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            displayTitle,
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (trip.lodging case final lodging?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.hotel_outlined,
                      size: 14,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Nơi ở: ${lodging.name}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: palette.ink,
                      ),
                    ),
                  ],
                ),
              if (trip.budgetVnd case final budget?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 14,
                      color: palette.secondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Ngân sách: ${formatVnd(budget)}',
                      style: TextStyle(fontSize: 12, color: palette.secondary),
                    ),
                  ],
                ),
              if (totalCost > 0)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.payments_outlined,
                      size: 14,
                      color: palette.secondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Dự kiến cả chuyến: ${formatVnd(totalCost)}',
                      style: TextStyle(fontSize: 12, color: palette.secondary),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

final class _UnplacedPlacesBanner extends StatelessWidget {
  const _UnplacedPlacesBanner({required this.palette, required this.places});

  final CoastalPalette palette;
  final List<TripPlace> places;

  @override
  Widget build(BuildContext context) {
    final names = places.map((p) => p.name).join(', ');
    return Container(
      key: const Key('trip_unplaced_places_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.warningBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.warningBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: palette.warningText,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Chưa xếp được vào ngày nào (${places.length} điểm): $names',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: palette.warningText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class _DayTabStrip extends StatelessWidget {
  const _DayTabStrip({
    required this.palette,
    required this.days,
    required this.currentItineraryId,
    required this.currentDayNo,
    required this.onSelectDay,
  });

  final CoastalPalette palette;
  final List<TripDaySummary> days;
  final int currentItineraryId;
  final int? currentDayNo;
  final ValueChanged<TripDaySummary> onSelectDay;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _DayTabChip(
              palette: palette,
              day: days[i],
              selected:
                  days[i].itineraryId == currentItineraryId ||
                  (currentDayNo != null && days[i].dayNo == currentDayNo),
              onTap: () => onSelectDay(days[i]),
            ),
          ],
        ],
      ),
    );
  }
}

final class _DayTabChip extends StatelessWidget {
  const _DayTabChip({
    required this.palette,
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final CoastalPalette palette;
  final TripDaySummary day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? palette.primary : palette.surface;
    final fg = selected ? palette.onPrimary : palette.ink;
    final subFg = selected
        ? palette.onPrimary.withValues(alpha: 0.85)
        : palette.secondary;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('trip_day_tab_${day.dayNo}'),
        onTap: selected ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? palette.primary : palette.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Ngày ${day.dayNo}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _shortDay(day.date),
                    style: TextStyle(fontSize: 11.5, color: subFg),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    itineraryStatusLabel(day.status),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: subFg,
                    ),
                  ),
                  if (day.lateMinutes > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      key: Key('trip_day_late_${day.dayNo}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? palette.onPrimary.withValues(alpha: 0.2)
                            : palette.warningBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Vượt ${day.lateMinutes}p',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? palette.onPrimary
                              : palette.warningText,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _shortDay(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month';
}
