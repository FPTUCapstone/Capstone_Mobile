import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/poi/domain/services/pedestrian_zones.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_detail_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_detail_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_navigation_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_navigation_state.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_detail_content_cards.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_section.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_directions_texts.dart';
import 'package:trip_mate_mobile/features/poi/presentation/widgets/poi_location_card.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/navigation_formatters.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/mapbox_navigation_map.dart';

/// Full-screen live guidance to one POI (Traveler). Reads [PoiNavigationCubit].
class PoiNavigationPage extends StatelessWidget {
  const PoiNavigationPage({
    required this.poiId,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.clock = DateTime.now,
    super.key,
  });

  final int poiId;
  final String name;
  final double latitude;
  final double longitude;
  final DateTime Function() clock;

  void _close(BuildContext context) {
    context.read<PoiNavigationCubit>().stop();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.poiDetail(poiId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final zone = findPedestrianZone(latitude, longitude);
    return BlocBuilder<PoiNavigationCubit, PoiNavigationState>(
      builder: (context, state) {
        return Scaffold(
          backgroundColor: PoiPalette.land,
          body: Stack(
            children: [
              Positioned.fill(child: _map(state)),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _GuidanceBanner(state: state, name: name),
                      ..._notes(state),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: _BottomPanel(
                  state: state,
                  name: name,
                  zone: zone,
                  clock: clock,
                  onClose: () => _close(context),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _map(PoiNavigationState state) {
    if (!PoiLocationMap.isMapboxReady) {
      return PoiLocationMap(
        name: name,
        latitude: latitude,
        longitude: longitude,
      );
    }
    return MapboxNavigationMap(
      // Not a UC-13 stop: a local stand-in so the shared map can pin the POI.
      items: [
        NavigationSessionItem(
          itemId: poiId,
          sequenceNo: 1,
          stopNumber: 1,
          poiId: poiId,
          poiName: name,
          latitude: latitude,
          longitude: longitude,
          plannedArrival: DateTime.utc(2000),
          plannedDeparture: DateTime.utc(2000),
          isMandatory: false,
          status: state.status == PoiNavigationStatus.arrived
              ? NavigationItemStatus.reached
              : NavigationItemStatus.pending,
          reachedAt: null,
          skippedAt: null,
        ),
      ],
      targetItemId: poiId,
      route: state.route,
      position: state.position,
      isOffRoute: state.isOffRoute,
      cameraPadding: const EdgeInsets.fromLTRB(32, 170, 32, 300),
    );
  }

  List<Widget> _notes(PoiNavigationState state) {
    if (state.status == PoiNavigationStatus.arrived) return const [];
    final notes = [
      if (state.isSignalLost) poiSignalLostMessage,
      if (state.isRerouting) 'Đang tính lại tuyến…',
      if (state.rerouteFailed) 'Chưa tính lại được tuyến. Vẫn giữ tuyến cũ.',
    ];
    return [
      for (final note in notes)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4E5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                note,
                style: const TextStyle(
                  color: Color(0xFF7A4A12),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
    ];
  }
}

class _GuidanceBanner extends StatelessWidget {
  const _GuidanceBanner({required this.state, required this.name});

  final PoiNavigationState state;
  final String name;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PoiNavigationCubit>();
    final maneuver = state.maneuver;
    final (
      IconData icon,
      String title,
      String? subtitle,
      Color color,
      List<(String, Future<void> Function())> actions,
    ) = switch (state.status) {
      PoiNavigationStatus.acquiring => (
        Icons.my_location,
        'Đang xác định vị trí của bạn…',
        null,
        PoiPalette.tealDark,
        const [],
      ),
      PoiNavigationStatus.routing => (
        Icons.alt_route,
        'Đang tìm đường…',
        null,
        PoiPalette.tealDark,
        const [],
      ),
      PoiNavigationStatus.permissionDenied => (
        Icons.location_disabled,
        poiLocationPermissionMessage,
        null,
        const Color(0xFF7A3E34),
        [('Mở cài đặt', cubit.openSettings), ('Thử lại', cubit.retry)],
      ),
      PoiNavigationStatus.serviceDisabled => (
        Icons.location_off,
        poiLocationServiceOffMessage,
        null,
        const Color(0xFF7A3E34),
        [('Mở cài đặt vị trí', cubit.openSettings), ('Thử lại', cubit.retry)],
      ),
      PoiNavigationStatus.failure => (
        Icons.cloud_off,
        poiRouteFailureMessage(state.failure),
        null,
        const Color(0xFF7A3E34),
        [('Thử lại', cubit.retry)],
      ),
      PoiNavigationStatus.arrived => (
        Icons.where_to_vote,
        'Bạn đã đến $name',
        null,
        PoiPalette.success,
        const [],
      ),
      PoiNavigationStatus.navigating when maneuver != null => (
        maneuverIcon(maneuver.direction),
        'Sau ${formatNavigationDistance(maneuver.distanceMeters.toDouble())}',
        maneuver.instruction,
        PoiPalette.tealDark,
        const [],
      ),
      PoiNavigationStatus.navigating => (
        Icons.navigation,
        'Đi theo tuyến đến $name',
        null,
        PoiPalette.tealDark,
        const [],
      ),
    };
    return Material(
      key: const ValueKey('poi-guidance-banner'),
      color: color,
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.white, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            height: 1.3,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (actions.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 4,
                  children: [
                    for (final (label, onPressed) in actions)
                      TextButton(
                        onPressed: onPressed,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        child: Text(label),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.state,
    required this.name,
    required this.zone,
    required this.clock,
    required this.onClose,
  });

  final PoiNavigationState state;
  final String name;
  final PedestrianZone? zone;
  final DateTime Function() clock;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PoiNavigationCubit>();
    final textTheme = Theme.of(context).textTheme;
    final arrived = state.status == PoiNavigationStatus.arrived;
    final distance = state.remainingDistanceMeters;
    final seconds = state.remainingDurationSeconds;
    final zone = state.mode == TransportMode.walking ? null : this.zone;
    String? summary;
    if (!arrived && distance != null && seconds != null) {
      final eta = clock().add(Duration(seconds: seconds.round())).toLocal();
      final clockText =
          '${eta.hour.toString().padLeft(2, '0')}:'
          '${eta.minute.toString().padLeft(2, '0')}';
      summary =
          '${formatNavigationDistance(distance)} · '
          '${formatNavigationDuration(seconds)} · Đến lúc $clockText';
    }
    return Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(
                  color: PoiPalette.navy,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (summary != null)
                Text(
                  summary,
                  key: const ValueKey('poi-guidance-summary'),
                  style: textTheme.bodyMedium?.copyWith(
                    color: PoiPalette.tealDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (!arrived) ...[
                const SizedBox(height: 10),
                PoiTravelModePicker(
                  mode: state.mode,
                  onChanged: cubit.changeMode,
                ),
                if (state.mode == TransportMode.motorbike) ...[
                  const SizedBox(height: 6),
                  Text(
                    poiMotorbikeNote,
                    style: textTheme.bodySmall?.copyWith(
                      color: PoiPalette.muted,
                    ),
                  ),
                ],
              ],
              if (zone != null) ...[
                const SizedBox(height: 8),
                PoiPedestrianZoneNotice(zone: zone),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onClose,
                style: FilledButton.styleFrom(
                  backgroundColor: arrived
                      ? PoiPalette.tealDark
                      : const Color(0xFF7A3E34),
                  foregroundColor: Colors.white,
                ),
                child: Text(arrived ? 'Xong' : 'Kết thúc'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Route entry for `/traveler/pois/:id/navigate`: uses the POI handed over by
/// the detail screen, or loads it (after sign-in or from a link).
class PoiNavigationEntry extends StatelessWidget {
  const PoiNavigationEntry({
    required this.poiId,
    required this.mode,
    this.detail,
    super.key,
  });

  final int poiId;
  final TransportMode mode;
  final PoiDetail? detail;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    if (detail != null) return _guidance(detail);
    return BlocProvider<PoiDetailCubit>(
      create: (_) => serviceLocator<PoiDetailCubit>()..load('$poiId'),
      child: BlocBuilder<PoiDetailCubit, PoiDetailState>(
        builder: (context, state) => switch (state.status) {
          PoiDetailStatus.success => _guidance(state.detail!),
          PoiDetailStatus.initial || PoiDetailStatus.loading => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          _ => Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  state.failure?.message ?? 'Không tìm thấy địa điểm.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        },
      ),
    );
  }

  Widget _guidance(PoiDetail detail) {
    return BlocProvider<PoiNavigationCubit>(
      create: (_) => serviceLocator<PoiNavigationCubit>(
        param1: NavigationCoordinate(
          latitude: detail.latitude,
          longitude: detail.longitude,
        ),
        param2: mode,
      )..start(),
      child: PoiNavigationPage(
        poiId: detail.id,
        name: detail.name,
        latitude: detail.latitude,
        longitude: detail.longitude,
      ),
    );
  }
}
