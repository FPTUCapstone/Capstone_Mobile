import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/domain/entities/weather_safety_review.dart';
import 'package:trip_mate_mobile/features/operator_weather_safety/resources/operator_weather_safety_vi.dart';

/// Status as icon plus text inside one Coastal pill, never relying on colour alone.
class SafetyReviewStatusBadge extends StatelessWidget {
  const SafetyReviewStatusBadge({required this.status, super.key});

  final WeatherSafetyReviewStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final (icon, foreground, background) = switch (status) {
      WeatherSafetyReviewStatus.pendingAcknowledgement => (
        Icons.schedule_rounded,
        c.warning,
        c.warningContainer,
      ),
      WeatherSafetyReviewStatus.escalated => (
        Icons.priority_high_rounded,
        c.error,
        c.errorContainer,
      ),
      WeatherSafetyReviewStatus.acknowledged => (
        Icons.check_circle_outline,
        c.success,
        c.successContainer,
      ),
      WeatherSafetyReviewStatus.closed => (
        Icons.lock_outline,
        c.textSecondary,
        c.surfaceElevated,
      ),
      WeatherSafetyReviewStatus.unknown => (
        Icons.help_outline,
        c.textSecondary,
        c.surfaceElevated,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TripMateRadius.pill),
        border: Border.all(color: foreground.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              OperatorWeatherSafetyStringsVi.reviewStatus(status).toUpperCase(),
              style: TextStyle(
                fontFamily: AppTypography.uiFont,
                color: foreground,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
