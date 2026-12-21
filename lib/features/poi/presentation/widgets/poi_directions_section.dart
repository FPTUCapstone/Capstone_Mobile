import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_texts.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/navigation_formatters.dart';

/// "Khoảng cách đến đây" inside the location card: road distance, time and
/// arrival on foot and by motorbike or car. Information only, no live
/// guidance (21/12/2026 decision). Reads [PoiRoutePreviewCubit].
class PoiDirectionsSection extends StatelessWidget {
  const PoiDirectionsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PoiRoutePreviewCubit, PoiRoutePreviewState>(
      builder: (context, state) {
        final cubit = context.read<PoiRoutePreviewCubit>();
        final textTheme = Theme.of(context).textTheme;
        if (state.status == PoiRoutePreviewStatus.unavailable) {
          return const _Note(text: poiDirectionsUnavailableMessage);
        }
        return Column(
          key: const ValueKey('poi-directions-section'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Khoảng cách đến đây',
              style: textTheme.titleSmall?.copyWith(
                color: PoiPalette.navy,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            _PreviewStatus(state: state),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: state.isBusy ? null : cubit.preview,
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('Xem khoảng cách từ vị trí của tôi'),
            ),
            const SizedBox(height: 6),
            const _Note(text: poiDistanceFootnote),
          ],
        );
      },
    );
  }
}

class _PreviewStatus extends StatelessWidget {
  const _PreviewStatus({required this.state});

  final PoiRoutePreviewState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PoiRoutePreviewCubit>();
    switch (state.status) {
      case PoiRoutePreviewStatus.idle:
      case PoiRoutePreviewStatus.unavailable:
        return const SizedBox.shrink();
      case PoiRoutePreviewStatus.locating:
        return const _Note(text: 'Đang xác định vị trí của bạn…');
      case PoiRoutePreviewStatus.routing:
        return const _Note(text: 'Đang tính khoảng cách…');
      case PoiRoutePreviewStatus.ready:
        final both = poiTravelModes.every((m) => state.routeFor(m) != null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final mode in poiTravelModes) ...[
              _ModeRow(mode: mode, state: state),
              const SizedBox(height: 8),
            ],
            if (both)
              const _Note(
                text: 'Chạm một phương tiện để xem tuyến trên bản đồ.',
              ),
          ],
        );
      case PoiRoutePreviewStatus.far:
        final km = ((state.straightDistanceMeters ?? 0) / 1000).round();
        return _Note(
          text: 'Bạn đang cách điểm này khoảng $km km (đường chim bay).',
        );
      case PoiRoutePreviewStatus.permissionDenied:
        return _Problem(
          text: poiLocationPermissionMessage,
          action: 'Mở cài đặt',
          onAction: cubit.openSettings,
        );
      case PoiRoutePreviewStatus.serviceDisabled:
        return _Problem(
          text: poiLocationServiceOffMessage,
          action: 'Mở cài đặt vị trí',
          onAction: cubit.openSettings,
        );
      case PoiRoutePreviewStatus.locationUnavailable:
        return _Problem(
          text: poiLocationUnavailableMessage,
          action: 'Thử lại',
          onAction: cubit.preview,
        );
      case PoiRoutePreviewStatus.failure:
        return _Problem(
          text: poiRouteFailureMessage(state.failure),
          action: 'Thử lại',
          onAction: cubit.retry,
        );
    }
  }
}

/// One travel mode: distance · time and arrival, or why it has no route.
/// Tapping it draws its route on the map.
class _ModeRow extends StatelessWidget {
  const _ModeRow({required this.mode, required this.state});

  final TransportMode mode;
  final PoiRoutePreviewState state;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final route = state.routeFor(mode);
    final computedAt = state.computedAt;
    final selected = route != null && state.selected == mode;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      child: Material(
        key: ValueKey('poi-distance-${mode.name}'),
        color: selected ? PoiPalette.tealSoft : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? PoiPalette.tealDark : PoiPalette.line,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: route == null
              ? null
              : () => context.read<PoiRoutePreviewCubit>().select(mode),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  mode == TransportMode.walking
                      ? Icons.directions_walk
                      : Icons.two_wheeler,
                  color: PoiPalette.teal,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        poiTravelModeLabel(mode),
                        style: textTheme.labelLarge?.copyWith(
                          color: PoiPalette.navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (route != null) ...[
                        Text(
                          '${formatNavigationDistance(route.distanceMeters)} · '
                          '${formatNavigationDuration(route.durationSeconds)}',
                          style: textTheme.titleMedium?.copyWith(
                            color: PoiPalette.tealDark,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (computedAt != null)
                          Text(
                            'Nếu đi ngay, đến khoảng '
                            '${poiArrivalClock(computedAt, route.durationSeconds)}',
                            style: textTheme.bodySmall?.copyWith(
                              color: PoiPalette.muted,
                            ),
                          ),
                      ] else
                        Text(
                          poiRouteFailureMessage(state.failureFor(mode)),
                          style: textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF7A3E34),
                          ),
                        ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_circle,
                    size: 20,
                    color: PoiPalette.tealDark,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: PoiPalette.muted, height: 1.4),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({
    required this.text,
    required this.action,
    required this.onAction,
  });

  final String text;
  final String action;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: const Color(0xFF7A3E34),
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
        TextButton(onPressed: onAction, child: Text(action)),
      ],
    );
  }
}
