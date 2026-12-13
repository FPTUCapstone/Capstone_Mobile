import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/core/utils/trip_time_format.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/itinerary_stops.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';

enum ItineraryStopAction { replace, remove, reviews }

/// One timeline entry of the itinerary detail page: numbered marker + connector,
/// time range, category/mandatory pills, explanation quote, price, shift badge,
/// and "⋯" actions menu.
final class ItineraryStopCard extends StatelessWidget {
  const ItineraryStopCard({
    required this.item,
    this.stopNumber,
    this.shiftMinutes,
    this.actions = const {},
    this.onAction,
    this.isHighlighted = false,
    this.showTimelineConnector = false,
    this.onTap,
    this.onOpenDetail,
    this.provenanceTag,
    this.riskText,
    this.isDraft = false,
    this.onDismissFill,
    this.stayMinutesText,
    this.stayEditEnabled = true,
    this.onStayMinutesChanged,
    this.onChooseFood,
    super.key,
  });

  final ItineraryDetailItem item;

  /// Number shown on the map marker of this stop.
  final int? stopNumber;

  /// Minutes the arrival moved in the last edit (positive = later).
  final int? shiftMinutes;
  final Set<ItineraryStopAction> actions;
  final ValueChanged<ItineraryStopAction>? onAction;
  final bool isHighlighted;
  final bool showTimelineConnector;
  final VoidCallback? onTap;
  final VoidCallback? onOpenDetail;
  final String? provenanceTag;

  /// TM-234: the pre-trip risk of this stop; shown as "Cần xem lại".
  final String? riskText;
  final bool isDraft;
  final VoidCallback? onDismissFill;
  final String? stayMinutesText;
  final bool stayEditEnabled;
  final ValueChanged<String>? onStayMinutesChanged;
  final VoidCallback? onChooseFood;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    final isRest = item.itemKind == ItineraryItemKind.rest;
    final isLunchBreak = ItineraryStops.isLunchBreak(item);
    final shift = shiftMinutes;
    final onAction = this.onAction;

    final markerColor = isRest
        ? palette.secondary
        : (item.isFood ? palette.accent : palette.primary);

    final card = Material(
      color: isHighlighted ? palette.softAccent : palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: isHighlighted ? palette.primary : palette.border,
          width: isHighlighted ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tripClock(item.plannedArrival),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                            Text(
                              ' – ${tripClock(item.plannedDeparture)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: palette.secondary,
                              ),
                            ),
                          ],
                        ),
                        if (item.isMandatory)
                          _StopPill(
                            label: 'Điểm bắt buộc',
                            bg: palette.softAccent,
                            fg: palette.primary,
                          )
                        else if (!isRest)
                          _StopPill(
                            label: item.isFood ? 'Ẩm thực' : 'Điểm tham quan',
                            bg: item.isFood
                                ? palette.warningBg
                                : palette.softAccent,
                            fg: item.isFood
                                ? palette.warningText
                                : palette.primary,
                          )
                        else
                          _StopPill(
                            label: isLunchBreak
                                ? 'Nghỉ trưa — chưa chọn quán'
                                : 'Dừng nghỉ',
                            bg: palette.canvas,
                            fg: palette.secondary,
                          ),
                        if (isDraft && item.addedByFill)
                          _DismissibleNewPill(
                            itemId: item.itemId,
                            bg: palette.softAccent,
                            fg: palette.primary,
                            onDismiss: onDismissFill,
                          ),
                        if (formatPoiCategoryVi(item.category)
                            case final category?)
                          _StopPill(
                            label: category,
                            bg: palette.canvas,
                            fg: palette.secondary,
                          ),
                      ],
                    ),
                  ),
                  if (actions.isNotEmpty && onAction != null)
                    PopupMenuButton<ItineraryStopAction>(
                      tooltip: 'Tùy chọn cho ${item.poiName ?? 'địa điểm này'}',
                      icon: Icon(
                        Icons.more_horiz,
                        size: 20,
                        color: palette.secondary,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onSelected: onAction,
                      itemBuilder: (_) => [
                        for (final action in ItineraryStopAction.values)
                          if (actions.contains(action))
                            PopupMenuItem(
                              value: action,
                              child: Text(switch (action) {
                                ItineraryStopAction.replace => 'Thay địa điểm',
                                ItineraryStopAction.remove => 'Bỏ khỏi lịch',
                                ItineraryStopAction.reviews => 'Xem đánh giá',
                              }),
                            ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item.poiId != null &&
                            (item.thumbnailUrl?.trim().isNotEmpty ?? false))
                          Image.network(
                            item.thumbnailUrl!.trim(),
                            key: Key('stop_thumbnail_${item.itemId}'),
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                            frameBuilder: (context, child, frame, _) => Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: child,
                              ),
                            ),
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isLunchBreak
                                    ? 'Nghỉ ăn trưa'
                                    : (isRest
                                          ? 'Nghỉ ngơi'
                                          : (item.poiName ?? 'Điểm tham quan')),
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: palette.ink,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.only(left: 8),
                                decoration: BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color: palette.border,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  isLunchBreak
                                      ? 'Khoảng nghỉ ăn trưa dự kiến — chọn quán ăn gần đây nếu muốn'
                                      : isRest
                                      ? (item.poiName ??
                                            item.recommendationReason ??
                                            'Thời gian nghỉ')
                                      : (stopExplanationText(
                                              friendlyExplanation:
                                                  item.friendlyExplanation,
                                              recommendationReason:
                                                  item.recommendationReason,
                                            ) ??
                                            'Địa điểm gợi ý'),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: palette.secondary,
                                        height: 1.38,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (item.isUnavailable) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Địa điểm này hiện không hoạt động.',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.error,
                        ),
                      ),
                    ],
                    if (riskText case final risk?) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Cần xem lại: $risk',
                        key: const Key('stop_pre_trip_risk'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.warningText,
                        ),
                      ),
                    ],
                    if (isLunchBreak && onChooseFood != null) ...[
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        key: Key('choose_food_${item.itemId}'),
                        onPressed: onChooseFood,
                        icon: const Icon(Icons.restaurant_menu, size: 15),
                        label: const Text('Chọn quán'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    if (shift != null && shift != 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        // The "⟲" glyph is decoration: screen readers hear
                        // "Giờ đến lùi 25 phút".
                        child: Semantics(
                          container: true,
                          label: shift > 0
                              ? 'Giờ đến lùi ${vietnameseDuration(shift)}'
                              : 'Giờ đến sớm ${vietnameseDuration(shift)}',
                          excludeSemantics: true,
                          child: Text(
                            shift > 0
                                ? '⟲ lùi ${vietnameseDuration(shift)}'
                                : '⟲ sớm ${vietnameseDuration(shift)}',
                            key: ValueKey('shift_badge_${item.itemId}'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: palette.accent,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Divider(color: palette.border, height: 1),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Thời gian dừng:',
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.secondary,
                          ),
                        ),
                        Text(
                          '${item.stayDurationMinutes} phút',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: palette.ink,
                          ),
                        ),
                        if (!isRest && onStayMinutesChanged != null)
                          _StayMinutesField(
                            fieldKey: Key('stay_minutes_input_${item.itemId}'),
                            value:
                                stayMinutesText ??
                                '${item.stayDurationMinutes}',
                            enabled: stayEditEnabled,
                            palette: palette,
                            onChanged: onStayMinutesChanged!,
                          ),
                        if (!isRest && provenanceTag != null)
                          _StopPill(
                            label: provenanceTag!,
                            bg: palette.softAccent,
                            fg: palette.primary,
                          ),
                      ],
                    ),
                    if (!isRest) ...[
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              visitPriceLabel(
                                item.estimatedCost,
                                item.costKind,
                              ),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: palette.secondary,
                              ),
                            ),
                          ),
                          if (onOpenDetail != null) ...[
                            const SizedBox(width: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: onOpenDetail,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Text(
                                  'Chi tiết địa điểm →',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: palette.primary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (stopNumber == null && !isRest && !showTimelineConnector) {
      return card;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: markerColor,
                    shape: BoxShape.circle,
                  ),
                  child: stopNumber != null
                      ? Text(
                          '$stopNumber',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.coffee_outlined,
                          size: 13,
                          color: Colors.white,
                        ),
                ),
                if (showTimelineConnector)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.only(top: 4),
                      color: palette.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: card),
        ],
      ),
    );
  }
}

final class _StopPill extends StatelessWidget {
  const _StopPill({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

final class _DismissibleNewPill extends StatelessWidget {
  const _DismissibleNewPill({
    required this.itemId,
    required this.bg,
    required this.fg,
    this.onDismiss,
  });

  final int itemId;
  final Color bg;
  final Color fg;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 7, right: 4, top: 2.5, bottom: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Mới',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
          if (onDismiss != null) ...[
            const SizedBox(width: 2),
            InkWell(
              key: Key('dismiss_fill_$itemId'),
              onTap: onDismiss,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(Icons.close, size: 12, color: fg),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

final class _StayMinutesField extends StatefulWidget {
  const _StayMinutesField({
    required this.fieldKey,
    required this.value,
    required this.enabled,
    required this.palette,
    required this.onChanged,
  });

  final Key fieldKey;
  final String value;
  final bool enabled;
  final CoastalPalette palette;
  final ValueChanged<String> onChanged;

  @override
  State<_StayMinutesField> createState() => _StayMinutesFieldState();
}

final class _StayMinutesFieldState extends State<_StayMinutesField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focusNode = FocusNode();

  @override
  void didUpdateWidget(covariant _StayMinutesField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus &&
        widget.value != _controller.text &&
        oldWidget.value != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: TextField(
        key: widget.fieldKey,
        controller: _controller,
        focusNode: _focusNode,
        enabled: widget.enabled,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: widget.palette.ink,
        ),
        decoration: InputDecoration(
          isDense: true,
          suffixText: 'p',
          suffixStyle: TextStyle(fontSize: 10, color: widget.palette.secondary),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 4,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: widget.palette.border),
          ),
        ),
        onChanged: widget.onChanged,
      ),
    );
  }
}
