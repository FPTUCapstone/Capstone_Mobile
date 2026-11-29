import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/offline_guidance_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/navigation_formatters.dart';

/// Floating Coastal Heritage turn-by-turn maneuver card for UC-13 BR-40
/// offline guidance. Matches online `_ManeuverBanner` visual hierarchy while
/// clearly differentiating off-route (amber), arrived (emerald), and GPS states.
class OfflineGuidanceManeuverBanner extends StatelessWidget {
  const OfflineGuidanceManeuverBanner({
    required this.state,
    this.onRetryGps,
    super.key,
  });

  final OfflineGuidanceState state;
  final VoidCallback? onRetryGps;

  @override
  Widget build(BuildContext context) {
    final target = state.target;
    if (target == null) return const SizedBox.shrink();
    final palette = CoastalPalette.of(context);

    final (
      List<Color> gradient,
      Widget leading,
      String primaryText,
      String secondaryText,
      String? subtitleText,
    ) = switch (state.status) {
      OfflineGuidanceStatus.waitingForPosition => (
        [palette.primary, palette.primaryHover],
        const Icon(Icons.gps_not_fixed_rounded, color: Colors.white, size: 26),
        'Đang chờ tín hiệu GPS…',
        'Đang định vị trên bản đồ ngoại tuyến',
        'Đến ${target.name}',
      ),
      OfflineGuidanceStatus.locationError => (
        const [Color(0xFFB45309), Color(0xFF92400E)],
        const Icon(Icons.gps_off_rounded, color: Colors.white, size: 26),
        'Không thể nhận tín hiệu GPS',
        'Kiểm tra định vị thiết bị và thử lại.',
        'Đến ${target.name}',
      ),
      OfflineGuidanceStatus.arrived => (
        const [Color(0xFF0E9F6E), Color(0xFF047857)],
        const Icon(Icons.check_rounded, color: Colors.white, size: 30),
        'Đã tới ${target.name}.',
        state.hasNextStop
            ? 'Bấm Điểm tiếp theo để xem chỉ dẫn chặng kế'
            : 'Bạn đã tới điểm cuối trong gói ngoại tuyến',
        null,
      ),
      OfflineGuidanceStatus.offRoute => (
        const [Color(0xFFB45309), Color(0xFF92400E)],
        const Icon(Icons.alt_route_rounded, color: Colors.white, size: 28),
        'Bạn đang lệch khỏi tuyến đã lưu.',
        '${target.name} cách ${formatNavigationDistance(state.straightLineMeters ?? 0)}'
            ' về hướng ${state.compassDirection ?? ''}.',
        'Tính lại tuyến cần kết nối mạng.',
      ),
      OfflineGuidanceStatus.noSavedRoute => (
        [palette.primary, palette.primaryHover],
        const Icon(Icons.explore_rounded, color: Colors.white, size: 28),
        '${formatNavigationDistance(state.straightLineMeters ?? 0)}'
            ' · hướng ${state.compassDirection ?? ''}',
        'Chặng này không có tuyến đã lưu.',
        'Đến ${target.name}',
      ),
      OfflineGuidanceStatus.onRoute => (
        [palette.primary, palette.primaryHover],
        Icon(
          state.nextStep != null
              ? maneuverIcon(state.nextStep!.direction)
              : Icons.straight_rounded,
          color: Colors.white,
          size: 30,
        ),
        state.nextStep != null
            ? formatNavigationDistance(state.distanceToNextStepMeters ?? 0)
            : formatNavigationDistance(state.remainingDistanceMeters ?? 0),
        state.nextStep?.instruction ?? 'Tiếp tục theo tuyến đã lưu',
        'Đến ${target.name}',
      ),
    };

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Chỉ dẫn ngoại tuyến: $primaryText. $secondaryText',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: gradient.first.withValues(alpha: 0.28),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(child: leading),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    primaryText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    secondaryText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitleText != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11.5,
                        height: 1.25,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (state.status == OfflineGuidanceStatus.locationError &&
                onRetryGps != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onRetryGps,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'Thử lại',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Coastal Heritage bottom dock for UC-13 BR-40 offline guidance.
/// Read-only: shows active target metrics, next stop advance, and read-only
/// stop selector sheet without exposing server-confirmed session mutations.
class OfflineGuidanceBottomSheet extends StatelessWidget {
  const OfflineGuidanceBottomSheet({
    required this.state,
    required this.onNextStop,
    required this.onOpenStopsSheet,
    super.key,
  });

  final OfflineGuidanceState state;
  final VoidCallback onNextStop;
  final VoidCallback onOpenStopsSheet;

  @override
  Widget build(BuildContext context) {
    final target = state.target;
    if (target == null) return const SizedBox.shrink();
    final palette = CoastalPalette.of(context);
    final isArrived = state.status == OfflineGuidanceStatus.arrived;

    final metaLine = switch (state.status) {
      OfflineGuidanceStatus.onRoute =>
        'Còn ${formatNavigationDistance(state.remainingDistanceMeters ?? 0)}'
            ' · khoảng ${formatNavigationDuration(state.remainingDurationSeconds ?? 0)}',
      OfflineGuidanceStatus.offRoute || OfflineGuidanceStatus.noSavedRoute =>
        'Đường chim bay ${formatNavigationDistance(state.straightLineMeters ?? 0)}'
            ' · hướng ${state.compassDirection ?? ''}',
      OfflineGuidanceStatus.arrived => 'Đã tới điểm dừng này',
      OfflineGuidanceStatus.waitingForPosition => 'Đang xác định khoảng cách…',
      OfflineGuidanceStatus.locationError => 'Không có tín hiệu GPS',
    };

    return Container(
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.secondary.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Điểm ${state.targetIndex + 1} / ${state.stops.length}',
                      style: TextStyle(
                        fontFamily: AppTypography.displayFont,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.softAccent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Chỉ dẫn ngoại tuyến',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: palette.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isArrived
                                ? palette.success
                                : palette.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: isArrived
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  )
                                : Text(
                                    '${state.targetIndex + 1}',
                                    style: TextStyle(
                                      color: palette.onPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Đang đến: ${target.name}',
                                style: TextStyle(
                                  fontFamily: AppTypography.displayFont,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: palette.ink,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                metaLine,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.secondary,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: OutlinedButton.icon(
                            onPressed: onOpenStopsSheet,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.ink,
                              backgroundColor: palette.canvas,
                              side: BorderSide(color: palette.border),
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            icon: const Icon(
                              Icons.format_list_bulleted_rounded,
                              size: 16,
                            ),
                            label: Text(
                              'Danh sách (${state.stops.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (state.hasNextStop) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 5,
                            child: FilledButton.icon(
                              onPressed: onNextStop,
                              style: FilledButton.styleFrom(
                                backgroundColor: palette.primary,
                                foregroundColor: palette.onPrimary,
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              icon: const Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                              ),
                              iconAlignment: IconAlignment.end,
                              label: const Text(
                                'Điểm tiếp theo',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: palette.secondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Ngoại tuyến — chỉ hướng dẫn đường, chưa ghi nhận tiến trình.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Read-only modal sheet listing all stops in the downloaded UC-16 package so
/// the Traveler can switch guidance target offline without server mutations.
Future<void> showOfflineStopsSheet(
  BuildContext context, {
  required OfflineGuidanceState state,
  required ValueChanged<int> onSelectStop,
}) {
  final palette = CoastalPalette.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: palette.canvas,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.68,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.secondary.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Các điểm trong gói ngoại tuyến',
                          style: TextStyle(
                            fontFamily: AppTypography.displayFont,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: palette.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Chọn điểm bất kỳ để xem chỉ dẫn (chỉ đọc, không ghi tiến trình)',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: Icon(Icons.close_rounded, color: palette.ink),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: state.stops.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final stop = state.stops[index];
                    final isCurrent = index == state.targetIndex;
                    return Material(
                      color: isCurrent ? palette.softAccent : palette.surface,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          onSelectStop(index);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isCurrent
                                  ? palette.primary
                                  : palette.border,
                              width: isCurrent ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: isCurrent
                                      ? palette.primary
                                      : palette.canvas,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isCurrent
                                        ? palette.primary
                                        : palette.border,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      color: isCurrent
                                          ? palette.onPrimary
                                          : palette.ink,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      stop.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: palette.ink,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      stop.leg != null
                                          ? '${formatNavigationDistance(stop.leg!.distanceMeters)} · '
                                                '${formatNavigationDuration(stop.leg!.durationSeconds)}'
                                          : 'Hướng dẫn theo đường chim bay',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: palette.secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: isCurrent
                                      ? palette.primary
                                      : palette.canvas,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  isCurrent ? 'Đang đến' : 'Dẫn đường',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: isCurrent
                                        ? palette.onPrimary
                                        : palette.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
