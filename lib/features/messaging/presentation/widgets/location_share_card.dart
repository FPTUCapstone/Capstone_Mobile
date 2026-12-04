import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/mapbox_static_map.dart';

/// Messenger-style live location card rendered inside a chat message tile.
/// Uses a lightweight Mapbox Static Image thumbnail (never a full MapWidget).
class LocationShareCard extends StatefulWidget {
  const LocationShareCard({
    super.key,
    required this.shareId,
    required this.messageId,
    required this.fallbackSenderName,
    required this.timeLabel,
    required this.onTap,
    this.repository,
    this.mapboxAccessToken,
  });

  final String shareId;
  final int messageId;
  final String fallbackSenderName;
  final String timeLabel;
  final VoidCallback onTap;
  final LocationShareRepository? repository;
  final String? mapboxAccessToken;

  @override
  State<LocationShareCard> createState() => _LocationShareCardState();
}

class _LocationShareCardState extends State<LocationShareCard> {
  Future<LocationShareSnapshot>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LocationShareCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shareId != widget.shareId ||
        oldWidget.repository != widget.repository) {
      _load();
    }
  }

  void _load() {
    final repo = widget.repository ?? locateOptional<LocationShareRepository>();
    _future = repo?.snapshot(widget.shareId);
  }

  String? _resolveToken() =>
      widget.mapboxAccessToken ??
      locateOptional<AppConfig>()?.mapboxAccessToken;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LocationShareSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final senderName = data?.senderName.trim().isNotEmpty == true
            ? data!.senderName
            : widget.fallbackSenderName;
        final isActive = data?.isActive ?? false;
        final staticUrl = data == null
            ? null
            : buildMapboxStaticMapUrl(
                latitude: data.latitude,
                longitude: data.longitude,
                accessToken: _resolveToken(),
              );

        return Card(
          key: Key('location_share_${widget.messageId}'),
          color: AppColors.cardBackground,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.line),
          ),
          child: InkWell(
            onTap: widget.onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 132,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (staticUrl != null)
                        Image.network(
                          staticUrl.toString(),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const _MapPreviewFallback(),
                        )
                      else
                        const _MapPreviewFallback(),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: isActive
                                ? AppColors.primary
                                : Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isActive
                                      ? Icons.my_location
                                      : Icons.location_on_outlined,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isActive
                                      ? 'Vị trí trực tiếp'
                                      : 'Vị trí đã chia sẻ',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        senderName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isActive
                            ? 'Đang chia sẻ · ${widget.timeLabel}'
                            : 'Đã chia sẻ · ${widget.timeLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Xem vị trí trực tiếp',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MapPreviewFallback extends StatelessWidget {
  const _MapPreviewFallback();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFE3EFEA), Color(0xFFD2E4DC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.location_on,
            color: AppColors.primary,
            size: 26,
          ),
        ),
      ),
    );
  }
}
