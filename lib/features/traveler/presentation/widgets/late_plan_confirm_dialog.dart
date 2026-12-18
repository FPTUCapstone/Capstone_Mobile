import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';

enum LatePlanChoice { dropPlaces, switchToMotorbike, createAnyway }

/// Asks before creating a plan that would be back clearly after the chosen end
/// time (BUG-01). Closes with null when the Traveler goes back to the form.
final class LatePlanConfirmDialog extends StatelessWidget {
  const LatePlanConfirmDialog({
    required this.lateMinutes,
    required this.endTime,
    required this.dropNames,
    required this.canSwitchToMotorbike,
    super.key,
  });

  /// Null when the places do not even fit before midnight.
  final int? lateMinutes;

  /// "17:00".
  final String endTime;

  /// Places the server suggests to leave out; empty hides the offer.
  final List<String> dropNames;
  final bool canSwitchToMotorbike;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    final late = lateMinutes;
    final explanation = late == null
        ? 'Kể cả đi tới nửa đêm vẫn không đủ giờ, nên lịch sẽ phải bỏ bớt điểm '
              'và về trễ.'
        : 'Các điểm đã chọn cần nhiều thời gian hơn giờ kết thúc $endTime '
              'của bạn.';
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final secondaryStyle = OutlinedButton.styleFrom(
      foregroundColor: palette.ink,
      backgroundColor: palette.canvas,
      side: BorderSide(color: palette.border),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      shape: shape,
    );
    const buttonText = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
    void close(LatePlanChoice? choice) => Navigator.of(context).pop(choice);

    return Dialog(
      key: const Key('late_plan_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                late == null
                    ? 'Các điểm đã chọn không đi hết được trong ngày'
                    : 'Lịch này sẽ về trễ khoảng ${vietnameseDuration(late)}',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$explanation Bạn muốn làm gì?',
                style: TextStyle(
                  fontSize: 12.5,
                  color: palette.secondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (dropNames.isNotEmpty) ...[
                FilledButton(
                  key: const Key('late_plan_drop_button'),
                  onPressed: () => close(LatePlanChoice.dropPlaces),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    shape: shape,
                  ),
                  child: Text(
                    'Bỏ bớt ${dropNames.join(', ')} & tạo lịch',
                    textAlign: TextAlign.center,
                    style: buttonText,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (canSwitchToMotorbike) ...[
                OutlinedButton(
                  key: const Key('late_plan_motorbike_button'),
                  onPressed: () => close(LatePlanChoice.switchToMotorbike),
                  style: secondaryStyle,
                  child: const Text(
                    'Đổi sang xe máy & tạo lịch',
                    style: buttonText,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                key: const Key('late_plan_create_button'),
                onPressed: () => close(LatePlanChoice.createAnyway),
                style: secondaryStyle,
                child: const Text('Vẫn tạo lịch', style: buttonText),
              ),
              TextButton(
                onPressed: () => close(null),
                style: TextButton.styleFrom(foregroundColor: palette.secondary),
                child: const Text('Tự chỉnh sửa trên form', style: buttonText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
