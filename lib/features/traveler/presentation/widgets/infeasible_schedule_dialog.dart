import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';

class InfeasibleScheduleDialog extends StatelessWidget {
  const InfeasibleScheduleDialog({
    required this.message,
    required this.selectedMandatoryPois,
    required this.tomorrowWindowLabel,
    required this.isNextDayOfSelected,
    this.explorationPoiId,
    this.feasibility,
    this.onDropPois,
    this.onScheduleTomorrow,
    this.onStartEarlier,
    this.onStartLater,
    super.key,
  });

  final String message;
  final PlanFeasibility? feasibility;

  /// The main place; with it and every other place dropped there is nothing left
  /// to plan around (BUG-07).
  final int? explorationPoiId;
  final List<SelectablePoi> selectedMandatoryPois;
  final String tomorrowWindowLabel;
  final bool isNextDayOfSelected;
  final ValueChanged<Set<int>>? onDropPois;
  final VoidCallback? onScheduleTomorrow;
  final ValueChanged<PlanOption>? onStartEarlier;

  /// UC-10 D5: the same window length, started when the chosen places open.
  final ValueChanged<PlanOption>? onStartLater;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    final poiNameById = <int, String>{
      for (final poi in selectedMandatoryPois) poi.id: poi.name,
      if (feasibility != null)
        for (final blocked in feasibility!.blockedPlaces)
          if (blocked.poiName.isNotEmpty) blocked.poiId: blocked.poiName,
    };

    final dropProposal = _resolveDropProposal(poiNameById);
    final blockedPlaces = feasibility?.blockedPlaces ?? const <BlockedPlace>[];
    final earlier = feasibility?.options
        .where((opt) => opt.kind == PlanOptionKind.startEarlier)
        .firstOrNull;
    final later = feasibility?.options
        .where((opt) => opt.kind == PlanOptionKind.startLater)
        .firstOrNull;

    return Dialog(
      key: const Key('infeasible_schedule_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
          ),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: BoxDecoration(
                        color: palette.errorBg,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: palette.error,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            blockedPlaces.isNotEmpty
                                ? 'Không xếp được lịch với các điểm đã chọn'
                                : 'Không thể tạo lịch trình theo lựa chọn hiện tại',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: palette.ink,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            message,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: palette.secondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      key: const Key('close_infeasible_dialog_button'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => Navigator.of(context).pop(),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close,
                          size: 18,
                          color: palette.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (blockedPlaces.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  for (final blocked in blockedPlaces)
                    _BlockedPlaceCard(
                      palette: palette,
                      name: poiNameById[blocked.poiId] ?? 'Địa điểm đã chọn',
                      blocked: blocked,
                    ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (dropProposal != null && onDropPois != null) ...[
                  FilledButton.icon(
                    key: const Key('infeasible_drop_pois_button'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onDropPois!(dropProposal.dropIds);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: palette.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.layers_clear_outlined, size: 18),
                    label: Text(
                      dropProposal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (earlier != null && onStartEarlier != null) ...[
                  OutlinedButton.icon(
                    key: const Key('infeasible_start_earlier_button'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onStartEarlier!(earlier);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.ink,
                      backgroundColor: palette.canvas,
                      side: BorderSide(color: palette.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: Icon(
                      Icons.schedule_rounded,
                      size: 17,
                      color: palette.primary,
                    ),
                    label: Text(
                      'Bắt đầu sớm hơn (${_clock(earlier.startAtUtc)}) & tạo lại',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (later != null && onStartLater != null) ...[
                  OutlinedButton.icon(
                    key: const Key('infeasible_start_later_button'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onStartLater!(later);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.ink,
                      backgroundColor: palette.canvas,
                      side: BorderSide(color: palette.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: Icon(
                      Icons.more_time_rounded,
                      size: 17,
                      color: palette.primary,
                    ),
                    label: Text(
                      'Bắt đầu muộn hơn (${_clock(later.startAtUtc)}) & tạo lại',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (onScheduleTomorrow != null) ...[
                  OutlinedButton.icon(
                    key: const Key('infeasible_tomorrow_button'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onScheduleTomorrow!();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.ink,
                      backgroundColor: palette.canvas,
                      side: BorderSide(color: palette.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: Icon(
                      Icons.calendar_today_outlined,
                      size: 17,
                      color: palette.primary,
                    ),
                    label: Text(
                      isNextDayOfSelected
                          ? 'Tạo lịch cho ngày kế tiếp ($tomorrowWindowLabel)'
                          : 'Tạo lịch trình cho ngày mai ($tomorrowWindowLabel)',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                TextButton(
                  key: const Key('infeasible_edit_form_button'),
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: palette.secondary,
                  ),
                  child: const Text(
                    'Tự chỉnh sửa trên form',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _clock(DateTime instant) {
    final local = planningWallClockNow(instant);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}';
  }

  ({Set<int> dropIds, String title, String subtitle})? _resolveDropProposal(
    Map<int, String> poiNameById,
  ) {
    final mandatoryIds = {for (final p in selectedMandatoryPois) p.id};
    if (mandatoryIds.isEmpty) return null;

    Set<int> dropIds = {};
    final dropOptions =
        feasibility?.options
            .where((opt) => opt.kind == PlanOptionKind.dropPlaces)
            .toList() ??
        const <PlanOption>[];

    if (dropOptions.isNotEmpty) {
      final chosen = dropOptions.first;
      dropIds = chosen.droppedPoiIds.isNotEmpty
          ? chosen.droppedPoiIds.where(mandatoryIds.contains).toSet()
          : mandatoryIds.difference(chosen.mandatoryPoiIds.toSet());
    }

    if (dropIds.isEmpty && feasibility != null) {
      dropIds = feasibility!.blockedPlaces
          .map((b) => b.poiId)
          .where(mandatoryIds.contains)
          .toSet();
    }

    if (dropIds.isEmpty) {
      if (selectedMandatoryPois.length > 1) {
        dropIds = {selectedMandatoryPois.last.id};
      } else {
        dropIds = {selectedMandatoryPois.first.id};
      }
    }

    final names = [
      for (final id in dropIds)
        if (poiNameById[id]?.isNotEmpty ?? false) poiNameById[id]!,
    ];
    final droppingAll = dropIds.length >= selectedMandatoryPois.length;
    final clearsArea = droppingAll && dropIds.contains(explorationPoiId);
    final title = clearsArea
        ? (dropIds.length == 1 ? 'Bỏ điểm này' : 'Bỏ các điểm này')
        : names.length == 1
        ? 'Bỏ ${names.first} & tạo lại'
        : 'Bỏ ${dropIds.length} điểm bị vướng & tạo lại';
    final subtitle = droppingAll
        ? 'Tìm các điểm đang mở cửa gần khu vực đã chọn'
        : 'Giữ lại ${selectedMandatoryPois.length - dropIds.length} điểm còn lại và xếp lịch mới';
    return (dropIds: dropIds, title: title, subtitle: subtitle);
  }
}

class _BlockedPlaceCard extends StatelessWidget {
  const _BlockedPlaceCard({
    required this.palette,
    required this.name,
    required this.blocked,
  });

  final CoastalPalette palette;
  final String name;
  final BlockedPlace blocked;

  @override
  Widget build(BuildContext context) {
    final isClosed =
        blocked.reason == 'ClosedAtArrival' ||
        blocked.reason == 'ClosedThatDay';
    final bgColor = isClosed ? palette.errorBg : palette.warningBg;
    final borderColor = isClosed
        ? palette.error.withValues(alpha: 0.25)
        : palette.warningBorder;
    final fgColor = isClosed ? palette.error : palette.warningText;

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: BoxDecoration(
        color: bgColor.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3.5, color: fgColor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _reasonLabel(blocked),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _weekdays = [
    'Chủ nhật',
    'Thứ 2',
    'Thứ 3',
    'Thứ 4',
    'Thứ 5',
    'Thứ 6',
    'Thứ 7',
  ];

  /// "Thứ 4, Thứ 5, Chủ nhật": Monday first, Sunday last.
  static String _openDaysLabel(List<int> days) {
    final ordered = days.toSet().toList()
      ..sort((a, b) => (a == 0 ? 7 : a).compareTo(b == 0 ? 7 : b));
    return ordered.map((day) => _weekdays[day]).join(', ');
  }

  String _reasonLabel(BlockedPlace item) => switch (item.reason) {
    'ClosedAtArrival' =>
      item.closesAt != null && item.closesAt!.isNotEmpty
          ? 'Đóng cửa lúc ${item.closesAt} (không kịp giờ tham quan)'
          : 'Địa điểm đã đóng cửa vào khung giờ dự kiến đến',
    'ClosedThatDay' when item.openDays?.isNotEmpty ?? false =>
      'Đóng cửa ngày bạn chọn · Mở cửa: ${_openDaysLabel(item.openDays!)}',
    'ClosedThatDay' => 'Đóng cửa cả ngày bạn đã chọn',
    'ExceedsEndTime' => 'Không kịp khung giờ kết thúc đã chọn',
    'ExceedsBudget' => 'Vượt quá ngân sách dự kiến',
    'OutsideRadius' => 'Nằm ngoài bán kính tìm kiếm đã chọn',
    'NoOpeningHours' => 'Chưa có thông tin giờ mở cửa cho ngày này',
    'Unreachable' => 'Không tìm được lộ trình di chuyển phù hợp',
    'Inactive' => 'Địa điểm hiện tạm ngưng phục vụ',
    _ => 'Chưa thể xếp vào khung giờ này',
  };
}
