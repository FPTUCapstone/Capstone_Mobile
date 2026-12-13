import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/core/utils/trip_time_format.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/itinerary_stops.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';
import 'package:trip_mate_mobile/shared/widgets/poi_cover_image.dart';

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
    this.thumbnailUrl,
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
  final String? thumbnailUrl;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    final isRest = item.itemKind == ItineraryItemKind.rest;
    final isLunchBreak = ItineraryStops.isLunchBreak(item);
    final shift = shiftMinutes;
    final onAction = this.onAction;

    final markerColor = isRest
        ? palette.secondary
        : (isHighlighted || stopNumber == 1
              ? palette.accent
              : (item.isFood ? palette.accent : palette.primary));

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: (isHighlighted ? palette.accent : palette.ink).withValues(
              alpha: isHighlighted ? 0.14 : 0.06,
            ),
            blurRadius: isHighlighted ? 16 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: isHighlighted
            ? palette.accent.withValues(alpha: 0.06)
            : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: isHighlighted
              ? BorderSide(color: palette.accent, width: 1.5)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: isRest
              ? _buildCompactRestCard(
                  context: context,
                  palette: palette,
                  isLunchBreak: isLunchBreak,
                  shift: shift,
                  onAction: onAction,
                )
              : _buildPhotoVisitCard(
                  context: context,
                  palette: palette,
                  shift: shift,
                  onAction: onAction,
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

  Widget _buildPhotoVisitCard({
    required BuildContext context,
    required CoastalPalette palette,
    required int? shift,
    required ValueChanged<ItineraryStopAction>? onAction,
  }) {
    final categoryIcon = _categoryIcon(
      isLunchBreak: false,
      isRest: false,
      isFood: item.isFood,
      category: item.category,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 132,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PoiCoverImage(
                key:
                    (item.poiId != null &&
                        (item.thumbnailUrl?.trim().isNotEmpty ?? false))
                    ? Key('stop_thumbnail_${item.itemId}')
                    : null,
                name: item.poiName,
                extraContext: item.category,
                imageUrl: item.thumbnailUrl?.trim().isNotEmpty == true
                    ? item.thumbnailUrl
                    : thumbnailUrl,
                fallback: PoiCoverPlaceholder(
                  icon: categoryIcon,
                  bgColor: item.isFood ? palette.warningBg : palette.softAccent,
                  iconColor: item.isFood ? palette.accent : palette.primary,
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.42),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.56),
                    ],
                    stops: const [0.0, 0.46, 1.0],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    tripClock(item.plannedArrival),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: isHighlighted
                                          ? palette.accent
                                          : palette.primary,
                                    ),
                                  ),
                                  Text(
                                    ' – ${tripClock(item.plannedDeparture)}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: palette.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (actions.isNotEmpty && onAction != null)
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.48),
                              shape: BoxShape.circle,
                            ),
                            child: _stopActionsMenu(
                              iconColor: Colors.white,
                              onAction: onAction,
                            ),
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      children: [
                        if (item.isMandatory)
                          _StopPill(
                            label: 'Điểm bắt buộc',
                            bg: palette.accent,
                            fg: Colors.white,
                          )
                        else
                          _StopPill(
                            label: item.isFood ? 'Ẩm thực' : 'Điểm tham quan',
                            bg: Colors.black.withValues(alpha: 0.62),
                            fg: Colors.white,
                          ),
                        if (formatPoiCategoryVi(
                              item.category == null
                                  ? null
                                  : repairVietnameseMojibake(item.category!),
                            )
                            case final category?)
                          _StopPill(
                            label: category,
                            bg: Colors.black.withValues(alpha: 0.62),
                            fg: Colors.white,
                          ),
                        if (isDraft && item.addedByFill)
                          _DismissibleNewPill(
                            itemId: item.itemId,
                            bg: Colors.white.withValues(alpha: 0.92),
                            fg: palette.primary,
                            onDismiss: onDismissFill,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                repairVietnameseMojibake(item.poiName ?? 'Điểm tham quan'),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stopExplanationText(
                      friendlyExplanation: item.friendlyExplanation,
                      recommendationReason: item.recommendationReason,
                    ) ??
                    'Địa điểm gợi ý',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.secondary,
                  height: 1.38,
                ),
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
              if (shift != null && shift != 0) _buildShiftBadge(palette, shift),
              const SizedBox(height: 10),
              Divider(color: palette.border, height: 1),
              const SizedBox(height: 8),
              _buildStayMinutesRow(palette, isRest: false),
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      visitPriceLabel(item.estimatedCost, item.costKind),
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
          ),
        ),
      ],
    );
  }

  Widget _buildCompactRestCard({
    required BuildContext context,
    required CoastalPalette palette,
    required bool isLunchBreak,
    required int? shift,
    required ValueChanged<ItineraryStopAction>? onAction,
  }) {
    final categoryIcon = _categoryIcon(
      isLunchBreak: isLunchBreak,
      isRest: true,
      isFood: item.isFood,
      category: item.category,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.softAccent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${tripClock(item.plannedArrival)} – ${tripClock(item.plannedDeparture)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: palette.primary,
                        ),
                      ),
                    ),
                    _StopPill(
                      label: isLunchBreak
                          ? 'Nghỉ trưa — chưa chọn quán'
                          : 'Dừng nghỉ',
                      bg: palette.canvas,
                      fg: palette.secondary,
                    ),
                  ],
                ),
              ),
              if (actions.isNotEmpty && onAction != null)
                _stopActionsMenu(
                  iconColor: palette.secondary,
                  onAction: onAction,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isLunchBreak ? palette.warningBg : palette.canvas,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  categoryIcon,
                  size: 22,
                  color: isLunchBreak ? palette.accent : palette.secondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isLunchBreak ? 'Nghỉ ăn trưa' : 'Nghỉ ngơi',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isLunchBreak
                          ? 'Khoảng nghỉ ăn trưa dự kiến — chọn quán ăn gần đây nếu muốn'
                          : repairVietnameseMojibake(
                              item.poiName ??
                                  item.recommendationReason ??
                                  'Thời gian nghỉ',
                            ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.secondary,
                        height: 1.38,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isLunchBreak && onChooseFood != null) ...[
            const SizedBox(height: 8),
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
          if (shift != null && shift != 0) _buildShiftBadge(palette, shift),
          const SizedBox(height: 10),
          Divider(color: palette.border, height: 1),
          const SizedBox(height: 8),
          _buildStayMinutesRow(palette, isRest: true),
        ],
      ),
    );
  }

  Widget _stopActionsMenu({
    required Color iconColor,
    required ValueChanged<ItineraryStopAction> onAction,
  }) => PopupMenuButton<ItineraryStopAction>(
    tooltip: 'Tùy chọn cho ${item.poiName ?? 'địa điểm này'}',
    icon: Icon(Icons.more_horiz, size: 20, color: iconColor),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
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
  );

  Widget _buildShiftBadge(CoastalPalette palette, int shift) => Padding(
    padding: const EdgeInsets.only(top: 6),
    // The "⟲" glyph is decoration: screen readers hear "Giờ đến lùi 25 phút".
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
  );

  Widget _buildStayMinutesRow(CoastalPalette palette, {required bool isRest}) =>
      Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Thời gian dừng:',
            style: TextStyle(fontSize: 11, color: palette.secondary),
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
              value: stayMinutesText ?? '${item.stayDurationMinutes}',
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
      );

  static IconData _categoryIcon({
    required bool isLunchBreak,
    required bool isRest,
    required bool isFood,
    required String? category,
  }) {
    if (isLunchBreak || isFood) return Icons.restaurant_rounded;
    if (isRest) return Icons.coffee_rounded;
    final lower = (category ?? '').toLowerCase();
    if (lower.contains('beach') ||
        lower.contains('sea') ||
        lower.contains('biển')) {
      return Icons.beach_access_rounded;
    }
    if (lower.contains('museum') ||
        lower.contains('bảo tàng') ||
        lower.contains('art')) {
      return Icons.museum_rounded;
    }
    if (lower.contains('nature') ||
        lower.contains('natural') ||
        lower.contains('mountain') ||
        lower.contains('cave') ||
        lower.contains('park') ||
        lower.contains('thiên') ||
        lower.contains('động')) {
      return Icons.landscape_rounded;
    }
    if (lower.contains('culture') ||
        lower.contains('temple') ||
        lower.contains('pagoda') ||
        lower.contains('chùa') ||
        lower.contains('di sản')) {
      return Icons.temple_buddhist_rounded;
    }
    return Icons.place_rounded;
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
