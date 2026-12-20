import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/create_travel_group_route_args.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/utils/trip_time_format.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_repository.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_pages.dart';
import 'package:trip_mate_mobile/features/support_chat/domain/entities/support_chat.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/pending_explanation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/external_review_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_pre_trip_check_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_suggestion_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_weather_tips_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/route_directions_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/itinerary_stops.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_detail_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_detail_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_pre_trip_check_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_route_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_weather_tips_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_weather_tips_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_detail_route_extra.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_map_data.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/external_reviews_sheet.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/itinerary_cost_summary.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/itinerary_leg_row.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/itinerary_map.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/itinerary_stop_card.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/itinerary_suggestions_sheet.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/itinerary_weather_tips_card.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/pre_trip_check_banner.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_context_header.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_map.dart';
import 'package:trip_mate_mobile/features/trip_history/utils/trip_formatters.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';

final class ItineraryDetailPage extends StatefulWidget {
  const ItineraryDetailPage({
    required this.itineraryId,
    this.pendingExplanation,
    this.initialTrip,
    this.tripRepository,
    this.suggestionRepository,
    this.stayRepository,
    this.reviewRepository,
    this.weatherTipsRepository,
    this.preTripCheckRepository,
    this.directionsRepository,
    this.poiRepository,
    this.useMapbox,
    super.key,
  });

  final int itineraryId;

  /// UC-10: set when this itinerary was just created and its AI sentences are
  /// still being written; the page then refreshes them (see
  /// [ItineraryDetailCubit.load]).
  final PendingExplanation? pendingExplanation;

  /// UC-10 multi-day: initial trip snapshot handed from trip creation or day
  /// tab switching. Only used for the first render; the page still refreshes
  /// `GET /api/v1/trips/{tripId}`.
  final MultiDayTrip? initialTrip;

  /// UC-10 multi-day: loads the parent trip when `detail.tripId != null`.
  final TripRepository? tripRepository;

  /// Routes the map legs; defaults to the registered Mapbox Directions.
  final RouteDirectionsRepository? directionsRepository;
  final PoiRepository? poiRepository;

  /// Defaults to whether a Mapbox token is configured (else a drawn map).
  final bool? useMapbox;

  /// Default to the registered repositories; without them the add, replace
  /// and review actions are hidden.
  final ItinerarySuggestionRepository? suggestionRepository;
  final StayRepository? stayRepository;
  final ExternalReviewRepository? reviewRepository;

  /// UC-10: where the weather tips come from; defaults to the registered one.
  /// Without a repository the weather card is never shown.
  final ItineraryWeatherTipsRepository? weatherTipsRepository;

  /// TM-234: where the pre-trip check comes from; defaults to the registered
  /// one. Without a repository the banner is never shown.
  final ItineraryPreTripCheckRepository? preTripCheckRepository;

  @override
  State<ItineraryDetailPage> createState() => _ItineraryDetailPageState();
}

final class _ItineraryDetailPageState extends State<ItineraryDetailPage> {
  late final _routeCubit = ItineraryRouteCubit(
    directions:
        widget.directionsRepository ??
        locateOptional<RouteDirectionsRepository>(),
  );
  late final bool _useMapbox =
      widget.useMapbox ??
      (locateOptional<AppConfig>()?.mapboxAccessToken != null);
  late final _weatherCubit = ItineraryWeatherTipsCubit(
    repository:
        widget.weatherTipsRepository ??
        locateOptional<ItineraryWeatherTipsRepository>(),
  );
  late final _preTripCubit = ItineraryPreTripCheckCubit(
    repository:
        widget.preTripCheckRepository ??
        locateOptional<ItineraryPreTripCheckRepository>(),
  );
  final _mapKey = GlobalKey<TripMapState>();
  final _rowKeys = <int, GlobalKey>{};
  late final _poiRepository =
      widget.poiRepository ?? locateOptional<PoiRepository>();
  late final _suggestionRepository =
      widget.suggestionRepository ??
      locateOptional<ItinerarySuggestionRepository>();
  late final _tripRepository =
      widget.tripRepository ?? locateOptional<TripRepository>();
  late MultiDayTrip? _trip = widget.initialTrip;
  bool _tripLoading = false;
  String? _tripError;
  bool _tripAccessDenied = false;
  int _tripRequestId = 0;
  String? _lastSyncedTripDetailKey;
  final _stayDrafts = <int, String>{};
  String? _stayError;
  int? _lastItineraryId;
  int? _lastVersion;
  final _unplacedNames = <int, String>{};
  final _fetchingUnplaced = <int>{};
  final _unplacedAttempts = <int, int>{};
  List<ItinerarySuggestion> _fillSuggestions = const [];
  int? _fillSpareMinutes;
  final _selectedFillPoiIds = <int>{};
  // Asked once per draft: every saved edit is a new itinerary row of the same
  // scheduling request, so the "already asked" mark follows the request.
  final _closedFillRequests = <String>{};
  ItineraryDetail? _lastFillDetail;
  String? _fillPaceNote;
  final _promptedFillKeys = <String>{};
  String? _loadedFillKey;
  int _fillRequestId = 0;
  bool _isFillDialogOpen = false;

  static int _spareMinutesOf(ItineraryDetail detail) {
    final overflow = detail.overflow;
    if (detail.status != 'Draft' ||
        !detail.canManage ||
        detail.isNavigationInProgress ||
        overflow == null ||
        overflow.lateMinutes > 0 ||
        overflow.plannedReturnUtc == null) {
      return 0;
    }
    final diff = overflow.windowEndUtc
        .difference(overflow.plannedReturnUtc!)
        .inMinutes;
    return diff > 0 ? diff : 0;
  }

  static String _fillRequestKey(ItineraryDetail detail) =>
      detail.schedulingRequestId > 0
      ? 'request:${detail.schedulingRequestId}'
      : 'itinerary:${detail.itineraryId}';

  /// An edit that freed time: a shorter stay, or a removed place the traveler
  /// chose. Adding suggested places never does.
  static bool _freedTime(ItineraryDetail before, ItineraryDetail after) {
    final afterStays = {
      for (final item in after.visitItems)
        ?item.poiId: item.stayDurationMinutes,
    };
    return before.visitItems.any((item) {
      final poiId = item.poiId;
      if (poiId == null) return false;
      final stay = afterStays[poiId];
      return stay == null ? item.isMandatory : stay < item.stayDurationMinutes;
    });
  }

  /// Lets the question come back, e.g. after a new plan was generated.
  void _reopenFill(ItineraryDetail detail) {
    _closedFillRequests.remove(_fillRequestKey(detail));
    _syncFillSuggestions(detail);
  }

  void _closeFill(ItineraryDetail detail) {
    // Kept on the server too, so the web or a later visit does not ask again.
    // Best effort: this screen already hides the prompt.
    final repo = _suggestionRepository;
    if (repo != null) {
      unawaited(
        repo.closeFillPrompt(detail.itineraryId).catchError((Object _) {}),
      );
    }
    setState(() {
      _closedFillRequests.add(_fillRequestKey(detail));
      _fillSuggestions = const [];
      _fillSpareMinutes = null;
      _fillPaceNote = null;
      _selectedFillPoiIds.clear();
      _loadedFillKey = null;
    });
  }

  void _syncFillSuggestions(ItineraryDetail detail) {
    final spare = _isClosedTripDay(_trip, detail) ? 0 : _spareMinutesOf(detail);
    final key = '${detail.itineraryId}:v${detail.version}';
    final requestKey = _fillRequestKey(detail);
    final previous = _lastFillDetail;
    _lastFillDetail = detail;
    if (previous != null &&
        _fillRequestKey(previous) == requestKey &&
        _freedTime(previous, detail)) {
      _closedFillRequests.remove(requestKey);
    }
    final repo = _suggestionRepository;
    if (spare < 60 ||
        _closedFillRequests.contains(requestKey) ||
        repo == null) {
      if (_fillSuggestions.isNotEmpty || _loadedFillKey != null) {
        _fillRequestId++;
        setState(() {
          _fillSuggestions = const [];
          _fillSpareMinutes = null;
          _fillPaceNote = null;
          _selectedFillPoiIds.clear();
          _loadedFillKey = null;
        });
      }
      return;
    }
    if (_loadedFillKey == key) return;
    _loadedFillKey = key;
    final requestId = ++_fillRequestId;
    unawaited(
      repo
          .getSuggestions(
            itineraryId: detail.itineraryId,
            kind: SuggestionKind.fill,
            itemId: 0,
          )
          .then((result) {
            if (!mounted ||
                requestId != _fillRequestId ||
                _loadedFillKey != key) {
              return;
            }
            setState(() {
              _fillSuggestions = result.items;
              _fillSpareMinutes = result.spareMinutes;
              _fillPaceNote = paceFullNote(result);
              _selectedFillPoiIds
                ..clear()
                ..addAll(result.items.map((item) => item.poiId));
            });
            if (result.items.isNotEmpty &&
                !_closedFillRequests.contains(requestKey) &&
                !_promptedFillKeys.contains(key)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _showFillSuggestionsDialog(detail);
              });
            }
          })
          .catchError((_) {
            if (!mounted || requestId != _fillRequestId) return;
            setState(() {
              _fillSuggestions = const [];
              _fillSpareMinutes = null;
              _selectedFillPoiIds.clear();
            });
          }),
    );
  }

  void _toggleFillSuggestion(int poiId, bool selected) {
    setState(() {
      if (selected) {
        _selectedFillPoiIds.add(poiId);
      } else {
        _selectedFillPoiIds.remove(poiId);
      }
    });
  }

  void _acceptFillSuggestions(BuildContext context, ItineraryDetail detail) {
    final chosen = [
      for (final item in _fillSuggestions)
        if (_selectedFillPoiIds.contains(item.poiId))
          (poiId: item.poiId, insertIndex: item.insertIndex),
    ];
    if (chosen.isEmpty) return;
    final updated = ItineraryStops.insertFillSuggestions(
      ItineraryStops.current(detail),
      chosen,
    );
    final newPlaceNames = {
      for (final item in _fillSuggestions)
        if (_selectedFillPoiIds.contains(item.poiId)) item.poiId: item.name,
    };
    _closeFill(detail);
    unawaited(
      context.read<ItineraryDetailCubit>().updateStops(
        updated,
        newPlaceNames: newPlaceNames,
      ),
    );
  }

  void _dismissFillSuggestions(ItineraryDetail detail) => _closeFill(detail);

  Future<void> _showFillSuggestionsDialog(ItineraryDetail detail) async {
    final key = '${detail.itineraryId}:v${detail.version}';
    if (!mounted ||
        _isFillDialogOpen ||
        _fillSuggestions.isEmpty ||
        _closedFillRequests.contains(_fillRequestKey(detail))) {
      return;
    }
    _isFillDialogOpen = true;
    _promptedFillKeys.add(key);
    final palette = CoastalPalette.of(context);
    final suggestions = List<ItinerarySuggestion>.unmodifiable(
      _fillSuggestions,
    );
    final spareMinutes = _fillSpareMinutes ?? _spareMinutesOf(detail);
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: StatefulBuilder(
            builder: (_, dialogSetState) => ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 460,
                maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.82,
              ),
              child: SingleChildScrollView(
                child: _SpareTimeFillBanner(
                  palette: palette,
                  windowEndUtc: detail.overflow!.windowEndUtc,
                  spareMinutes: spareMinutes,
                  paceNote: _fillPaceNote,
                  suggestions: suggestions,
                  selectedPoiIds: _selectedFillPoiIds,
                  busy: false,
                  onTogglePoi: (poiId, selected) {
                    _toggleFillSuggestion(poiId, selected);
                    dialogSetState(() {});
                  },
                  onAccept: () {
                    Navigator.of(dialogContext).pop();
                    _acceptFillSuggestions(context, detail);
                  },
                  onDismiss: () {
                    Navigator.of(dialogContext).pop();
                    _dismissFillSuggestions(detail);
                  },
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      _isFillDialogOpen = false;
    }
  }

  final _poiPhotos = <int, String?>{};
  final _fetchingPoiPhotos = <int>{};

  void _syncStopPhotos(ItineraryDetail detail) {
    final repo = _poiRepository;
    if (repo == null) return;
    for (final item in detail.visitItems) {
      final poiId = item.poiId;
      if (poiId == null ||
          (item.thumbnailUrl?.trim().isNotEmpty ?? false) ||
          _poiPhotos.containsKey(poiId) ||
          !_fetchingPoiPhotos.add(poiId)) {
        continue;
      }
      unawaited(
        repo
            .getPoiDetail(poiId)
            .then((poi) {
              if (!mounted) return;
              final photos = [...poi.photos]
                ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
              final firstUrl = photos
                  .map((p) => p.url.trim())
                  .firstWhere((u) => u.isNotEmpty, orElse: () => '');
              setState(
                () => _poiPhotos[poiId] = firstUrl.isEmpty ? null : firstUrl,
              );
            })
            .catchError((_) {
              _fetchingPoiPhotos.remove(poiId);
            }),
      );
    }
  }

  void _syncUnplacedNames(ItineraryDetail detail) {
    final overflow = detail.overflow;
    final repo = _poiRepository;
    if (overflow == null || repo == null) return;
    for (final poiId in overflow.unplacedPoiIds) {
      if (_unplacedNames.containsKey(poiId) || !_fetchingUnplaced.add(poiId)) {
        continue;
      }
      unawaited(
        repo
            .getPoiDetail(poiId)
            .then((poi) {
              if (!mounted) return;
              setState(() => _unplacedNames[poiId] = poi.name);
            })
            .catchError((_) {
              // Try once more on the next refresh; after that the banner
              // names the place generically.
              final attempts = (_unplacedAttempts[poiId] ?? 0) + 1;
              _unplacedAttempts[poiId] = attempts;
              if (attempts < 2) _fetchingUnplaced.remove(poiId);
            }),
      );
    }
  }

  void _handleRescheduleStays(BuildContext context, ItineraryDetail detail) {
    final overrides = <int, int>{};
    for (final item in detail.visitItems) {
      final poiId = item.poiId;
      if (poiId == null) continue;
      final edited = _stayDrafts[item.itemId];
      if (edited == null) continue;
      final parsed = int.tryParse(edited.trim());
      if (parsed == null || parsed < 15 || parsed > 600) {
        setState(() {
          _stayError = 'Thời gian dừng tại mỗi điểm phải từ 15 đến 600 phút.';
        });
        return;
      }
      overrides[poiId] = parsed;
    }
    setState(() => _stayError = null);
    if (overrides.isEmpty) {
      final fallback = <int, int>{};
      for (final item in detail.visitItems) {
        final poiId = item.poiId;
        if (poiId != null && item.isStayCustom) {
          fallback[poiId] = item.stayDurationMinutes;
        }
      }
      unawaited(
        context.read<ItineraryDetailCubit>().rescheduleWithStayMinutes(
          fallback,
        ),
      );
      return;
    }
    unawaited(
      context.read<ItineraryDetailCubit>().rescheduleWithStayMinutes(overrides),
    );
  }

  int? _highlightedItemId;

  static String _detailSyncKey(ItineraryDetail detail) =>
      '${detail.tripId}:${detail.itineraryId}:v${detail.version}:${detail.status}';

  void _syncTrip(ItineraryDetail detail) {
    final tripId = detail.tripId;
    if (tripId == null || _tripRepository == null) return;
    final syncKey = _detailSyncKey(detail);
    if (_lastSyncedTripDetailKey == syncKey) return;
    _lastSyncedTripDetailKey = syncKey;
    _loadTrip(tripId);
  }

  void _loadTrip(int tripId) {
    final repo = _tripRepository;
    if (repo == null) return;
    final requestId = ++_tripRequestId;
    setState(() {
      _tripLoading = true;
      _tripError = null;
      _tripAccessDenied = false;
    });
    unawaited(
      repo
          .getTrip(tripId)
          .then((loaded) {
            if (!mounted || requestId != _tripRequestId) return;
            final currentDetail = context
                .read<ItineraryDetailCubit>()
                .state
                .detail;
            final closed =
                currentDetail != null &&
                _isClosedTripDay(loaded, currentDetail);
            setState(() {
              _trip = loaded;
              _tripLoading = false;
              _tripError = null;
              _tripAccessDenied = false;
              if (closed) {
                _fillRequestId++;
                _fillSuggestions = const [];
                _fillSpareMinutes = null;
                _fillPaceNote = null;
                _selectedFillPoiIds.clear();
                _loadedFillKey = null;
              }
            });
          })
          .catchError((Object error) {
            if (!mounted || requestId != _tripRequestId) return;
            if ((error is PermissionFailure || error is NotFoundFailure) &&
                _trip == null) {
              setState(() {
                _tripLoading = false;
                _tripAccessDenied = true;
                _tripError = null;
              });
              return;
            }
            setState(() {
              _tripLoading = false;
              _tripError = 'Chưa tải được thông tin chuyến nhiều ngày.';
            });
          }),
    );
  }

  void _selectTripDay(TripDaySummary day) {
    if (day.itineraryId == widget.itineraryId) return;
    GoRouter.maybeOf(context)?.pushReplacement(
      AppRoutes.itineraryDetailPath(day.itineraryId),
      extra: ItineraryDetailRouteExtra(initialTrip: _trip),
    );
  }

  Future<void> _handleAccept(
    BuildContext context,
    ItineraryDetail detail,
  ) async {
    final cubit = context.read<ItineraryDetailCubit>();
    final tripId = detail.tripId;
    if (tripId == null) {
      await cubit.accept();
      return;
    }
    final trip = _trip;
    if (_tripLoading || trip == null || _tripError != null) return;

    final overtimeOtherDraftDays = trip.days
        .where(
          (day) =>
              day.itineraryId != detail.itineraryId &&
              day.dayNo != detail.dayNo &&
              day.status == 'Draft' &&
              day.lateMinutes > 0,
        )
        .toList(growable: false);
    if (overtimeOtherDraftDays.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const Key('accept_trip_overtime_dialog'),
          title: const Text('Có ngày khác đang vượt giờ'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chấp nhận sẽ kích hoạt toàn bộ chuyến đi, bao gồm các ngày bản nháp đang vượt giờ sau:',
              ),
              const SizedBox(height: 8),
              for (final day in overtimeOtherDraftDays)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• Ngày ${day.dayNo}: vượt giờ ${day.lateMinutes} phút',
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Vẫn chấp nhận cả chuyến'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final beforeSyncKey = _detailSyncKey(detail);
    await cubit.accept();
    if (!mounted) return;
    final after = cubit.state.detail;
    if (cubit.state.status == ItineraryDetailStatus.loaded &&
        after != null &&
        _detailSyncKey(after) == beforeSyncKey) {
      _loadTrip(tripId);
    }
  }

  @override
  void initState() {
    super.initState();
    _detailCubit = context.read<ItineraryDetailCubit>()
      ..confirmReopen = _confirmReopen;
    context.read<ItineraryDetailCubit>().load(
      widget.itineraryId,
      pendingExplanation: widget.pendingExplanation,
    );
  }

  ScaffoldMessengerState? _messenger;
  late final ItineraryDetailCubit _detailCubit;

  Future<bool> _confirmReopen() async {
    if (!mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sửa lịch đã chốt?'),
        content: const Text(
          'Lịch trình này đã được chấp nhận. Lưu thay đổi thì lịch trở về bản '
          'nháp và bạn cần chấp nhận lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Lưu thay đổi'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    // The undo snackbar must not outlive the page (its cubit closes with it).
    _messenger?.hideCurrentSnackBar();
    _detailCubit.confirmReopen = null;
    _routeCubit.close();
    _weatherCubit.close();
    _preTripCubit.close();
    super.dispose();
  }

  /// A map marker was tapped: highlight its stop and scroll the list to it.
  void _selectMarker(int markerId) {
    final key = _rowKeys[markerId];
    if (key == null) return;
    setState(() => _highlightedItemId = markerId);
    final rowContext = key.currentContext;
    if (rowContext != null) {
      Scrollable.ensureVisible(
        rowContext,
        duration: const Duration(milliseconds: 300),
        alignment: 0.3,
      );
    }
  }

  /// A stop was tapped: highlight it and move the map camera there.
  void _selectItem(ItineraryDetailItem item) {
    setState(() => _highlightedItemId = item.itemId);
    final latitude = item.latitude;
    final longitude = item.longitude;
    if (latitude != null && longitude != null) {
      _mapKey.currentState?.focus(
        NavigationCoordinate(latitude: latitude, longitude: longitude),
      );
    }
  }

  Widget? _buildMap(ItineraryDetail detail) {
    final data = ItineraryMapData.fromDetail(detail);
    if (data.markers.isEmpty) return null;
    return BlocBuilder<ItineraryRouteCubit, ItineraryRouteState>(
      bloc: _routeCubit,
      builder: (context, route) => ItineraryMap(
        data: data,
        lines: route.lines,
        useMapbox: _useMapbox,
        mapKey: _mapKey,
        highlightedMarkerId: _highlightedItemId,
        onMarkerTap: _selectMarker,
        height: 230,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ItineraryDetailCubit, ItineraryDetailState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.editRevision != current.editRevision ||
          previous.detail != current.detail,
      listener: (context, state) {
        final detail = state.detail;
        if (detail != null) {
          // Redraw the route for the new version (only changed legs are
          // routed again).
          _routeCubit.load(ItineraryMapData.fromDetail(detail).legs);
          // UC-10: weather tips, asked for once the itinerary has loaded
          // (the cubit ignores an id it already asked for).
          unawaited(_weatherCubit.load(detail.itineraryId));
          // TM-234: risks of a trip today or tomorrow, again for each version.
          unawaited(_preTripCubit.load(detail));
          _syncUnplacedNames(detail);
          _syncFillSuggestions(detail);
          _syncStopPhotos(detail);
          if (state.status == ItineraryDetailStatus.loaded) {
            _syncTrip(detail);
          }
          if (_lastItineraryId != detail.itineraryId ||
              _lastVersion != detail.version) {
            _lastItineraryId = detail.itineraryId;
            _lastVersion = detail.version;
            setState(() {
              _stayDrafts.clear();
              _stayError = null;
            });
          }
        }
        final messenger = ScaffoldMessenger.of(context);
        if (state.status == ItineraryDetailStatus.failure &&
            state.message != null &&
            state.detail != null) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.message!)));
          if (state.needsReload) {
            final failedDetail = state.detail!;
            _lastSyncedTripDetailKey = null;
            unawaited(
              context.read<ItineraryDetailCubit>().load(
                failedDetail.itineraryId,
              ),
            );
          }
          return;
        }
        if (state.status == ItineraryDetailStatus.loaded &&
            state.undoStops != null) {
          final cubit = context.read<ItineraryDetailCubit>();
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: const Text('Đã cập nhật lịch trình.'),
                duration: const Duration(seconds: 6),
                action: SnackBarAction(
                  label: 'Hoàn tác',
                  onPressed: cubit.undo,
                ),
              ),
            );
        }
      },
      builder: (context, state) {
        if (state.status == ItineraryDetailStatus.loading &&
            state.detail == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (state.detail == null) {
          return Scaffold(
            body: ErrorView(
              message: state.message ?? 'Lịch trình không khả dụng.',
              onRetry: () => context.read<ItineraryDetailCubit>().load(
                widget.itineraryId,
                pendingExplanation: widget.pendingExplanation,
              ),
            ),
          );
        }
        return BlocBuilder<
          ItineraryPreTripCheckCubit,
          ItineraryPreTripCheckState
        >(
          bloc: _preTripCubit,
          builder: (context, preTrip) => _DetailContent(
            state: state,
            suggestionRepository:
                widget.suggestionRepository ??
                locateOptional<ItinerarySuggestionRepository>(),
            reviewRepository:
                widget.reviewRepository ??
                locateOptional<ExternalReviewRepository>(),
            stayRepository: widget.stayRepository,
            map: _buildMap(state.detail!),
            weatherCubit: _weatherCubit,
            preTripCheck: preTrip.check,
            highlightedItemId: _highlightedItemId,
            rowKeyOf: (itemId) => _rowKeys.putIfAbsent(itemId, GlobalKey.new),
            onSelectItem: _selectItem,
            stayDrafts: _stayDrafts,
            stayError: _stayError,
            unplacedNames: _unplacedNames,
            fillSuggestions: _fillSuggestions,
            fillSpareMinutes:
                _fillSpareMinutes ?? _spareMinutesOf(state.detail!),
            selectedFillPoiIds: _selectedFillPoiIds,
            onToggleFillPoi: _toggleFillSuggestion,
            onAcceptFillSuggestions: () =>
                _acceptFillSuggestions(context, state.detail!),
            onDismissFillSuggestions: () =>
                _dismissFillSuggestions(state.detail!),
            poiPhotos: _poiPhotos,
            onStayMinutesChanged: (itemId, value) {
              setState(() {
                _stayDrafts[itemId] = value;
                _stayError = null;
              });
            },
            onRescheduleStays: () =>
                _handleRescheduleStays(context, state.detail!),
            onRegenerated: _reopenFill,
            trip: _trip,
            tripLoading: _tripLoading,
            tripError: _tripError,
            tripAccessDenied: _tripAccessDenied,
            onSelectTripDay: _selectTripDay,
            onRetryTrip: () {
              if (state.detail?.tripId case final tripId?) {
                _loadTrip(tripId);
              }
            },
            onAccept: () => _handleAccept(context, state.detail!),
          ),
        );
      },
    );
  }
}

final class _DetailContent extends StatelessWidget {
  const _DetailContent({
    required this.state,
    required this.rowKeyOf,
    required this.onSelectItem,
    required this.weatherCubit,
    this.suggestionRepository,
    this.stayRepository,
    this.reviewRepository,
    this.map,
    this.highlightedItemId,
    this.preTripCheck,
    this.stayDrafts = const {},
    this.stayError,
    this.unplacedNames = const {},
    this.fillSuggestions = const [],
    this.fillSpareMinutes = 0,
    this.selectedFillPoiIds = const {},
    this.onToggleFillPoi,
    this.onAcceptFillSuggestions,
    this.onDismissFillSuggestions,
    this.poiPhotos = const {},
    this.onStayMinutesChanged,
    this.onRescheduleStays,
    this.onRegenerated,
    this.trip,
    this.tripLoading = false,
    this.tripError,
    this.tripAccessDenied = false,
    this.onSelectTripDay,
    this.onRetryTrip,
    this.onAccept,
  });

  final ItineraryDetailState state;
  final ItinerarySuggestionRepository? suggestionRepository;
  final StayRepository? stayRepository;
  final ExternalReviewRepository? reviewRepository;
  final Widget? map;
  final ItineraryWeatherTipsCubit weatherCubit;

  /// TM-234: flagged stops of the version on screen; `null` shows nothing.
  final ItineraryPreTripCheck? preTripCheck;
  final int? highlightedItemId;
  final GlobalKey Function(int itemId) rowKeyOf;
  final ValueChanged<ItineraryDetailItem> onSelectItem;
  final Map<int, String> stayDrafts;
  final String? stayError;
  final Map<int, String> unplacedNames;
  final List<ItinerarySuggestion> fillSuggestions;
  final int fillSpareMinutes;
  final Set<int> selectedFillPoiIds;
  final void Function(int poiId, bool selected)? onToggleFillPoi;
  final VoidCallback? onAcceptFillSuggestions;
  final VoidCallback? onDismissFillSuggestions;
  final Map<int, String?> poiPhotos;
  final void Function(int itemId, String value)? onStayMinutesChanged;
  final VoidCallback? onRescheduleStays;

  /// A new plan was generated: the spare-time question may be asked again.
  final ValueChanged<ItineraryDetail>? onRegenerated;
  final MultiDayTrip? trip;
  final bool tripLoading;
  final String? tripError;
  final bool tripAccessDenied;
  final ValueChanged<TripDaySummary>? onSelectTripDay;
  final VoidCallback? onRetryTrip;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    final detail = state.detail!;
    final cubit = context.read<ItineraryDetailCubit>();
    final isDraft = detail.status == 'Draft';
    final visits = detail.visitItems;
    final displayTitle = formatTripDisplayTitle(
      title: detail.title,
      previewStopNames: visits
          .map((item) => item.poiName ?? '')
          .where((name) => name.isNotEmpty)
          .toList(growable: false),
      validFrom: detail.validFrom,
      fallback: 'Lịch trình của bạn',
    );
    final usesMotorbike =
        _isVisibleMotorbikeLeg(detail.initialLeg) ||
        _isVisibleMotorbikeLeg(detail.returnLeg) ||
        detail.items.any(
          (item) =>
              item.travelDurationFromPreviousMinutes != null &&
              (item.transportModeFromPrevious ?? detail.transportMode) ==
                  TransportMode.motorbike,
        );
    final rawStartName = detail.startLocation?.name?.trim();
    final hasStartName = rawStartName != null && rawStartName.isNotEmpty;
    final startLabel = hasStartName ? rawStartName : 'Điểm xuất phát';
    final endsAtStart = isSameLocation(
      detail.startLocation,
      detail.endLocation,
    );
    final rawEndName = detail.endLocation?.name?.trim();
    final hasEndName = rawEndName != null && rawEndName.isNotEmpty;
    final endLabel = endsAtStart
        ? (hasStartName ? 'Quay về $rawStartName' : 'Quay về điểm xuất phát')
        : (hasEndName ? rawEndName : 'Điểm kết thúc');
    final isMultiDay = detail.tripId != null;
    final currentTripDay = isMultiDay ? _currentTripDayOf(trip, detail) : null;
    final isClosedTripDay =
        currentTripDay != null &&
        (currentTripDay.status == 'Completed' ||
            currentTripDay.status == 'Cancelled');
    final canEditDay = detail.canEdit && !isClosedTripDay;
    final canEditNow = state.canEditNow && !isClosedTripDay;
    final canAddFood = canEditNow && suggestionRepository != null;
    final lunchSlot = ItineraryStops.lunchSlotAfterItemId(detail);
    final hasOtherDraftDay =
        trip?.days.any((day) => day.status == 'Draft') ?? false;
    final showAccept =
        detail.canManage &&
        !detail.isFinished &&
        !isClosedTripDay &&
        (isDraft || (isMultiDay && hasOtherDraftDay));
    final isAcceptLocked =
        isMultiDay && (tripLoading || trip == null || tripError != null);
    final showNavigate = detail.status == 'Active' && !isClosedTripDay;
    final currentDayLateMinutes =
        detail.overflow?.lateMinutes ?? currentTripDay?.lateMinutes ?? 0;
    final hasStickyBar =
        showNavigate ||
        showAccept ||
        canEditDay ||
        detail.isNavigationInProgress;

    final subMeta = <String>[
      if (detail.validFrom case final from?) vietnameseShortDate(from),
      if (detail.transportMode case final mode?) transportLabel(mode),
    ];

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: palette.canvas,
        foregroundColor: palette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: Navigator.canPop(context) ? 0 : AppSpacing.md,
        title: Text(
          isMultiDay ? 'Chi tiết chuyến đi' : 'Chi tiết lịch trình',
          style: TextStyle(
            fontFamily: AppTypography.displayFont,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Tải về xem ngoại tuyến',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: () => context.push(
              AppRoutes.offlinePackage(detail.itineraryId),
              extra: displayTitle,
            ),
          ),
          IconButton(
            tooltip: 'Hỏi về lịch trình này',
            icon: const Icon(Icons.support_agent),
            onPressed: () => context.push(
              AppRoutes.supportChat,
              extra: SupportChatContext(
                kind: 'itinerary',
                id: detail.itineraryId.toString(),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: !hasStickyBar,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                4,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              children: [
                if (isMultiDay && !tripAccessDenied) ...[
                  TripContextHeader(
                    trip: trip,
                    currentItineraryId: detail.itineraryId,
                    currentDayNo: detail.dayNo,
                    isLoading: tripLoading,
                    errorMessage: tripError,
                    onSelectDay: (day) => onSelectTripDay?.call(day),
                    onRetry: () => onRetryTrip?.call(),
                  ),
                  const SizedBox(height: 10),
                ],
                // Editorial Coastal Gradient header card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [palette.primary, palette.primaryHover],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: palette.primary.withValues(alpha: 0.20),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _HeaderPill(
                                  label: _statusLabel(detail.status),
                                  bg: isDraft
                                      ? palette.accent
                                      : palette.success,
                                  fg: palette.onPrimary,
                                ),
                                Text(
                                  '#${detail.itineraryId} · v${detail.version}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.onPrimary.withValues(
                                      alpha: 0.78,
                                    ),
                                  ),
                                ),
                                if (_provenanceLabel(detail.provenance)
                                    case final provenance?)
                                  _HeaderPill(
                                    label: provenance,
                                    bg: palette.onPrimary.withValues(
                                      alpha: 0.16,
                                    ),
                                    fg: palette.onPrimary,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.onPrimary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              detail.canManage
                                  ? 'Chủ lịch trình'
                                  : 'Chỉ xem (thành viên nhóm)',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: palette.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        displayTitle,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontFamily: AppTypography.displayFont,
                          fontSize: 20,
                          height: 1.24,
                          fontWeight: FontWeight.w700,
                          color: palette.onPrimary,
                        ),
                      ),
                      if (subMeta.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 13,
                              color: palette.onPrimary.withValues(alpha: 0.84),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                subMeta.join(' · '),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: palette.onPrimary.withValues(
                                    alpha: 0.88,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (canEditDay) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _HeaderActionPill(
                              palette: palette,
                              heroStyle: true,
                              icon: Icons.swap_vert_rounded,
                              label: 'Chỉnh sửa thứ tự',
                              onTap: state.isBusy
                                  ? null
                                  : () => _openEditor(context, detail),
                            ),
                            Tooltip(
                              message: 'Tạo lại lịch trình',
                              child: _HeaderActionPill(
                                palette: palette,
                                heroStyle: true,
                                icon: Icons.refresh_rounded,
                                label: 'Tạo lại lịch trình',
                                onTap: state.isBusy
                                    ? null
                                    : () => _regenerate(context),
                              ),
                            ),
                            _HeaderActionPill(
                              palette: palette,
                              heroStyle: true,
                              icon: Icons.tune_rounded,
                              label: 'Tùy chỉnh lại',
                              onTap: state.isBusy
                                  ? null
                                  // Only the owner can read the input back.
                                  : () => GoRouter.maybeOf(context)?.push(
                                      detail.canManage
                                          ? '${AppRoutes.createItinerary}?fromRequest=${detail.schedulingRequestId}'
                                          : AppRoutes.createItinerary,
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // ADR-002 (G3), SRS MSG35: the CSP did not finish in time.
                if (detail.provenance?.isHeuristicFallback ?? false) ...[
                  Container(
                    key: const Key('schedule_fallback_notice'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.warningBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.warningBorder),
                    ),
                    child: Text(
                      'Lịch trình được tạo bằng chế độ heuristic nhanh do bài toán '
                      'quá phức tạp để thuật toán CSP hoàn tất kịp thời.',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.warningText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                ItineraryCostSummary(detail: detail),
                if (preTripCheck case final check?
                    when check.stops.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  PreTripCheckBanner(
                    check: check,
                    // A manual itinerary has no scheduling request: it can be
                    // neither evaluated nor adjusted (TM-234 spec §9).
                    canReplace:
                        canEditNow &&
                        suggestionRepository != null &&
                        detail.schedulingRequestId > 0,
                    onFindIndoor: (itemId) =>
                        _replaceFlagged(context, itemId, indoorOnly: true),
                    onFindReplacement: (itemId) =>
                        _replaceFlagged(context, itemId, indoorOnly: false),
                  ),
                ],
                BlocBuilder<
                  ItineraryWeatherTipsCubit,
                  ItineraryWeatherTipsState
                >(
                  bloc: weatherCubit,
                  builder: (context, weather) {
                    final tips = weather.tips;
                    if (tips == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: ItineraryWeatherTipsCard(tips: tips),
                    );
                  },
                ),
                if (map case final map?) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: palette.ink.withValues(alpha: 0.06),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.map_outlined,
                              size: 16,
                              color: palette.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Bản đồ lộ trình',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: map,
                        ),
                      ],
                    ),
                  ),
                ],
                if (visits.length <= 1) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Chỉ có ít địa điểm vừa lịch trình này. Nhiều điểm tham quan đóng cửa '
                    'vào cuối chiều, nên bắt đầu sớm hơn, thêm thời gian hoặc mở rộng '
                    'bán kính thường cho lịch trình đầy đủ hơn.',
                    key: const Key('few_stops_hint'),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.secondary),
                  ),
                ],
                if (detail.bookedServices.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Dịch vụ đã đặt',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  for (final service in detail.bookedServices)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(service.serviceName),
                      subtitle: Text(
                        'SR-${service.id} · Số lượng ${service.quantity} · ${service.status == 'Completed' ? 'Đã hoàn tất' : 'Đã xác nhận'}',
                      ),
                      trailing: Text(
                        TripFormatters.formatVietnamDateTime(service.startsAt),
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                if (isDraft &&
                    detail.overflow != null &&
                    (detail.overflow!.lateMinutes > 0 ||
                        detail.overflow!.unplacedPoiIds.isNotEmpty)) ...[
                  _DraftOverflowBanner(
                    palette: palette,
                    overflow: detail.overflow!,
                    unplacedNames: unplacedNames,
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Lộ trình tham quan chi tiết (${stopCountLabel(visits: visits.length, rests: detail.items.length - visits.length)})',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                    ),
                    if (canEditDay &&
                        visits.isNotEmpty &&
                        onRescheduleStays != null)
                      OutlinedButton.icon(
                        key: const Key('reschedule_stays_button'),
                        onPressed: state.isBusy ? null : onRescheduleStays,
                        icon: const Icon(Icons.schedule, size: 15),
                        label: const Text('Xếp lại lịch'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          textStyle: const TextStyle(
                            fontFamily: AppTypography.uiFont,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                if (stayError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    stayError!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.error,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Divider(color: palette.border, height: 1),
                if (usesMotorbike) ...[
                  const SizedBox(height: 8),
                  Row(
                    key: const Key('motorbike_note'),
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 14,
                        color: palette.secondary,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Thời gian đi xe máy được ước tính theo đường ô tô.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: palette.secondary),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                if (detail.initialLeg case final initialLeg?) ...[
                  _BoundaryAnchorRow(
                    key: const Key('boundary_start_anchor'),
                    badge: 'B',
                    badgeColor: ItineraryMap.colorOf(ItineraryMarkerKind.start),
                    timeLabel: switch (detail.validFrom) {
                      final from? => tripClock(from),
                      null => null,
                    },
                    title: startLabel,
                  ),
                  if (initialLeg.durationMinutes > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ItineraryLegRow(
                        minutes: initialLeg.durationMinutes,
                        bufferMinutes: legBufferMinutes(
                          detail.validFrom,
                          detail.items.firstOrNull?.plannedArrival,
                          initialLeg.durationMinutes,
                        ),
                        meters: initialLeg.distanceMeters,
                        mode: initialLeg.transportMode,
                        destinationName: detail.items.isNotEmpty
                            ? detail.items.first.poiName
                            : null,
                        showWalkHint: false,
                      ),
                    ),
                ],
                ...detail.items.asMap().entries.expand((entry) {
                  final item = entry.value;
                  final travelMinutes = item.travelDurationFromPreviousMinutes;
                  // Compared with the trip start too: an evening start whose stops all
                  // fall on the next morning still needs that morning's date.
                  final tripStart =
                      detail.validFrom ?? detail.items.first.plannedArrival;
                  final spansDays = !sameTripDay(
                    tripStart,
                    detail.items.last.plannedDeparture,
                  );
                  final startsNewDay =
                      entry.key == 0 ||
                      !sameTripDay(
                        detail.items[entry.key - 1].plannedArrival,
                        item.plannedArrival,
                      );
                  final previousItem = entry.key > 0
                      ? detail.items[entry.key - 1]
                      : null;
                  final isBetweenVisits =
                      previousItem != null &&
                      previousItem.itemKind == ItineraryItemKind.visit &&
                      item.itemKind == ItineraryItemKind.visit;
                  final visitIndex = visits.indexOf(item);
                  final canChangeLeg =
                      canEditNow && isBetweenVisits && visitIndex > 0;
                  final hasNext = entry.key < detail.items.length - 1;
                  return [
                    if (spansDays && startsNewDay)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.sm,
                          bottom: AppSpacing.xs,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: palette.softAccent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.today_outlined,
                                  size: 13,
                                  color: palette.primary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  tripDate(item.plannedArrival),
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: palette.primary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (travelMinutes != null && entry.key > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: ItineraryLegRow(
                          minutes: travelMinutes,
                          bufferMinutes: legBufferMinutes(
                            previousItem?.plannedDeparture,
                            item.plannedArrival,
                            travelMinutes,
                          ),
                          meters: item.travelDistanceFromPreviousMeters,
                          mode:
                              item.transportModeFromPrevious ??
                              detail.transportMode,
                          destinationName: item.poiName,
                          showWalkHint: isBetweenVisits,
                          onChangeMode: canChangeLeg
                              ? (mode) => cubit.changeLegMode(
                                  toPoiId: item.poiId!,
                                  mode: mode,
                                )
                              : null,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ItineraryStopCard(
                        key: rowKeyOf(item.itemId),
                        item: item,
                        thumbnailUrl:
                            (item.thumbnailUrl?.trim().isNotEmpty ?? false)
                            ? item.thumbnailUrl
                            : (item.poiId == null
                                  ? null
                                  : poiPhotos[item.poiId]),
                        isHighlighted: item.itemId == highlightedItemId,
                        showTimelineConnector:
                            hasNext || detail.returnLeg != null,
                        onTap: visitIndex < 0 ? null : () => onSelectItem(item),
                        onOpenDetail: visitIndex < 0 || item.poiId == null
                            ? null
                            : () => GoRouter.maybeOf(context)?.push(
                                AppRoutes.poiDetail(
                                  item.poiId!,
                                  itineraryId: detail.canManage
                                      ? detail.itineraryId
                                      : null,
                                ),
                              ),
                        provenanceTag: _provenanceLabel(detail.provenance),
                        stopNumber: visitIndex < 0 ? null : visitIndex + 1,
                        shiftMinutes: item.poiId == null
                            ? null
                            : state.shiftedArrivals[item.poiId],
                        riskText: _riskTextOf(item.itemId),
                        isDraft: isDraft,
                        onDismissFill:
                            isDraft &&
                                item.addedByFill &&
                                canEditNow &&
                                item.poiId != null
                            ? () => cubit.dismissFillStop(item.poiId!)
                            : null,
                        stayMinutesText: stayDrafts[item.itemId],
                        stayEditEnabled: canEditNow,
                        onStayMinutesChanged:
                            canEditDay &&
                                item.itemKind == ItineraryItemKind.visit &&
                                item.poiId != null &&
                                onStayMinutesChanged != null
                            ? (value) =>
                                  onStayMinutesChanged!(item.itemId, value)
                            : null,
                        // A lunch break or free rest without a place: the chosen
                        // food or drink place goes right after the stop before
                        // it, and the backend then drops the break.
                        onChooseFood:
                            item.itemKind == ItineraryItemKind.rest &&
                                item.poiId == null &&
                                canAddFood &&
                                previousItem != null
                            ? () => _addFood(context, previousItem)
                            : null,
                        actions: visitIndex < 0
                            ? const {}
                            : _actionsFor(
                                item,
                                visits.length,
                                canEditNow: canEditNow,
                              ),
                        onAction: (action) =>
                            _onStopAction(context, item, action),
                      ),
                    ),
                    if (item.itemId == lunchSlot && canAddFood)
                      Padding(
                        padding: const EdgeInsets.only(left: 36, bottom: 8),
                        child: Container(
                          key: const Key('lunch_card'),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: palette.ink.withValues(alpha: 0.05),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: ListTile(
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: palette.warningBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.restaurant_outlined,
                                size: 19,
                                color: palette.accent,
                              ),
                            ),
                            title: const Text('🍜 Bữa trưa?'),
                            subtitle: const Text(
                              'Thêm một quán ăn gần chặng này.',
                            ),
                            trailing: TextButton(
                              onPressed: () => _addFood(context, item),
                              child: const Text('Chọn quán'),
                            ),
                          ),
                        ),
                      ),
                  ];
                }),
                if (detail.returnLeg case final returnLeg?) ...[
                  if (returnLeg.durationMinutes > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ItineraryLegRow(
                        minutes: returnLeg.durationMinutes,
                        bufferMinutes: legBufferMinutes(
                          detail.items.lastOrNull?.plannedDeparture,
                          detail.validTo,
                          returnLeg.durationMinutes,
                        ),
                        meters: returnLeg.distanceMeters,
                        mode: returnLeg.transportMode,
                        destinationName: endLabel,
                        showWalkHint: false,
                      ),
                    ),
                  _BoundaryAnchorRow(
                    key: const Key('boundary_end_anchor'),
                    badge: endsAtStart ? 'B' : 'K',
                    badgeColor: ItineraryMap.colorOf(
                      endsAtStart
                          ? ItineraryMarkerKind.start
                          : ItineraryMarkerKind.end,
                    ),
                    timeLabel: switch (detail.validTo) {
                      final to? => tripClock(to),
                      null => null,
                    },
                    title: endLabel,
                  ),
                ],
                if (canAddFood && visits.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 36),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.primary,
                          side: BorderSide(color: palette.border),
                        ),
                        onPressed: () => _addFood(context, visits.last),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Thêm quán ăn'),
                      ),
                    ),
                  ),
                if (detail.canManage && stayRepository != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  ItineraryStays(
                    key: ValueKey(detail.itineraryId),
                    repository: stayRepository!,
                    itineraryId: detail.itineraryId,
                  ),
                ],
                // On a day of a trip the group covers every day.
                if (detail.canManage) ...[
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    key: const Key('create_travel_group_button'),
                    onPressed: state.isBusy
                        ? null
                        : () {
                            final destination = detail.items.isNotEmpty
                                ? detail.items
                                      .firstWhere(
                                        (item) =>
                                            item.poiName != null &&
                                            item.poiName!.isNotEmpty,
                                        orElse: () => detail.items.first,
                                      )
                                      .poiName
                                : null;
                            final dayTrip = trip;
                            final dateRange = dayTrip == null
                                ? tripSchedule(detail.validFrom, detail.validTo)
                                : '${tripDate(dayTrip.startDate)} – '
                                      '${tripDate(dayTrip.days.last.date)}';
                            context.push(
                              AppRoutes.createTravelGroup,
                              extra: CreateTravelGroupRouteArgs(
                                itineraryId: detail.itineraryId,
                                itineraryTitle:
                                    dayTrip?.title ??
                                    detail.title ??
                                    'Lịch trình #${detail.itineraryId}',
                                destination: destination,
                                dateRange: dateRange,
                              ),
                            );
                          },
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Tạo nhóm du lịch'),
                  ),
                  if (isMultiDay)
                    Text(
                      'Một nhóm dùng chung cho cả chuyến.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: hasStickyBar
          ? _StickyDetailBar(
              palette: palette,
              detail: detail,
              showAccept: showAccept,
              showNavigate: showNavigate,
              showEdit: canEditDay,
              isMultiDay: isMultiDay,
              isAcceptLocked: isAcceptLocked,
              currentDayLateMinutes: currentDayLateMinutes,
              isBusy: state.isBusy,
              reopened: state.reopened && isDraft,
              onAccept: onAccept ?? cubit.accept,
              onStartNavigation: () => context.push(
                AppRoutes.activeTripLive(detail.itineraryId),
                extra: detail,
              ),
              onOpenEditor: () => _openEditor(context, detail),
            )
          : null,
    );
  }

  static String? _provenanceLabel(ScheduleProvenance? provenance) {
    if (provenance == null) return null;
    if (provenance.solverOutcome == 'manual_order') return 'Thứ tự bạn chỉnh';
    if (provenance.isHeuristicFallback) return 'Chế độ nhanh';
    return 'Tối ưu lịch trình';
  }

  Set<ItineraryStopAction> _actionsFor(
    ItineraryDetailItem item,
    int visits, {
    required bool canEditNow,
  }) => {
    if (canEditNow && suggestionRepository != null) ItineraryStopAction.replace,
    if (canEditNow && visits > 1) ItineraryStopAction.remove,
    if (reviewRepository != null && item.poiId != null)
      ItineraryStopAction.reviews,
  };

  /// TM-234: the risk texts of a flagged stop, shown on its card.
  String? _riskTextOf(int itemId) {
    for (final stop in preTripCheck?.stops ?? const <PreTripStopRisk>[]) {
      if (stop.itineraryItemId == itemId) {
        return stop.risks.map((risk) => risk.text).join(' · ');
      }
    }
    return null;
  }

  Future<void> _replaceFlagged(
    BuildContext context,
    int itemId, {
    required bool indoorOnly,
  }) async {
    final item = state.detail?.items
        .where((candidate) => candidate.itemId == itemId)
        .firstOrNull;
    if (item == null) return;
    await _replaceStop(context, item, indoorOnly: indoorOnly);
  }

  Future<void> _replaceStop(
    BuildContext context,
    ItineraryDetailItem item, {
    bool indoorOnly = false,
  }) async {
    final poiId = item.poiId;
    if (poiId == null) return;
    if (item.isMandatory &&
        !await _confirmMandatoryChange(context, item, replacing: true)) {
      return;
    }
    if (!context.mounted) return;
    final chosen = await _pickSuggestion(
      context,
      SuggestionKind.replace,
      item,
      indoorOnly: indoorOnly,
    );
    if (chosen != null && context.mounted) {
      await context.read<ItineraryDetailCubit>().replaceStop(
        oldPoiId: poiId,
        newPoiId: chosen.poiId,
        poiName: chosen.name,
      );
    }
  }

  Future<void> _onStopAction(
    BuildContext context,
    ItineraryDetailItem item,
    ItineraryStopAction action,
  ) async {
    final poiId = item.poiId;
    if (poiId == null) return;
    switch (action) {
      case ItineraryStopAction.replace:
        await _replaceStop(context, item);
      case ItineraryStopAction.remove:
        if (item.isMandatory &&
            !await _confirmMandatoryChange(context, item, replacing: false)) {
          return;
        }
        if (!context.mounted) return;
        final reason = await _askRemovalReason(context);
        if (reason != null && context.mounted) {
          await context.read<ItineraryDetailCubit>().removeStop(poiId, reason);
        }
      case ItineraryStopAction.reviews:
        final reviews = reviewRepository;
        if (reviews == null) return;
        await showExternalReviewsSheet(
          context,
          repository: reviews,
          poiId: poiId,
          poiName: item.poiName ?? 'Địa điểm',
        );
    }
  }

  /// Removing or replacing a must-see stop is allowed, after a confirmation
  /// (spec D4).
  Future<bool> _confirmMandatoryChange(
    BuildContext context,
    ItineraryDetailItem item, {
    required bool replacing,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            replacing ? 'Thay điểm bạn đã chọn?' : 'Bỏ điểm bạn đã chọn?',
          ),
          content: Text(
            '${item.poiName ?? 'Địa điểm này'} là điểm bạn đã chọn khi lập lịch. '
            '${replacing ? 'Thay' : 'Bỏ'} nó thì lần tạo lại sau cũng sẽ không '
            'thêm lại.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Giữ lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(replacing ? 'Thay địa điểm' : 'Bỏ khỏi lịch'),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _addFood(BuildContext context, ItineraryDetailItem after) async {
    final afterPoiId = after.poiId;
    if (afterPoiId == null) return;
    final chosen = await _pickSuggestion(context, SuggestionKind.food, after);
    if (chosen != null && context.mounted) {
      await context.read<ItineraryDetailCubit>().insertStop(
        afterPoiId: afterPoiId,
        poiId: chosen.poiId,
        poiName: chosen.name,
      );
    }
  }

  Future<ItinerarySuggestion?> _pickSuggestion(
    BuildContext context,
    SuggestionKind kind,
    ItineraryDetailItem item, {
    bool indoorOnly = false,
  }) async {
    final repository = suggestionRepository;
    final detail = state.detail;
    if (repository == null || detail == null) return null;
    final names = {
      for (final visit in detail.visitItems) visit.poiId: visit.poiName,
    };
    final currentEndTime =
        detail.validTo ??
        (detail.items.isNotEmpty ? detail.items.last.plannedDeparture : null);
    return showItinerarySuggestionsSheet(
      context,
      repository: repository,
      reviewRepository: reviewRepository,
      itineraryId: detail.itineraryId,
      kind: kind,
      itemId: item.itemId,
      indoorOnly: indoorOnly,
      stopName: (poiId) => names[poiId],
      currentEndTime: currentEndTime,
      anchorName: item.poiName,
    );
  }

  static String _statusLabel(String status) => switch (status) {
    'Draft' => 'Bản nháp',
    'Active' => 'Đang dùng',
    _ => itineraryStatusLabel(status),
  };

  Future<void> _regenerate(BuildContext context) async {
    final cubit = context.read<ItineraryDetailCubit>();
    final hasRestaurant = state.detail?.visitItems.any(
      (item) => item.isFood && !item.isMandatory,
    );
    final isAccepted = state.detail?.status != 'Draft';
    if (hasRestaurant == true || isAccepted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Tạo lại lịch trình?'),
          content: Text(
            [
              if (isAccepted)
                'Lịch trình này đã được chấp nhận. Tạo lại thì lịch trở về bản '
                    'nháp và bạn cần chấp nhận lại.',
              if (hasRestaurant == true)
                'Lịch trình mới được tạo lại từ yêu cầu ban đầu, nên các quán '
                    'ăn bạn đã thêm sẽ không được giữ lại.',
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Giữ lịch hiện tại'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Tạo lại'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await cubit.regenerate();
    final regenerated = cubit.state.detail;
    if (regenerated != null) onRegenerated?.call(regenerated);
  }

  Future<void> _openEditor(BuildContext context, ItineraryDetail detail) async {
    final edit = await showModalBottomSheet<_ItemsEdit>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditItemsSheet(items: detail.visitItems),
    );
    if (edit != null && context.mounted) {
      await context.read<ItineraryDetailCubit>().reorder(
        edit.orderedPoiIds,
        removalReasons: edit.removalReasons,
      );
    }
  }
}

final class _HeaderActionPill extends StatelessWidget {
  const _HeaderActionPill({
    required this.palette,
    required this.label,
    required this.onTap,
    this.icon,
    this.heroStyle = false,
  });

  final CoastalPalette palette;
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool heroStyle;

  @override
  Widget build(BuildContext context) {
    final bg = heroStyle
        ? palette.onPrimary.withValues(alpha: 0.14)
        : palette.surface;
    final fg = heroStyle
        ? (onTap == null
              ? palette.onPrimary.withValues(alpha: 0.5)
              : palette.onPrimary)
        : (onTap == null ? palette.secondary : palette.ink);
    final sideColor = heroStyle
        ? palette.onPrimary.withValues(alpha: 0.24)
        : palette.border;
    return Material(
      color: bg,
      shape: StadiumBorder(side: BorderSide(color: sideColor)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon case final iconData?) ...[
                Icon(iconData, size: 13, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.label, required this.bg, required this.fg});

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

TripDaySummary? _currentTripDayOf(MultiDayTrip? trip, ItineraryDetail detail) {
  if (trip == null) return null;
  for (final day in trip.days) {
    if (day.itineraryId == detail.itineraryId) return day;
  }
  if (detail.dayNo case final dayNo?) {
    for (final day in trip.days) {
      if (day.dayNo == dayNo) return day;
    }
  }
  return null;
}

bool _isClosedTripDay(MultiDayTrip? trip, ItineraryDetail detail) {
  if (detail.tripId == null) return false;
  final day = _currentTripDayOf(trip, detail);
  return day != null &&
      (day.status == 'Completed' || day.status == 'Cancelled');
}

final class _StickyDetailBar extends StatelessWidget {
  const _StickyDetailBar({
    required this.palette,
    required this.detail,
    required this.showAccept,
    required this.showNavigate,
    required this.showEdit,
    required this.isMultiDay,
    required this.isAcceptLocked,
    required this.currentDayLateMinutes,
    required this.isBusy,
    required this.reopened,
    required this.onAccept,
    required this.onStartNavigation,
    required this.onOpenEditor,
  });

  final CoastalPalette palette;
  final ItineraryDetail detail;
  final bool showAccept;
  final bool showNavigate;
  final bool showEdit;
  final bool isMultiDay;
  final bool isAcceptLocked;
  final int currentDayLateMinutes;
  final bool isBusy;
  final bool reopened;
  final VoidCallback onAccept;
  final VoidCallback onStartNavigation;
  final VoidCallback onOpenEditor;

  @override
  Widget build(BuildContext context) {
    final reorderButton = OutlinedButton.icon(
      key: const Key('reorder_stops_button'),
      style: OutlinedButton.styleFrom(
        backgroundColor: palette.softAccent.withValues(alpha: 0.55),
        foregroundColor: palette.primary,
        side: BorderSide(color: palette.primary.withValues(alpha: 0.25)),
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: isBusy ? null : onOpenEditor,
      icon: const Icon(Icons.swap_vert, size: 18),
      label: const Text('Sắp xếp'),
    );

    final navigateButton = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: palette.onPrimary,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: isBusy ? null : onStartNavigation,
      icon: const Icon(Icons.navigation_rounded, size: 18),
      label: const Text('Bắt đầu dẫn đường', textAlign: TextAlign.center),
    );

    final acceptLabel = isMultiDay
        ? (currentDayLateMinutes > 0
              ? 'Chấp nhận cả chuyến (về trễ $currentDayLateMinutes phút)'
              : 'Chấp nhận cả chuyến')
        : (detail.overflow?.lateMinutes ?? 0) > 0
        ? 'Chấp nhận (về trễ ${detail.overflow!.lateMinutes} phút)'
        : 'Chấp nhận lịch trình';

    final acceptButton = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: palette.onPrimary,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: (isBusy || isAcceptLocked) ? null : onAccept,
      child: Text(acceptLabel, textAlign: TextAlign.center),
    );

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          top: BorderSide(color: palette.border.withValues(alpha: 0.7)),
        ),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (detail.isNavigationInProgress) ...[
                Text(
                  'Chuyến đi đang được dẫn đường trên ứng dụng. Hãy kết thúc chuyến '
                  'đi trước khi thay đổi địa điểm.',
                  key: const Key('navigation_in_progress_notice'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: palette.secondary),
                ),
                if (showNavigate) const SizedBox(height: 8),
              ],
              if (reopened && showAccept) ...[
                Text(
                  'Đã lưu. Lịch đang là bản nháp, hãy chấp nhận lại.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: palette.ink),
                ),
                const SizedBox(height: 8),
              ],
              if (showNavigate && showAccept) ...[
                Row(
                  children: [
                    if (showEdit) ...[reorderButton, const SizedBox(width: 10)],
                    Expanded(child: navigateButton),
                  ],
                ),
                const SizedBox(height: 8),
                acceptButton,
              ] else if (showAccept || showNavigate || showEdit)
                Row(
                  children: [
                    if (showEdit) ...[
                      reorderButton,
                      if (showAccept || showNavigate) const SizedBox(width: 10),
                    ],
                    if (showNavigate) Expanded(child: navigateButton),
                    if (showAccept) Expanded(child: acceptButton),
                  ],
                ),
              if (showAccept) ...[
                const SizedBox(height: 6),
                Text(
                  'Chấp nhận lịch trình để bắt đầu dẫn đường.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: palette.secondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// What the editor sheet returns on "Lưu thay đổi": the kept stops in order
/// and why each dropped stop was dropped.
typedef _ItemsEdit = ({
  List<int> orderedPoiIds,
  Map<int, StopRemovalReason> removalReasons,
});

/// Asks why a stop is being removed. Picking a reason is the confirmation:
/// closing the sheet returns null and the stop stays.
Future<StopRemovalReason?> _askRemovalReason(BuildContext context) =>
    showModalBottomSheet<StopRemovalReason>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text(
                'Vì sao bạn bỏ điểm này?',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final (reason, label) in const [
              (StopRemovalReason.notInterested, 'Không thích'),
              (StopRemovalReason.noTime, 'Không đủ thời gian'),
              (StopRemovalReason.alreadyVisited, 'Đã đi rồi'),
            ])
              ListTile(
                title: Text(label),
                onTap: () => Navigator.of(context).pop(reason),
              ),
          ],
        ),
      ),
    );

final class _EditItemsSheet extends StatefulWidget {
  const _EditItemsSheet({required this.items});

  final List<ItineraryDetailItem> items;

  @override
  State<_EditItemsSheet> createState() => _EditItemsSheetState();
}

final class _EditItemsSheetState extends State<_EditItemsSheet> {
  late final List<ItineraryDetailItem> _items = [...widget.items];
  final _removalReasons = <int, StopRemovalReason>{};

  void _moveBy(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _items.length) return;
    setState(() {
      final item = _items.removeAt(index);
      _items.insert(target, item);
    });
  }

  void _resetChanges() {
    setState(() {
      _items
        ..clear()
        ..addAll(widget.items);
      _removalReasons.clear();
    });
  }

  bool get _hasChanges {
    if (_items.length != widget.items.length) return true;
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].itemId != widget.items[i].itemId) return true;
    }
    return false;
  }

  Future<void> _remove(ItineraryDetailItem item) async {
    final reason = await _askRemovalReason(context);
    if (reason == null || !mounted) return;
    setState(() {
      _items.remove(item);
      _removalReasons[item.poiId!] = reason;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Điều chỉnh địa điểm',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontFamily: AppTypography.displayFont,
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Kéo biểu tượng ☰ hoặc bấm ↑ ↓ để đổi thứ tự. Sau khi lưu, giờ đến và các điểm nghỉ sẽ được tính lại.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: palette.secondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: _items.length,
                onReorderItem: (oldIndex, newIndex) => setState(() {
                  final item = _items.removeAt(oldIndex);
                  _items.insert(newIndex, item);
                }),
                itemBuilder: (context, index) {
                  final item = _items[index];
                  final name = item.poiName ?? 'Điểm tham quan';
                  final badgeColor = item.isFood
                      ? const Color(0xFFD97706)
                      : palette.primary;
                  return Container(
                    key: ValueKey(item.itemId),
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.drag_handle_rounded,
                              size: 20,
                              color: palette.secondary,
                            ),
                          ),
                        ),
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: badgeColor,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.ink,
                                ),
                              ),
                              Text(
                                item.isMandatory ? 'Bạn chọn' : 'Gợi ý',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Đưa $name lên trên',
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 34,
                            height: 34,
                          ),
                          onPressed: index > 0
                              ? () => _moveBy(index, -1)
                              : null,
                          icon: const Icon(
                            Icons.arrow_upward_rounded,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Đưa $name xuống dưới',
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 34,
                            height: 34,
                          ),
                          onPressed: index < _items.length - 1
                              ? () => _moveBy(index, 1)
                              : null,
                          icon: const Icon(
                            Icons.arrow_downward_rounded,
                            size: 18,
                          ),
                        ),
                        if (item.isMandatory)
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: Center(
                              child: Icon(
                                Icons.lock_outline,
                                size: 18,
                                color: palette.secondary,
                              ),
                            ),
                          )
                        else
                          IconButton(
                            tooltip: 'Bỏ ${item.poiName ?? 'địa điểm'}',
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 34,
                              height: 34,
                            ),
                            onPressed: () => _remove(item),
                            icon: Icon(
                              Icons.remove_circle_outline,
                              size: 19,
                              color: palette.error,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                if (_hasChanges) ...[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.ink,
                      side: BorderSide(color: palette.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: _resetChanges,
                    child: const Text('Đặt lại'),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: palette.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: _items.isEmpty
                        ? null
                        : () => Navigator.of(context).pop((
                            orderedPoiIds: _items
                                .map((item) => item.poiId!)
                                .toList(),
                            removalReasons:
                                Map<int, StopRemovalReason>.unmodifiable(
                                  _removalReasons,
                                ),
                          )),
                    child: const Text('Lưu thay đổi'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

bool _isVisibleMotorbikeLeg(ItineraryBoundaryLeg? leg) => switch (leg) {
  ItineraryBoundaryLeg(
    durationMinutes: > 0,
    transportMode: TransportMode.motorbike,
  ) =>
    true,
  _ => false,
};

final class _BoundaryAnchorRow extends StatelessWidget {
  const _BoundaryAnchorRow({
    required this.badge,
    required this.badgeColor,
    required this.title,
    this.timeLabel,
    super.key,
  });

  final String badge;
  final Color badgeColor;
  final String? timeLabel;
  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: badgeColor,
              shape: BoxShape.circle,
            ),
            child: Text(
              badge,
              style: TextStyle(
                color: palette.onPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (timeLabel case final label?) ...[
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: palette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class _DraftOverflowBanner extends StatelessWidget {
  const _DraftOverflowBanner({
    required this.palette,
    required this.overflow,
    required this.unplacedNames,
  });

  final CoastalPalette palette;
  final ItineraryOverflow overflow;
  final Map<int, String> unplacedNames;

  @override
  Widget build(BuildContext context) {
    final plannedStr = overflow.plannedReturnUtc != null
        ? tripClock(overflow.plannedReturnUtc!)
        : null;
    final windowEndStr = tripClock(overflow.windowEndUtc);
    return Container(
      key: const Key('draft_overflow_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.warningBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.warningText.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: palette.warningText,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  overflow.lateMinutes > 0
                      ? 'Lịch trình hiện tại về trễ ${overflow.lateMinutes} phút'
                      : 'Một số điểm chưa xếp được vào khung giờ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.warningText,
                  ),
                ),
              ),
            ],
          ),
          if (plannedStr != null) ...[
            const SizedBox(height: 4),
            Text(
              'Dự kiến về lúc $plannedStr (khung giờ kết thúc $windowEndStr).',
              style: TextStyle(fontSize: 12, color: palette.warningText),
            ),
          ],
          if (overflow.unplacedPoiIds.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Không xếp được: ${unplacedSummary(overflow.unplacedPoiIds, unplacedNames)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.warningText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The places the draft could not fit, by name. A place whose name could not
/// be loaded is counted instead of shown by its id.
@visibleForTesting
/// Says the day already has as many sightseeing places as the traveler's pace
/// allows (the planner stops there too); null otherwise.
String? paceFullNote(ItinerarySuggestions fill) {
  final label = switch (fill.travelPace) {
    'Relaxed' => 'Thư thả',
    'Moderate' => 'Vừa phải',
    'Fast' => 'Nhanh',
    _ => null,
  };
  final count = fill.paceStopCount;
  final limit = fill.paceStopLimit;
  if (label == null || count == null || limit == null || count < limit) {
    return null;
  }
  return 'Bạn đã có $count điểm tham quan, đủ cho nhịp $label. '
      'Bạn muốn thêm điểm hay về sớm?';
}

String unplacedSummary(List<int> poiIds, Map<int, String> names) {
  final known = [for (final id in poiIds) ?names[id]];
  final unknown = poiIds.length - known.length;
  if (unknown == 0) return known.join(', ');
  final rest = known.isEmpty
      ? '$unknown điểm đã chọn'
      : '$unknown điểm đã chọn khác';
  return [...known, rest].join(', ');
}

final class _SpareTimeFillBanner extends StatelessWidget {
  const _SpareTimeFillBanner({
    required this.palette,
    required this.windowEndUtc,
    required this.spareMinutes,
    this.paceNote,
    required this.suggestions,
    required this.selectedPoiIds,
    required this.busy,
    this.onTogglePoi,
    this.onAccept,
    this.onDismiss,
  });

  final CoastalPalette palette;
  final DateTime windowEndUtc;
  final int spareMinutes;
  final String? paceNote;
  final List<ItinerarySuggestion> suggestions;
  final Set<int> selectedPoiIds;
  final bool busy;
  final void Function(int poiId, bool selected)? onTogglePoi;
  final VoidCallback? onAccept;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final windowEndStr = tripClock(windowEndUtc);
    final durationLabel = vietnameseCompactDuration(spareMinutes);
    final selectedCount = selectedPoiIds.length;
    return Container(
      key: const Key('spare_time_fill_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thời gian còn nhiều · dư $durationLabel (trước $windowEndStr)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (paceNote case final note?) ...[
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.secondary,
                        ),
                      ),
                    ],
                    Text(
                      'Gợi ý thêm điểm tiện đường:',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                key: const Key('close_fill_suggestions_button'),
                borderRadius: BorderRadius.circular(8),
                onTap: busy ? null : onDismiss,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 16, color: palette.secondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in suggestions) ...[
            Builder(
              builder: (context) {
                final checked = selectedPoiIds.contains(item.poiId);
                final thumbUrl = item.thumbnailUrl?.trim();
                final categoryLabel = formatPoiCategoryVi(item.category);
                final subtitle = [
                  ?categoryLabel,
                  if (item.stayDurationMinutes case final mins?) '${mins}p',
                  if (item.estimatedCost case final cost?)
                    cost <= 0 ? 'Miễn phí' : formatVnd(cost),
                ].join(' · ');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: checked
                        ? palette.softAccent.withValues(alpha: 0.45)
                        : palette.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: checked ? palette.primary : palette.border,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: Key('fill_suggestion_checkbox_${item.poiId}'),
                      onTap: busy
                          ? null
                          : () => onTogglePoi?.call(item.poiId, !checked),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: checked
                                    ? palette.primary
                                    : palette.surface,
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: checked
                                      ? palette.primary
                                      : palette.border,
                                ),
                              ),
                              child: checked
                                  ? const Icon(
                                      Icons.check,
                                      size: 13,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            if (thumbUrl != null && thumbUrl.isNotEmpty)
                              Image.network(
                                thumbUrl,
                                key: Key('fill_thumbnail_${item.poiId}'),
                                width: 40,
                                height: 40,
                                fit: BoxFit.cover,
                                frameBuilder: (context, child, frame, _) =>
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: child,
                                      ),
                                    ),
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: palette.ink,
                                    ),
                                  ),
                                  if (subtitle.isNotEmpty)
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: palette.secondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  key: const Key('dismiss_fill_suggestions_button'),
                  onPressed: busy ? null : onDismiss,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  child: const Text('Giữ nguyên'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: FilledButton(
                  key: const Key('accept_fill_suggestions_button'),
                  onPressed: busy || selectedPoiIds.isEmpty ? null : onAccept,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  child: Text(
                    selectedCount > 0
                        ? 'Thêm $selectedCount điểm'
                        : 'Thêm vào lịch',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
