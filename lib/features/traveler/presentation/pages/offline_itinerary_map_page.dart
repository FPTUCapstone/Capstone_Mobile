import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/offline_trip_manifest.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/offline_trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/live_offline_package_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/offline_guidance_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/navigation_formatters.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/offline_guidance_panel.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_map.dart';
import 'package:trip_mate_mobile/features/traveler/resources/offline_ui_text.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_empty_state.dart';

class OfflineItineraryMapPage extends StatefulWidget {
  const OfflineItineraryMapPage({
    required this.itineraryId,
    this.repository,
    this.locationTracker,
    this.mapBuilder,
    this.startGuidance = false,
    this.clock,
    this.onRetryOnline,
    super.key,
  });

  final int itineraryId;
  final OfflineTripRepository? repository;
  final NavigationLocationTracker? locationTracker;
  final Widget Function(BuildContext, OfflineTripManifest, bool showLocation)?
  mapBuilder;

  /// UC-13 BR-40: opened from a failed online start or "Dẫn đường ngoại tuyến".
  final bool startGuidance;
  final DateTime Function()? clock;

  /// When embedded directly inside [ActiveTripPage] offline, allows retrying
  /// the online server-authoritative navigation session once signal returns.
  final VoidCallback? onRetryOnline;

  @override
  State<OfflineItineraryMapPage> createState() =>
      _OfflineItineraryMapPageState();
}

class _OfflineItineraryMapPageState extends State<OfflineItineraryMapPage> {
  bool _showLocation = false;
  bool _checkingLocation = false;
  String? _locationMessage;
  late bool _guiding = widget.startGuidance;

  NavigationLocationTracker? get _tracker =>
      widget.locationTracker ?? locateOptional<NavigationLocationTracker>();

  @override
  void initState() {
    super.initState();
    if (widget.startGuidance) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _requestLocation());
    }
  }

  void _startGuidance() {
    setState(() => _guiding = true);
    if (!_showLocation) {
      unawaited(_requestLocation());
    }
  }

  Future<void> _requestLocation() async {
    if (_checkingLocation) return;
    setState(() {
      _checkingLocation = true;
    });
    try {
      final tracker = _tracker;
      final access = tracker == null
          ? NavigationLocationAccess.denied
          : await tracker.ensureAccess();
      if (!mounted) return;
      setState(() {
        _showLocation = access == NavigationLocationAccess.granted;
        _locationMessage = _showLocation ? null : OfflineUiText.gpsDenied;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _locationMessage = OfflineUiText.gpsDenied;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _checkingLocation = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final repo = widget.repository ?? locateOptional<OfflineTripRepository>();
    if (repo == null) {
      return Scaffold(
        backgroundColor: c.canvas,
        appBar: const AppCoastalAppBar(title: 'Bản đồ ngoại tuyến'),
        body: const AppEmptyState(
          icon: Icons.map_outlined,
          title: OfflineUiText.loadError,
        ),
      );
    }
    return BlocProvider(
      create: (_) => LiveOfflinePackageCubit(
        repo,
        itineraryId: widget.itineraryId,
        networkInfo: locateOptional<NetworkInfo>(),
      )..load(),
      child: BlocBuilder<LiveOfflinePackageCubit, LiveOfflinePackageState>(
        builder: (context, state) {
          final manifest = state.manifest;
          final readable =
              manifest != null &&
              !manifest.locked &&
              manifest.mapResourcesAvailable;

          if (state.isLoading || !readable) {
            return Scaffold(
              backgroundColor: c.canvas,
              appBar: const AppCoastalAppBar(title: 'Bản đồ ngoại tuyến'),
              body: state.isLoading
                  ? Center(child: CircularProgressIndicator(color: c.brandTeal))
                  : AppEmptyState(
                      icon: manifest?.locked == true
                          ? Icons.lock_outline
                          : Icons.map_outlined,
                      title: manifest?.locked == true
                          ? OfflineUiText.locked
                          : state.error ?? OfflineUiText.missing,
                    ),
            );
          }

          return _OfflineNavigationScaffold(
            key: ValueKey('offline-shell-${manifest.generation}'),
            manifest: manifest,
            guiding: _guiding,
            showLocation: _showLocation,
            checkingLocation: _checkingLocation,
            locationMessage: _locationMessage,
            tracker: _tracker,
            clock: widget.clock,
            mapBuilder: widget.mapBuilder,
            onStartGuidance: _startGuidance,
            onRequestLocation: _requestLocation,
            onRetryOnline: widget.onRetryOnline,
          );
        },
      ),
    );
  }
}

/// Unified Coastal Heritage full-bleed offline map + navigation HUD.
/// Matches `ActiveTripPage` visual design while staying strictly read-only
/// (BR-40: zero server-confirmed session mutations).
class _OfflineNavigationScaffold extends StatefulWidget {
  const _OfflineNavigationScaffold({
    required this.manifest,
    required this.guiding,
    required this.showLocation,
    required this.checkingLocation,
    required this.locationMessage,
    required this.tracker,
    required this.clock,
    required this.mapBuilder,
    required this.onStartGuidance,
    required this.onRequestLocation,
    required this.onRetryOnline,
    super.key,
  });

  final OfflineTripManifest manifest;
  final bool guiding;
  final bool showLocation;
  final bool checkingLocation;
  final String? locationMessage;
  final NavigationLocationTracker? tracker;
  final DateTime Function()? clock;
  final Widget Function(BuildContext, OfflineTripManifest, bool showLocation)?
  mapBuilder;
  final VoidCallback onStartGuidance;
  final Future<void> Function() onRequestLocation;
  final VoidCallback? onRetryOnline;

  @override
  State<_OfflineNavigationScaffold> createState() =>
      _OfflineNavigationScaffoldState();
}

class _OfflineNavigationScaffoldState
    extends State<_OfflineNavigationScaffold> {
  final _mapKey = GlobalKey<TripMapState>();
  OfflineGuidanceCubit? _guidanceCubit;
  StreamSubscription<NavigationPosition>? _positionSub;

  bool get _isGuidanceActive =>
      widget.guiding && widget.showLocation && widget.tracker != null;

  @override
  void initState() {
    super.initState();
    if (_isGuidanceActive) {
      _startGuidanceSession();
    }
  }

  @override
  void didUpdateWidget(covariant _OfflineNavigationScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasActive = _guidanceCubit != null;
    if (_isGuidanceActive && !wasActive) {
      _startGuidanceSession();
    } else if (!_isGuidanceActive && wasActive) {
      _stopGuidanceSession();
    }
  }

  void _startGuidanceSession() {
    _stopGuidanceSession();
    final cubit = OfflineGuidanceCubit(
      snapshot: widget.manifest.snapshot,
      clock: widget.clock,
    );
    _guidanceCubit = cubit;
    _subscribePositions(cubit);
  }

  void _subscribePositions(OfflineGuidanceCubit cubit) {
    unawaited(_positionSub?.cancel());
    final tracker = widget.tracker;
    if (tracker == null) return;
    _positionSub = tracker.watchPosition().listen(
      cubit.updatePosition,
      onError: (Object _) => cubit.reportLocationError(),
    );
  }

  void _retryGpsStream() {
    final cubit = _guidanceCubit;
    if (cubit == null) {
      unawaited(widget.onRequestLocation());
      return;
    }
    _subscribePositions(cubit);
  }

  void _stopGuidanceSession() {
    unawaited(_positionSub?.cancel());
    _positionSub = null;
    unawaited(_guidanceCubit?.close());
    _guidanceCubit = null;
  }

  @override
  void dispose() {
    _stopGuidanceSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _guidanceCubit;
    if (cubit == null) {
      return _buildScaffold(context, null);
    }
    return BlocBuilder<OfflineGuidanceCubit, OfflineGuidanceState>(
      bloc: cubit,
      builder: (context, guidanceState) =>
          _buildScaffold(context, guidanceState),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    OfflineGuidanceState? guidanceState,
  ) {
    final palette = CoastalPalette.of(context);
    final manifest = widget.manifest;
    final stopCount =
        guidanceState?.stops.length ?? manifest.snapshot.pois.length;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child:
                widget.mapBuilder?.call(
                  context,
                  manifest,
                  widget.showLocation,
                ) ??
                _buildTripMap(palette, manifest, guidanceState),
          ),
          // Top floating Coastal Heritage header + maneuver card / notices.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _OfflineTopHeaderBar(
                    title: manifest.title,
                    version: manifest.version,
                    stopCount: stopCount,
                    showStartGuidanceButton: !widget.guiding,
                    onBack: () => Navigator.of(context).maybePop(),
                    onStartGuidance: widget.onStartGuidance,
                    onRetryOnline: widget.onRetryOnline,
                  ),
                  if (widget.locationMessage != null)
                    _OfflineNoticeCard(
                      message: widget.locationMessage!,
                      onRetry: widget.checkingLocation
                          ? null
                          : () => unawaited(widget.onRequestLocation()),
                    ),
                  if (guidanceState != null)
                    OfflineGuidanceManeuverBanner(
                      state: guidanceState,
                      onRetryGps: _retryGpsStream,
                    ),
                ],
              ),
            ),
          ),
          // Floating map FABs + Coastal Heritage bottom sheet.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                    right: AppSpacing.md,
                    bottom: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.mapBuilder == null) ...[
                        _OfflineFloatingMapButton(
                          icon: Icons.open_in_full_rounded,
                          tooltip: 'Xem toàn tuyến',
                          onPressed: () =>
                              unawaited(_mapKey.currentState?.fitAll()),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _OfflineFloatingMapButton(
                        icon: Icons.my_location_rounded,
                        tooltip: 'Vị trí của tôi',
                        onPressed: widget.checkingLocation
                            ? null
                            : () {
                                if (widget.showLocation) {
                                  _mapKey.currentState?.recenter();
                                } else {
                                  unawaited(widget.onRequestLocation());
                                }
                              },
                      ),
                    ],
                  ),
                ),
                if (guidanceState != null && _guidanceCubit != null)
                  OfflineGuidanceBottomSheet(
                    state: guidanceState,
                    onNextStop: () => _guidanceCubit!.nextStop(),
                    onOpenStopsSheet: () => unawaited(
                      showOfflineStopsSheet(
                        context,
                        state: guidanceState,
                        onSelectStop: (index) {
                          _guidanceCubit!.selectStop(index);
                          final stops = _guidanceCubit!.state.stops;
                          if (index >= 0 && index < stops.length) {
                            unawaited(
                              _mapKey.currentState?.focus(
                                stops[index].coordinate,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  )
                else if (!widget.guiding)
                  _OfflineBrowseBottomBar(
                    stopCount: stopCount,
                    onStartGuidance: widget.onStartGuidance,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTripMap(
    CoastalPalette palette,
    OfflineTripManifest manifest,
    OfflineGuidanceState? guidanceState,
  ) {
    final isFollowing = widget.guiding && widget.showLocation;
    final markers = _buildMarkers(palette, manifest, guidanceState);
    final lines = _buildLines(palette, manifest, guidanceState);
    final initialFocus =
        guidanceState?.target?.coordinate ?? offlineMapInitialFocus(manifest);

    return KeyedSubtree(
      key: ValueKey(
        'offline-map-${manifest.generation}-${widget.showLocation}',
      ),
      child: TripMap(
        key: _mapKey,
        styleUri: manifest.styleUri,
        initialFocus: initialFocus,
        camera: isFollowing
            ? TripMapCamera.followPuck
            : TripMapCamera.fitMarkers,
        fitPadding: const EdgeInsets.fromLTRB(48, 190, 48, 280),
        showUserLocation: widget.showLocation,
        mapWidgetKey: const ValueKey('offline-itinerary-map'),
        markers: markers,
        lines: lines,
      ),
    );
  }

  List<TripMapMarker> _buildMarkers(
    CoastalPalette palette,
    OfflineTripManifest manifest,
    OfflineGuidanceState? guidanceState,
  ) {
    if (guidanceState != null && guidanceState.stops.isNotEmpty) {
      final targetIdx = guidanceState.targetIndex;
      final isArrived = guidanceState.status == OfflineGuidanceStatus.arrived;
      return [
        for (var i = 0; i < guidanceState.stops.length; i++)
          TripMapMarker(
            id: i + 1,
            coordinate: guidanceState.stops[i].coordinate,
            label: '${i + 1}. ${guidanceState.stops[i].name}',
            badge: i == targetIdx && isArrived ? '✓' : '${i + 1}',
            highlighted: i == targetIdx,
            radius: i == targetIdx ? 12 : 9,
            color: i == targetIdx
                ? (isArrived ? palette.success : palette.primary)
                : palette.secondary,
          ),
      ];
    }

    return [
      for (var i = 0; i < manifest.snapshot.pois.length; i++)
        TripMapMarker(
          id: manifest.snapshot.pois[i].id,
          coordinate: NavigationCoordinate(
            latitude: manifest.snapshot.pois[i].latitude,
            longitude: manifest.snapshot.pois[i].longitude,
          ),
          label: '${i + 1}. ${manifest.snapshot.pois[i].name}',
          badge: '${i + 1}',
          color: palette.primary,
        ),
    ];
  }

  List<TripMapLine> _buildLines(
    CoastalPalette palette,
    OfflineTripManifest manifest,
    OfflineGuidanceState? guidanceState,
  ) {
    final activeLeg = guidanceState?.target?.leg;
    if (activeLeg != null && activeLeg.geometry.length >= 2) {
      return [
        for (final route in manifest.snapshot.routes)
          if (route != activeLeg && route.geometry.length >= 2)
            TripMapLine(
              points: route.geometry,
              color: palette.secondary,
              width: 4,
              opacity: 0.35,
            ),
        TripMapLine(
          points: activeLeg.geometry,
          color: palette.primary,
          width: 6.5,
          opacity: 0.96,
          casingColor: Colors.white,
          casingWidth: 10,
        ),
      ];
    }

    return [
      for (final route in manifest.snapshot.routes)
        if (route.geometry.length >= 2)
          TripMapLine(
            points: route.geometry,
            color: palette.primary,
            width: 5.5,
            opacity: 0.9,
            casingColor: Colors.white,
            casingWidth: 9,
          ),
    ];
  }
}

class _OfflineTopHeaderBar extends StatelessWidget {
  const _OfflineTopHeaderBar({
    required this.title,
    required this.version,
    required this.stopCount,
    required this.showStartGuidanceButton,
    required this.onBack,
    required this.onStartGuidance,
    required this.onRetryOnline,
  });

  final String title;
  final int version;
  final int stopCount;
  final bool showStartGuidanceButton;
  final VoidCallback onBack;
  final VoidCallback onStartGuidance;
  final VoidCallback? onRetryOnline;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.1),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Material(
            color: palette.canvas,
            shape: const CircleBorder(),
            child: IconButton(
              icon: Icon(
                Icons.arrow_back_rounded,
                color: palette.ink,
                size: 20,
              ),
              tooltip: 'Quay lại',
              constraints: const BoxConstraints.tightFor(width: 38, height: 38),
              padding: EdgeInsets.zero,
              onPressed: onBack,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  friendlyTripTitle(title),
                  style: TextStyle(
                    fontFamily: AppTypography.displayFont,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                    fontSize: 14.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  stopCount > 0
                      ? 'v$version · $stopCount điểm'
                      : 'v$version · Bản đồ ngoại tuyến',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.secondary,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: palette.warningBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: palette.warningText,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'Ngoại tuyến',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: palette.warningText,
                  ),
                ),
              ],
            ),
          ),
          if (onRetryOnline != null) ...[
            const SizedBox(width: 6),
            Material(
              color: palette.canvas,
              shape: const CircleBorder(),
              child: IconButton(
                icon: Icon(Icons.refresh_rounded, color: palette.ink, size: 20),
                tooltip: 'Thử kết nối lại',
                constraints: const BoxConstraints.tightFor(
                  width: 38,
                  height: 38,
                ),
                padding: EdgeInsets.zero,
                onPressed: onRetryOnline,
              ),
            ),
          ] else if (showStartGuidanceButton) ...[
            const SizedBox(width: 6),
            Material(
              color: palette.softAccent,
              shape: const CircleBorder(),
              child: IconButton(
                icon: Icon(
                  Icons.navigation_outlined,
                  color: palette.primary,
                  size: 20,
                ),
                tooltip: 'Dẫn đường ngoại tuyến',
                constraints: const BoxConstraints.tightFor(
                  width: 38,
                  height: 38,
                ),
                padding: EdgeInsets.zero,
                onPressed: onStartGuidance,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OfflineNoticeCard extends StatelessWidget {
  const _OfflineNoticeCard({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.warningText.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            Icons.location_disabled_rounded,
            color: palette.warningText,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: palette.ink, height: 1.35),
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 6),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: palette.primary,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Thử lại'),
            ),
          ],
        ],
      ),
    );
  }
}

class _OfflineBrowseBottomBar extends StatelessWidget {
  const _OfflineBrowseBottomBar({
    required this.stopCount,
    required this.onStartGuidance,
  });

  final int stopCount;
  final VoidCallback onStartGuidance;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.secondary.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.offline_bolt_outlined,
                    size: 16,
                    color: palette.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Bản đồ chỉ dùng trong vùng đã tải ($stopCount điểm). Tuyến lưu sẵn, không tự tính lại khi mất mạng.',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.secondary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: onStartGuidance,
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  minimumSize: const Size.fromHeight(44),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.navigation_rounded, size: 18),
                label: const Text('Bắt đầu dẫn đường ngoại tuyến'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineFloatingMapButton extends StatelessWidget {
  const _OfflineFloatingMapButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return Material(
      elevation: 4,
      shadowColor: palette.ink.withValues(alpha: 0.2),
      shape: CircleBorder(side: BorderSide(color: palette.border)),
      color: palette.surface.withValues(alpha: 0.96),
      child: IconButton(
        icon: Icon(icon, color: palette.primary, size: 20),
        constraints: const BoxConstraints.tightFor(width: 42, height: 42),
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}

NavigationCoordinate? offlineMapInitialFocus(OfflineTripManifest manifest) {
  final endpoint =
      manifest.snapshot.itinerary.startLocation ??
      manifest.snapshot.itinerary.endLocation;
  if (endpoint != null) {
    return NavigationCoordinate(
      latitude: endpoint.latitude,
      longitude: endpoint.longitude,
    );
  }
  if (manifest.snapshot.pois.isNotEmpty) {
    final poi = manifest.snapshot.pois.first;
    return NavigationCoordinate(
      latitude: poi.latitude,
      longitude: poi.longitude,
    );
  }
  for (final route in manifest.snapshot.routes) {
    if (route.geometry.isNotEmpty) {
      return route.geometry.first;
    }
  }
  return null;
}
