import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/poi/domain/services/pedestrian_zones.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_route_preview_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_detail_content_cards.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_texts.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/navigation_formatters.dart';

/// Who may open live guidance from the POI screen.
enum PoiNavigationAccess {
  /// A Traveler opens the guidance screen.
  start,

  /// A guest signs in first, then comes back to the guidance screen.
  signIn,

  /// A Tour Operator: no guidance button.
  none,
}

/// "Chỉ đường đến đây" inside the location card: travel mode, route preview
/// for everyone, and the live guidance button. Reads [PoiRoutePreviewCubit].
class PoiDirectionsSection extends StatelessWidget {
  const PoiDirectionsSection({
    required this.navigationAccess,
    required this.onStartNavigation,
    this.pedestrianZone,
    super.key,
  });

  final PoiNavigationAccess navigationAccess;

  /// Opens guidance with the selected mode (sign-in first for a guest).
  final ValueChanged<TransportMode> onStartNavigation;
  final PedestrianZone? pedestrianZone;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PoiRoutePreviewCubit, PoiRoutePreviewState>(
      builder: (context, state) {
        final cubit = context.read<PoiRoutePreviewCubit>();
        final textTheme = Theme.of(context).textTheme;
        if (state.status == PoiRoutePreviewStatus.unavailable) {
          return _Note(text: poiDirectionsUnavailableMessage);
        }
        final zone = state.mode == TransportMode.walking
            ? null
            : pedestrianZone;
        return Column(
          key: const ValueKey('poi-directions-section'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Chỉ đường đến đây',
              style: textTheme.titleSmall?.copyWith(
                color: PoiPalette.navy,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            PoiTravelModePicker(
              mode: state.mode,
              onChanged: state.isBusy && state.origin == null
                  ? null
                  : cubit.changeMode,
            ),
            if (state.mode == TransportMode.motorbike) ...[
              const SizedBox(height: 6),
              _Note(text: poiMotorbikeNote),
            ],
            if (zone != null) ...[
              const SizedBox(height: 8),
              PoiPedestrianZoneNotice(zone: zone),
            ],
            const SizedBox(height: 8),
            _PreviewStatus(state: state),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: state.isBusy ? null : cubit.preview,
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('Xem tuyến từ vị trí của tôi'),
            ),
            if (navigationAccess != PoiNavigationAccess.none) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => onStartNavigation(state.mode),
                style: FilledButton.styleFrom(
                  backgroundColor: PoiPalette.tealDark,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.navigation_outlined, size: 18),
                label: const Text('Bắt đầu dẫn đường'),
              ),
              if (navigationAccess == PoiNavigationAccess.signIn) ...[
                const SizedBox(height: 4),
                Text(
                  'Cần đăng nhập để bắt đầu dẫn đường.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(color: PoiPalette.muted),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

/// Đi bộ / Xe máy / Ô tô.
class PoiTravelModePicker extends StatelessWidget {
  const PoiTravelModePicker({
    required this.mode,
    required this.onChanged,
    super.key,
  });

  final TransportMode mode;
  final ValueChanged<TransportMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return SegmentedButton<TransportMode>(
      showSelectedIcon: false,
      segments: [
        for (final item in poiTravelModes)
          ButtonSegment(
            value: item,
            label: Text(poiTravelModeLabel(item)),
            icon: Icon(switch (item) {
              TransportMode.walking => Icons.directions_walk,
              TransportMode.motorbike => Icons.two_wheeler,
              _ => Icons.directions_car,
            }, size: 18),
          ),
      ],
      selected: {mode},
      onSelectionChanged: onChanged == null
          ? null
          : (selection) => onChanged(selection.first),
    );
  }
}

class _PreviewStatus extends StatelessWidget {
  const _PreviewStatus({required this.state});

  final PoiRoutePreviewState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PoiRoutePreviewCubit>();
    final textTheme = Theme.of(context).textTheme;
    final route = state.route;
    switch (state.status) {
      case PoiRoutePreviewStatus.idle:
      case PoiRoutePreviewStatus.unavailable:
        return const SizedBox.shrink();
      case PoiRoutePreviewStatus.locating:
        return const _Note(text: 'Đang xác định vị trí của bạn…');
      case PoiRoutePreviewStatus.routing:
        return const _Note(text: 'Đang tìm đường…');
      case PoiRoutePreviewStatus.ready when route != null:
        return Text(
          '${formatNavigationDistance(route.distanceMeters)} · '
          '${formatNavigationDuration(route.durationSeconds)} '
          '(${poiTravelModeLabel(state.mode).toLowerCase()})',
          key: const ValueKey('poi-route-summary'),
          style: textTheme.titleMedium?.copyWith(
            color: PoiPalette.tealDark,
            fontWeight: FontWeight.w800,
          ),
        );
      case PoiRoutePreviewStatus.ready:
        return const SizedBox.shrink();
      case PoiRoutePreviewStatus.far:
        final km = ((state.straightDistanceMeters ?? 0) / 1000).round();
        return _Note(text: 'Bạn đang cách điểm này khoảng $km km.');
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
