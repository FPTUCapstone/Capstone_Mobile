import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';

/// 2x2 KPI summary grid matching Web `ItinerarySummaryCards`:
/// 1) Tổng thời lượng  2) Chi phí dự kiến / người (Vé · Ăn uống + unknown note)
/// 3) Số điểm tham quan 4) Nguồn lịch trình (tinted soft sage).
final class ItineraryCostSummary extends StatelessWidget {
  const ItineraryCostSummary({required this.detail, super.key});

  final ItineraryDetail detail;

  @override
  Widget build(BuildContext context) {
    var tickets = 0.0;
    var food = 0.0;
    var unknown = 0;
    final visits = detail.visitItems;
    final restCount = detail.items.length - visits.length;
    for (final item in visits) {
      final cost = item.estimatedCost;
      if (cost == null) {
        unknown++;
      } else if (item.isFood) {
        food += cost;
      } else {
        tickets += cost;
      }
    }
    final palette = CoastalPalette.of(context);
    // A day of a trip gets what the earlier days left over, so "day cost / day
    // budget" reads like more money than the trip has (BUG-15). The trip header
    // above already shows the budget and cost of the whole trip.
    final budget = detail.isTripDay ? null : detail.budgetVnd;
    final provenance = detail.provenance;

    final (sourceTitle, sourceSubtitle) = switch (provenance) {
      ScheduleProvenance(solverOutcome: 'manual_order') => (
        'Thứ tự bạn chỉnh',
        'Lịch theo thứ tự đã sửa',
      ),
      ScheduleProvenance(isHeuristicFallback: true) => (
        'Chế độ nhanh',
        'Lịch lập theo chế độ nhanh',
      ),
      _ => ('AI đề xuất', 'Tối ưu hóa tự động'),
    };

    final labelStyle = TextStyle(fontSize: 10.5, color: palette.secondary);
    final subStyle = TextStyle(
      fontSize: 10.5,
      color: palette.secondary,
      height: 1.3,
    );
    final valueStyle = TextStyle(
      fontFamily: AppTypography.displayFont,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: palette.ink,
      height: 1.2,
    );

    return Container(
      key: const Key('cost_summary'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_outlined,
                              size: 13,
                              color: palette.primary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Tổng thời lượng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: labelStyle,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          vietnameseDuration(detail.totalDurationMinutes),
                          style: valueStyle,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${detail.totalDurationMinutes} phút hoạt động',
                          style: subStyle,
                        ),
                      ],
                    ),
                  ),
                ),
                VerticalDivider(
                  color: palette.border.withValues(alpha: 0.55),
                  width: 1,
                ),
                Expanded(
                  flex: budget == null ? 1 : 2,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          budget != null
                              ? 'Tổng / ngân sách'
                              : detail.isTripDay
                              ? 'Tổng của ngày này / người'
                              : 'Chi phí dự kiến / người',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: labelStyle,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          budget == null
                              ? formatVnd(tickets + food)
                              : '${formatVnd(tickets + food)} / ${formatVnd(budget)}',
                          style: AppTypography.price(
                            palette.ink,
                            fontSize: budget == null ? 15.5 : 13.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 3,
                          runSpacing: 1,
                          children: [
                            Text('Vé', style: subStyle),
                            Text(
                              formatVnd(tickets),
                              style: subStyle.copyWith(
                                fontWeight: FontWeight.w600,
                                color: palette.ink,
                              ),
                            ),
                            Text('· Ăn uống', style: subStyle),
                            Text(
                              formatVnd(food),
                              style: subStyle.copyWith(
                                fontWeight: FontWeight.w600,
                                color: palette.ink,
                              ),
                            ),
                          ],
                        ),
                        if (unknown > 0) ...[
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.warningBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Chưa tính $unknown điểm chưa có giá',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: palette.warningText,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(color: palette.border.withValues(alpha: 0.55), height: 1),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.place_outlined,
                              size: 13,
                              color: palette.primary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Số điểm tham quan',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: labelStyle,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('${visits.length} điểm', style: valueStyle),
                        const SizedBox(height: 3),
                        Text(
                          restCount > 0
                              ? 'Thêm $restCount chặng nghỉ'
                              : 'Không có chặng nghỉ',
                          style: subStyle,
                        ),
                      ],
                    ),
                  ),
                ),
                VerticalDivider(
                  color: palette.border.withValues(alpha: 0.55),
                  width: 1,
                ),
                Expanded(
                  flex: budget == null ? 1 : 2,
                  child: ColoredBox(
                    color: palette.softAccent,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Nguồn lịch trình', style: labelStyle),
                          const SizedBox(height: 4),
                          Text(
                            sourceTitle,
                            style: valueStyle.copyWith(
                              fontSize: 14.5,
                              color: palette.primary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(sourceSubtitle, style: subStyle),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
