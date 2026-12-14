import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/trip_alert.dart';

class TripAlertBanner extends StatelessWidget {
  const TripAlertBanner({
    super.key,
    required this.alert,
    required this.onDismiss,
    this.onOpen,
    this.onReviewReroute,
    this.onConfirmArrival,
    this.onDepartStop,
    this.onSkipAffectedStop,
  });

  final TripAlert alert;
  final VoidCallback onDismiss;
  final VoidCallback? onOpen;
  final VoidCallback? onReviewReroute;
  final VoidCallback? onConfirmArrival;
  final VoidCallback? onDepartStop;
  final VoidCallback? onSkipAffectedStop;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    final (
      accentColor,
      bgColor,
      borderColor,
      icon,
      severityLabel,
    ) = switch (alert.severity) {
      AlertSeverity.critical => (
        palette.error,
        palette.errorBg,
        palette.error.withValues(alpha: 0.35),
        Icons.warning_amber_rounded,
        'CẢNH BÁO KHẨN',
      ),
      AlertSeverity.warning => (
        palette.warningText,
        palette.warningBg,
        palette.warningBorder,
        Icons.schedule_rounded,
        alert.isOverstay ? 'CẢNH BÁO · QUÁ GIỜ DỪNG' : 'CẢNH BÁO',
      ),
      AlertSeverity.info => (
        palette.primary,
        palette.softAccent,
        palette.border,
        Icons.info_outline_rounded,
        'THÔNG BÁO',
      ),
    };

    final Widget? primaryAction = _buildPrimaryAction(
      palette: palette,
      accentColor: accentColor,
      borderColor: borderColor,
    );

    return Semantics(
      container: true,
      label: '$severityLabel: ${alert.title}. ${alert.description}',
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 1),
          boxShadow: [
            BoxShadow(
              color: palette.ink.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onOpen,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 4, color: accentColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, color: accentColor, size: 16),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  alert.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: palette.ink,
                                        height: 1.2,
                                      ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  alert.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        fontSize: 11.5,
                                        color: palette.ink.withValues(
                                          alpha: 0.82,
                                        ),
                                        height: 1.2,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          if (primaryAction != null) ...[
                            const SizedBox(width: 6),
                            primaryAction,
                          ],
                          IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: palette.ink,
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 30,
                              height: 30,
                            ),
                            tooltip: 'Đóng cảnh báo',
                            onPressed: onDismiss,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _buildPrimaryAction({
    required CoastalPalette palette,
    required Color accentColor,
    required Color borderColor,
  }) {
    final filledStyle = FilledButton.styleFrom(
      backgroundColor: alert.severity == AlertSeverity.critical
          ? accentColor
          : palette.primary,
      foregroundColor: palette.onPrimary,
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
    );
    final outlinedStyle = OutlinedButton.styleFrom(
      foregroundColor: accentColor,
      backgroundColor: palette.surface.withValues(alpha: 0.85),
      side: BorderSide(color: borderColor),
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
    );

    if (alert.rerouteProposalAvailable && onReviewReroute != null) {
      return FilledButton(
        onPressed: onReviewReroute,
        style: filledStyle,
        child: const Text('Đổi tuyến'),
      );
    }
    if (!alert.isResolved && alert.isOverstay && onDepartStop != null) {
      return FilledButton(
        onPressed: onDepartStop,
        style: filledStyle,
        child: const Text('Rời điểm ngay'),
      );
    }
    if (!alert.isResolved &&
        alert.messageCode == 'trip_alert.severe_weather' &&
        alert.canSkipAffectedStop &&
        onSkipAffectedStop != null) {
      return OutlinedButton(
        onPressed: onSkipAffectedStop,
        style: outlinedStyle,
        child: const Text('Bỏ qua điểm này'),
      );
    }
    if (!alert.isResolved &&
        alert.type == TripAlertType.delay &&
        !alert.isOverstay &&
        onConfirmArrival != null) {
      return FilledButton(
        onPressed: onConfirmArrival,
        style: filledStyle,
        child: const Text('Đã đến'),
      );
    }
    if (onOpen != null) {
      return OutlinedButton(
        onPressed: onOpen,
        style: outlinedStyle.copyWith(
          foregroundColor: WidgetStatePropertyAll(palette.ink),
        ),
        child: const Text('Xem'),
      );
    }
    return null;
  }
}
