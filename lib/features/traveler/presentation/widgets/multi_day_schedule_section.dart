import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';

/// Day-count selector (`1`..`4` ngày) shown on the planning form when
/// `AppConfig.multiDayTripsEnabled` is true.
final class MultiDayCountSelector extends StatelessWidget {
  const MultiDayCountSelector({
    required this.palette,
    required this.dayCount,
    required this.enabled,
    required this.onChanged,
    super.key,
  });

  final CoastalPalette palette;
  final int dayCount;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Số ngày của chuyến đi',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var d = 1; d <= 4; d++) ...[
                if (d > 1) const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    key: Key('trip_day_count_$d'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: enabled ? () => onChanged(d) : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: dayCount == d
                            ? palette.primary
                            : palette.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: dayCount == d
                              ? palette.primary
                              : palette.border,
                        ),
                      ),
                      child: Text(
                        '$d ngày',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: dayCount == d
                              ? palette.onPrimary
                              : palette.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Multi-day trip title, optional lodging, and per-day start/end hours editor.
final class MultiDayTripConfigCard extends StatelessWidget {
  const MultiDayTripConfigCard({
    required this.palette,
    required this.startDate,
    required this.dayHours,
    required this.titleController,
    required this.lodging,
    required this.enabled,
    required this.canPickLodging,
    required this.onTitleChanged,
    required this.onPickLodging,
    required this.onClearLodging,
    required this.onPickDayStart,
    required this.onPickDayEnd,
    this.hoursError,
    super.key,
  });

  final CoastalPalette palette;
  final DateTime startDate;
  final List<TripDayHours> dayHours;
  final TextEditingController titleController;
  final TripPlace? lodging;
  final bool enabled;
  final bool canPickLodging;
  final ValueChanged<String> onTitleChanged;
  final VoidCallback onPickLodging;
  final VoidCallback onClearLodging;
  final ValueChanged<int> onPickDayStart;
  final ValueChanged<int> onPickDayEnd;
  final String? hoursError;

  static String _clock(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';

  static String _shortDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Thiết lập chuyến ${dayHours.length} ngày',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('trip_title_field'),
            controller: titleController,
            enabled: enabled,
            maxLength: tripTextMaxLength,
            decoration: const InputDecoration(
              labelText: 'Tên chuyến đi (tùy chọn)',
              hintText: 'VD: Đà Nẵng 3 ngày',
              counterText: '',
            ),
            onChanged: enabled ? onTitleChanged : null,
          ),
          const SizedBox(height: 12),
          Text(
            'Nơi ở (tùy chọn)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const Key('lodging_picker_field'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: enabled && canPickLodging ? onPickLodging : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: palette.canvas,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.hotel_outlined,
                          size: 16,
                          color: lodging != null
                              ? palette.primary
                              : palette.secondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lodging?.name ?? 'Chưa chọn nơi ở (khách sạn)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: lodging != null
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: lodging != null
                                  ? palette.ink
                                  : palette.secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (lodging != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  key: const Key('clear_lodging_button'),
                  tooltip: 'Bỏ chọn nơi ở',
                  onPressed: enabled ? onClearLodging : null,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            lodging != null
                ? 'Ngày 1: xuất phát → nơi ở · Ngày giữa: nơi ở ↔ nơi ở · Ngày cuối: nơi ở → điểm kết thúc.'
                : 'Không chọn nơi ở: mọi ngày đi và về điểm xuất phát (ngày cuối về điểm kết thúc nếu chọn).',
            style: TextStyle(fontSize: 11, color: palette.secondary),
          ),
          const SizedBox(height: 14),
          Text(
            'Khung giờ từng ngày (1–16 giờ, kết thúc cùng ngày)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < dayHours.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _DayHoursRow(
              palette: palette,
              dayIndex: i,
              dateLabel: _shortDate(startDate.add(Duration(days: i))),
              hours: dayHours[i],
              enabled: enabled,
              onPickStart: () => onPickDayStart(i),
              onPickEnd: () => onPickDayEnd(i),
              formatClock: _clock,
            ),
          ],
          if (hoursError case final error?) ...[
            const SizedBox(height: 8),
            Text(
              error,
              key: const Key('multi_day_hours_error'),
              style: TextStyle(fontSize: 12, color: palette.error),
            ),
          ],
        ],
      ),
    );
  }
}

final class _DayHoursRow extends StatelessWidget {
  const _DayHoursRow({
    required this.palette,
    required this.dayIndex,
    required this.dateLabel,
    required this.hours,
    required this.enabled,
    required this.onPickStart,
    required this.onPickEnd,
    required this.formatClock,
  });

  final CoastalPalette palette;
  final int dayIndex;
  final String dateLabel;
  final TripDayHours hours;
  final bool enabled;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;
  final String Function(int minutes) formatClock;

  @override
  Widget build(BuildContext context) {
    final invalid = !hours.isValid;
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            'Ngày ${dayIndex + 1} ($dateLabel)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: invalid ? palette.error : palette.ink,
            ),
          ),
        ),
        Expanded(
          child: OutlinedButton(
            key: Key('day_${dayIndex}_start_time'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              side: BorderSide(color: invalid ? palette.error : palette.border),
            ),
            onPressed: enabled ? onPickStart : null,
            child: Text(formatClock(hours.startMinutes)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text('–', style: TextStyle(color: palette.secondary)),
        ),
        Expanded(
          child: OutlinedButton(
            key: Key('day_${dayIndex}_end_time'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              side: BorderSide(color: invalid ? palette.error : palette.border),
            ),
            onPressed: enabled ? onPickEnd : null,
            child: Text(formatClock(hours.endMinutes)),
          ),
        ),
      ],
    );
  }
}
