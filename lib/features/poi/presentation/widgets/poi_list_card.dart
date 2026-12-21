import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_image.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_status_and_rating.dart';

class PoiListCard extends StatelessWidget {
  const PoiListCard({
    required this.poi,
    required this.onTap,
    this.trailing,
    this.isFavorite,
    this.isFavoritePending = false,
    this.onToggleFavorite,
    this.onAddToItinerary,
    this.onNotInterested,
    super.key,
  });

  final PoiSummary poi;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool? isFavorite;
  final bool isFavoritePending;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onAddToItinerary;

  /// "Không quan tâm": shown only on a promoted place (it has a reason) that
  /// the traveler has not saved.
  final VoidCallback? onNotInterested;

  @override
  Widget build(BuildContext context) {
    final favorite = isFavorite ?? false;
    final reason = poi.recommendationReason?.trim();
    final canDismiss =
        onNotInterested != null &&
        reason != null &&
        reason.isNotEmpty &&
        !favorite;
    final effectiveTrailing =
        trailing ??
        (onToggleFavorite != null
            ? _QuickFavoriteButton(
                poiId: poi.id,
                poiName: poi.name,
                isFavorite: favorite,
                isPending: isFavoritePending,
                onPressed: onToggleFavorite!,
              )
            : null);
    return Semantics(
      button: true,
      label: 'Xem chi tiết ${poi.name}',
      child: Card(
        key: Key('poi-card-${poi.id}'),
        clipBehavior: Clip.antiAlias,
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: PoiPalette.line),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final imageSize = constraints.maxWidth < 300 ? 72.0 : 84.0;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox.square(
                        dimension: imageSize,
                        child: PoiImage(
                          url: poi.thumbnailUrl,
                          semanticLabel: 'Ảnh ${poi.name}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  poi.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: PoiPalette.navy,
                                        fontWeight: FontWeight.w700,
                                        height: 1.22,
                                      ),
                                ),
                              ),
                              if (effectiveTrailing != null) ...[
                                const SizedBox(width: 2),
                                effectiveTrailing,
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _Badge(label: poi.categoryName),
                              if (poi.distanceKm != null)
                                _Badge(
                                  label:
                                      '${poi.distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km',
                                  neutral: true,
                                ),
                            ],
                          ),
                          if (reason != null && reason.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              reason,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: PoiPalette.teal,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              PoiOpenStatus(isOpen: poi.isOpenNow),
                              PoiRating(
                                rating: poi.averageRating,
                                reviewCount: poi.reviewCount,
                              ),
                            ],
                          ),
                          if (onAddToItinerary != null || canDismiss) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                if (onAddToItinerary != null)
                                  OutlinedButton.icon(
                                    key: Key('poi-add-itinerary-${poi.id}'),
                                    onPressed: onAddToItinerary,
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 32),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      visualDensity: VisualDensity.compact,
                                      foregroundColor: PoiPalette.teal,
                                      side: const BorderSide(
                                        color: PoiPalette.line,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      textStyle: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 15,
                                    ),
                                    label: const Text('Lịch trình'),
                                  ),
                                if (canDismiss)
                                  TextButton.icon(
                                    key: Key('poi-not-interested-${poi.id}'),
                                    onPressed: onNotInterested,
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(0, 32),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      visualDensity: VisualDensity.compact,
                                      foregroundColor: PoiPalette.muted,
                                      textStyle: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    icon: const Icon(
                                      Icons.do_not_disturb_on_outlined,
                                      size: 15,
                                    ),
                                    label: Text(
                                      'Không quan tâm',
                                      semanticsLabel:
                                          'Không quan tâm ${poi.name}',
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickFavoriteButton extends StatelessWidget {
  const _QuickFavoriteButton({
    required this.poiId,
    required this.poiName,
    required this.isFavorite,
    required this.isPending,
    required this.onPressed,
  });

  final int poiId;
  final String poiName;
  final bool isFavorite;
  final bool isPending;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: isFavorite,
      label: isFavorite ? 'Bỏ yêu thích $poiName' : 'Yêu thích $poiName',
      child: IconButton(
        key: Key('poi-favorite-$poiId'),
        tooltip: isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
        onPressed: isPending ? null : onPressed,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        icon: isPending
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 21,
                color: isFavorite ? const Color(0xFFE11D48) : PoiPalette.muted,
              ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, this.neutral = false});

  final String label;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: neutral ? PoiPalette.background : PoiPalette.tealSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: neutral ? PoiPalette.navy : PoiPalette.teal,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
