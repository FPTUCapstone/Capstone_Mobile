import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' show MapboxStyles;
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/address_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/address_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_detail_route_extra.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/planning_poi_selection.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/travel_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/coastal_date_time_sheets.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/infeasible_schedule_dialog.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/late_plan_confirm_dialog.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/lodging_picker_sheet.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/multi_day_schedule_section.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_map.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';

final class CreateItineraryPage extends StatefulWidget {
  const CreateItineraryPage({
    this.initialStay,
    this.initialPoi,
    this.useMapbox,
    this.multiDayTripsEnabled,
    this.stayRepository,
    super.key,
  });

  final StayFacility? initialStay;
  final SelectablePoi? initialPoi;

  /// Defaults to whether a Mapbox token is configured; false renders the
  /// lightweight drawn radius preview (used in widget tests).
  final bool? useMapbox;

  /// Defaults to `AppConfig.multiDayTripsEnabled` (false when omitted).
  final bool? multiDayTripsEnabled;

  /// Lodging catalog used by the 2-4 day trip form.
  final StayRepository? stayRepository;

  @override
  State<CreateItineraryPage> createState() => _CreateItineraryPageState();
}

class _CreateItineraryPageState extends State<CreateItineraryPage> {
  static const _planningTimeZone = 'Asia/Ho_Chi_Minh';
  static const _quickExploreAreas = [
    'Sơn Trà',
    'Bà Nà Hills',
    'Hội An',
    'Ngũ Hành Sơn',
    'Cầu Rồng',
    'Mỹ Khê',
  ];
  static const _sessionPresets = <(String, String, TimeOfDay, TimeOfDay)>[
    (
      'morning',
      'Sáng',
      TimeOfDay(hour: 8, minute: 0),
      TimeOfDay(hour: 12, minute: 0),
    ),
    (
      'afternoon',
      'Chiều',
      TimeOfDay(hour: 13, minute: 30),
      TimeOfDay(hour: 17, minute: 30),
    ),
    (
      'full_day',
      'Cả ngày',
      TimeOfDay(hour: 8, minute: 0),
      TimeOfDay(hour: 17, minute: 0),
    ),
    (
      'evening',
      'Tối',
      TimeOfDay(hour: 17, minute: 30),
      TimeOfDay(hour: 21, minute: 30),
    ),
  ];
  static const _endQuickTimes = <(int, int)>[
    (11, 30),
    (12, 0),
    (16, 0),
    (17, 0),
    (17, 30),
    (18, 0),
    (20, 0),
    (21, 30),
    (22, 0),
  ];

  late final bool _useMapbox =
      widget.useMapbox ??
      (locateOptional<AppConfig>()?.mapboxAccessToken != null);
  late final bool _multiDayTripsEnabled =
      widget.multiDayTripsEnabled ??
      (locateOptional<AppConfig>()?.multiDayTripsEnabled ?? false);
  late final StayRepository? _stayRepository =
      widget.stayRepository ?? locateOptional<StayRepository>();

  DeviceLocation? _startLocation;
  String? _startLabel;
  PlanningPoiSelection _poiSelection = const PlanningPoiSelection();
  SelectablePoi? _endPoi;
  int _dayCount = 1;
  final _tripTitleController = TextEditingController();
  List<TripDayHours> _dayHours = const [];
  TripPlace? _lodgingPoi;
  String? _multiDayHoursError;

  SelectablePoi? get _explorationPoi => _poiSelection.explorationPoi;
  List<SelectablePoi> get _mandatoryPois => _poiSelection.mandatoryPois;
  late DateTime _startAt;
  late TimeOfDay _endTime;
  int? _availableMinutes = 480;
  int _lastValidMinutes = 480;
  String? _durationError;
  var _transportMode = TransportMode.motorbike;
  var _restPreference = RestPreference.auto;
  var _returnToStart = true;
  var _searchRadiusKm = 10.0;
  var _lunchBreak = false;
  double? _budgetVnd;
  String? _budgetError;
  final _budgetController = TextEditingController();
  String? _formError;
  bool _waitingForCurrentLocation = false;
  bool _isInfeasibleDialogOpen = false;

  /// A submit was refused for a missing place: those boxes turn red (BUG-17).
  bool _markMissingPlaces = false;
  final _scrollController = ScrollController();
  final _draftStore = locateOptional<CreateItineraryDraftStore>();

  @override
  void initState() {
    super.initState();
    _startAt = defaultItineraryStartAt();
    _endTime = TimeOfDay.fromDateTime(_startAt.add(const Duration(hours: 8)));
    _restoreDraft();
    if (widget.initialPoi case final poi?) {
      _poiSelection = _poiSelection.addSingle(poi, fromSearch: true);
    }
    if (_multiDayTripsEnabled && _dayCount > 1) {
      // After the first frame: the move shows a snack bar.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _moveTripStartOutOfThePast();
      });
    }
    // A stay passed to this page wins over the drafted start point.
    final stay = widget.initialStay;
    final start = stay?.startPoint;
    if (stay != null && start != null) {
      _startLocation = DeviceLocation(
        latitude: start.latitude,
        longitude: start.longitude,
      );
      final address = stay.address?.trim() ?? '';
      _startLabel = address.isEmpty ? stay.name : '${stay.name} · $address';
    }
  }

  /// Every edit goes through setState, so the draft is always current. Saving
  /// on dispose would be too late: "Tùy chỉnh lại" opens a second planning page
  /// while the first one is still on the stack.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _draftStore?.draft = (
      startLocation: _startLocation,
      startLabel: _startLabel,
      explorationPoi: _explorationPoi,
      endPoi: _endPoi,
      mandatoryPois: List.of(_mandatoryPois),
      startAt: _startAt,
      endTime: _endTime,
      availableMinutes: _availableMinutes,
      durationError: _durationError,
      transportMode: _transportMode,
      restPreference: _restPreference,
      returnToStart: _returnToStart,
      searchRadiusKm: _searchRadiusKm,
      lunchBreak: _lunchBreak,
      budgetText: _budgetController.text,
      budgetVnd: _budgetVnd,
      budgetError: _budgetError,
      dayCount: _dayCount,
      tripTitle: _tripTitleController.text,
      dayHours: List.of(_dayHours),
      lodgingPoi: _lodgingPoi,
    );
  }

  void _restoreDraft() {
    final draft = _draftStore?.draft;
    if (draft == null) return;
    _startLocation = draft.startLocation;
    _startLabel = draft.startLabel;
    _endPoi = draft.endPoi;
    final restoredDayCount = _multiDayTripsEnabled && draft.dayCount > 1
        ? draft.dayCount.clamp(1, 4)
        : 1;
    final baseSelection = PlanningPoiSelection(
      explorationPoi: draft.explorationPoi,
      mandatoryPois: List.of(draft.mandatoryPois),
      maxCount: PlanningPoiSelection.maxMandatoryPois * restoredDayCount,
    );
    _poiSelection = baseSelection
        .withMaxMandatoryPois(
          PlanningPoiSelection.maxMandatoryPois * restoredDayCount,
        )
        .selection;
    _dayCount = restoredDayCount;
    if (restoredDayCount > 1) {
      _tripTitleController.text = draft.tripTitle;
      _dayHours = _resizeDayHours(draft.dayHours, restoredDayCount);
      _lodgingPoi = draft.lodgingPoi;
    } else {
      _tripTitleController.text = '';
      _dayHours = const [];
      _lodgingPoi = null;
    }
    _startAt = _upcomingStart(draft.startAt);
    _endTime = draft.endTime;
    _availableMinutes = draft.availableMinutes;
    if (draft.availableMinutes case final mins?) {
      _lastValidMinutes = mins;
    }
    _durationError = draft.durationError;
    _transportMode = draft.transportMode;
    _restPreference = draft.restPreference;
    _returnToStart = draft.returnToStart;
    _searchRadiusKm = draft.searchRadiusKm;
    _lunchBreak = draft.lunchBreak;
    _budgetController.text = draft.budgetText;
    _budgetVnd = draft.budgetVnd;
    _budgetError = draft.budgetError;
    // Persist the sanitized 1-day draft when the feature flag is off.
    if (!_multiDayTripsEnabled && draft.dayCount > 1) {
      _draftStore?.draft = (
        startLocation: _startLocation,
        startLabel: _startLabel,
        explorationPoi: _explorationPoi,
        endPoi: _endPoi,
        mandatoryPois: List.of(_mandatoryPois),
        startAt: _startAt,
        endTime: _endTime,
        availableMinutes: _availableMinutes,
        durationError: _durationError,
        transportMode: _transportMode,
        restPreference: _restPreference,
        returnToStart: _returnToStart,
        searchRadiusKm: _searchRadiusKm,
        lunchBreak: _lunchBreak,
        budgetText: _budgetController.text,
        budgetVnd: _budgetVnd,
        budgetError: _budgetError,
        dayCount: 1,
        tripTitle: '',
        dayHours: const [],
        lodgingPoi: null,
      );
    }
  }

  static List<TripDayHours> _resizeDayHours(
    List<TripDayHours> current,
    int count,
  ) => List<TripDayHours>.generate(
    count,
    (index) => index < current.length ? current[index] : TripDayHours.standard,
  );

  /// A drafted start that has passed moves to tomorrow at the same time.
  DateTime _upcomingStart(DateTime drafted) {
    final now = planningWallClockNow();
    final wallClock = DateTime.utc(
      drafted.year,
      drafted.month,
      drafted.day,
      drafted.hour,
      drafted.minute,
    );
    if (wallClock.isAfter(now)) return drafted;
    return DateTime.utc(
      now.year,
      now.month,
      now.day + 1,
      drafted.hour,
      drafted.minute,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _budgetController.dispose();
    _tripTitleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return MultiBlocListener(
      listeners: [
        BlocListener<PoiSearchCubit, PoiSearchState>(
          listener: (context, state) {
            final location = state.currentLocation;
            if (_waitingForCurrentLocation && location != null) {
              setState(() {
                _waitingForCurrentLocation = false;
                _startLocation = location;
                _startLabel = 'Vị trí hiện tại';
              });
            }
            if (state.status == PoiSearchStatus.failure &&
                state.message != null) {
              setState(() => _waitingForCurrentLocation = false);
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(state.message!)));
            }
          },
        ),
        // The reason is shown above the form, out of sight from the button. Only
        // the first failure scrolls: the retry countdown emits one per second.
        BlocListener<CreateItineraryCubit, CreateItineraryState>(
          listenWhen: (previous, current) =>
              previous.status == CreateItineraryStatus.generating &&
              current.status == CreateItineraryStatus.failure,
          listener: (_, _) => _scrollToPlaces(),
        ),
        BlocListener<CreateItineraryCubit, CreateItineraryState>(
          listener: (context, state) {
            if (state.status == CreateItineraryStatus.failure &&
                state.message != null) {
              setState(() => _formError = state.message);
              if (state.isConstraintFailure &&
                  !state.isMultiDayFailure &&
                  !_isInfeasibleDialogOpen) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _showInfeasibleDialog(state);
                });
              }
            }
            if (state.latePlan case final latePlan?) {
              _showLatePlanDialog(latePlan);
            }
            if (state.status == CreateItineraryStatus.success &&
                state.tripResult != null &&
                state.tripResult!.days.isNotEmpty) {
              final trip = state.tripResult!;
              context.push(
                AppRoutes.itineraryDetailPath(trip.days.first.itineraryId),
                extra: ItineraryDetailRouteExtra(initialTrip: trip),
              );
            } else if (state.status == CreateItineraryStatus.success &&
                state.result != null) {
              context.pushNamed(
                AppRouteNames.itineraryDetail,
                pathParameters: {
                  'itineraryId': state.result!.itineraryId.toString(),
                },
                // UC-10: tells the detail page to refresh the AI sentences.
                extra: state.result!.pendingExplanation(DateTime.now()),
              );
            }
          },
        ),
      ],
      child: BlocBuilder<CreateItineraryCubit, CreateItineraryState>(
        builder: (context, itineraryState) {
          final isGenerating =
              itineraryState.status == CreateItineraryStatus.generating;
          final isLocating = context.select<PoiSearchCubit, bool>(
            (cubit) => cubit.state.status == PoiSearchStatus.locating,
          );
          return Scaffold(
            backgroundColor: palette.canvas,
            appBar: AppBar(
              backgroundColor: palette.canvas,
              foregroundColor: palette.ink,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              titleSpacing: Navigator.canPop(context) ? 0 : AppSpacing.md,
              title: Text(
                'Lập lịch trình',
                style: TextStyle(
                  fontFamily: AppTypography.displayFont,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
            ),
            body: SafeArea(
              top: false,
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    controller: _scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      4,
                      AppSpacing.md,
                      AppSpacing.xl,
                    ),
                    children: [
                      Text(
                        'Chọn điểm đến, thời gian và phương tiện — TripMate tự động sắp xếp cung đường hợp lý nhất.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.secondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_formError != null) ...[
                        AppAlert(
                          message: _formError!,
                          type: AppAlertType.error,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      if (_travelFeasibility case final travel?
                          when travel.isWarning) ...[
                        AppAlert(
                          message: travel.message,
                          type: AppAlertType.warning,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      _JourneyCard(
                        palette: palette,
                        startLabel: _startLabel,
                        hasStartLocation: _startLocation != null,
                        explorationName: _explorationPoi?.name,
                        endName: _endPoi?.name,
                        returnToStart: _returnToStart,
                        isLocating: isLocating,
                        enabled: !isGenerating,
                        quickAreas: _quickExploreAreas,
                        onCurrentLocation: isGenerating || isLocating
                            ? null
                            : _useCurrentLocation,
                        onChooseStart: isGenerating ? null : _showStartPicker,
                        onChooseExploration:
                            isGenerating || _startLocation == null
                            ? null
                            : () => _showPoiPicker(_PoiTarget.exploration),
                        onQuickAreaTap: isGenerating || _startLocation == null
                            ? null
                            : (area) => _showPoiPicker(
                                _PoiTarget.exploration,
                                initialQuery: area,
                              ),
                        onChooseEnd:
                            isGenerating ||
                                _returnToStart ||
                                _startLocation == null
                            ? null
                            : () => _showPoiPicker(_PoiTarget.end),
                        onReturnChanged: isGenerating
                            ? null
                            : (value) => setState(() => _returnToStart = value),
                        onClearStart: isGenerating
                            ? null
                            : () => setState(() {
                                _startLocation = null;
                                _startLabel = null;
                              }),
                        onClearExploration:
                            isGenerating || _explorationPoi == null
                            ? null
                            : () => setState(
                                () => _poiSelection = _poiSelection
                                    .removeMandatory(_explorationPoi!),
                              ),
                        markMissing: _markMissingPlaces,
                        endsWhereItStarts: _endsWhereItStarts,
                      ),
                      const SizedBox(height: 12),
                      _SearchRadiusMapCard(
                        palette: palette,
                        useMapbox: _useMapbox,
                        startLocation: _startLocation,
                        explorationPoi: _explorationPoi,
                        searchRadiusKm: _searchRadiusKm,
                        enabled: !isGenerating,
                        onRadiusChanged: (value) => setState(() {
                          _searchRadiusKm = value;
                        }),
                      ),
                      const SizedBox(height: 12),
                      if (_multiDayTripsEnabled) ...[
                        MultiDayCountSelector(
                          palette: palette,
                          dayCount: _dayCount,
                          enabled: !isGenerating,
                          onChanged: _selectDayCount,
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_multiDayTripsEnabled && _dayCount > 1) ...[
                        MultiDayTripConfigCard(
                          palette: palette,
                          startDate: _startAt,
                          dayHours: _dayHours,
                          titleController: _tripTitleController,
                          lodging: _lodgingPoi,
                          enabled: !isGenerating,
                          canPickLodging: _stayRepository != null,
                          hoursError: _multiDayHoursError,
                          onTitleChanged: (_) => setState(() {
                            _formError = null;
                          }),
                          onPickLodging: _pickLodging,
                          onClearLodging: () => setState(() {
                            _lodgingPoi = null;
                            _formError = null;
                          }),
                          onPickDayStart: (index) =>
                              _pickMultiDayTime(index, isStart: true),
                          onPickDayEnd: (index) =>
                              _pickMultiDayTime(index, isStart: false),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _SettingsCard(
                        palette: palette,
                        isMultiDay: _dayCount > 1,
                        startAt: _startAt,
                        endTime: _endTime,
                        availableMinutes: _availableMinutes,
                        sessionPresets: _sessionPresets,
                        transportMode: _transportMode,
                        restPreference: _restPreference,
                        lunchBreak: _lunchBreak,
                        budgetController: _budgetController,
                        budgetError: _budgetError,
                        durationError: _durationError,
                        enabled: !isGenerating,
                        onPickDate: _pickStartDate,
                        onPickStartTime: _pickStartTimeOnly,
                        onPickEndTime: _pickEndTimeOnly,
                        onSessionPresetTap: _applySessionPreset,
                        onTransportChanged: (value) =>
                            setState(() => _transportMode = value),
                        onRestChanged: (value) =>
                            setState(() => _restPreference = value),
                        onLunchBreakChanged: (value) =>
                            setState(() => _lunchBreak = value),
                        onBudgetChanged: _updateBudget,
                      ),
                      const SizedBox(height: 12),
                      _MandatoryPois(
                        palette: palette,
                        pois: _mandatoryPois,
                        maxCount: _poiSelection.maxCount,
                        primaryPoiId: _explorationPoi?.id,
                        enabled: !isGenerating && _startLocation != null,
                        onAdd: () => _showPoiPicker(_PoiTarget.mandatory),
                        onMakePrimary: (poi) => setState(
                          () => _poiSelection = _poiSelection.setPrimary(poi),
                        ),
                        onRemove: (poi) => setState(
                          () => _poiSelection = _poiSelection.removeMandatory(
                            poi,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            bottomNavigationBar: _StickyPlanFooter(
              palette: palette,
              routeLabel: _explorationPoi != null
                  ? 'Đến: ${_explorationPoi!.name}'
                  : (_startLabel != null
                        ? 'Từ: $_startLabel'
                        : 'Chưa chọn hành trình'),
              hasRoute: _startLocation != null || _explorationPoi != null,
              startAt: _startAt,
              availableMinutes: _availableMinutes,
              dayCount: _dayCount,
              retryAfterSeconds: itineraryState.retryAfterSeconds,
              transportMode: _transportMode,
              searchRadiusKm: _searchRadiusKm,
              isGenerating: isGenerating,
              onSubmit: _submit,
            ),
          );
        },
      ),
    );
  }

  void _useCurrentLocation() {
    setState(() {
      _formError = null;
      _waitingForCurrentLocation = true;
    });
    context.read<PoiSearchCubit>().useCurrentLocation();
  }

  void _applySessionPreset(TimeOfDay start, TimeOfDay end) {
    final nextStart = DateTime(
      _startAt.year,
      _startAt.month,
      _startAt.day,
      start.hour,
      start.minute,
    );
    final evaluated = _evaluateTimeRange(start, end);
    setState(() {
      _formError = null;
      _startAt = nextStart;
      _endTime = end;
      _availableMinutes = evaluated.minutes;
      _durationError = evaluated.error;
      if (evaluated.minutes case final mins?) {
        _lastValidMinutes = mins;
      }
    });
  }

  static GeoPoint _pointOf(SelectablePoi poi) =>
      (latitude: poi.latitude, longitude: poi.longitude);

  /// Null for a multi-day trip: its places are spread over several days.
  TravelFeasibility? get _travelFeasibility {
    final start = _startLocation;
    final available = _availableMinutes;
    if (_dayCount > 1 || start == null || available == null) return null;
    final end = _returnToStart ? null : _endPoi;
    return estimateTravelFeasibility(
      start: (latitude: start.latitude, longitude: start.longitude),
      end: end == null ? null : _pointOf(end),
      places: [
        if (_explorationPoi case final exploration?) _pointOf(exploration),
        for (final poi in _mandatoryPois) _pointOf(poi),
      ],
      transportMode: _transportMode,
      availableMinutes: available,
      multiDayEnabled: _multiDayTripsEnabled,
    );
  }

  bool get _endsWhereItStarts {
    final start = _startLocation;
    final end = _endPoi;
    if (_returnToStart || start == null || end == null) return false;
    return _distanceKm(start, end) < samePlaceKm;
  }

  /// The day whose opening hours the pickers show (DN-01). A multi-day trip
  /// has several days, so it keeps today's hours.
  DateTime? get _visitDate => _dayCount > 1 ? null : _startAt;

  /// The hours each day of the trip visits places.
  List<TripDayHours> get _plannedDays => _dayCount > 1
      ? _resizeDayHours(_dayHours, _dayCount)
      : [
          TripDayHours(
            startMinutes: _startAt.hour * 60 + _startAt.minute,
            endMinutes: _endTime.hour * 60 + _endTime.minute,
          ),
        ];

  static ({int? minutes, bool nextDay, String? error}) _evaluateTimeRange(
    TimeOfDay start,
    TimeOfDay end,
  ) {
    final startTotal = start.hour * 60 + start.minute;
    final endTotal = end.hour * 60 + end.minute;
    final nextDay = endTotal <= startTotal;
    final total = nextDay
        ? 1440 - startTotal + endTotal
        : endTotal - startTotal;
    if (total < minAvailableMinutes) {
      return (
        minutes: null,
        nextDay: nextDay,
        error: 'Thời lượng tối thiểu là 1 giờ.',
      );
    }
    if (total > maxAvailableMinutes) {
      // 08:00 → 00:30 runs past midnight and is too long; 10:00 → 09:00 is
      // nobody's 23-hour day, the times are swapped (BUG-14).
      if (nextDay && end.hour >= 6) {
        return (
          minutes: null,
          nextDay: nextDay,
          error: 'Giờ kết thúc phải sau giờ xuất phát.',
        );
      }
      return (
        minutes: null,
        nextDay: nextDay,
        error: 'Lịch trình tối đa 16 giờ trong một ngày.',
      );
    }
    return (minutes: total, nextDay: nextDay, error: null);
  }

  static TimeOfDay _shiftTimeOfDay(TimeOfDay start, int deltaMinutes) {
    final total =
        (((start.hour * 60 + start.minute + deltaMinutes) % 1440) + 1440) %
        1440;
    return TimeOfDay(hour: total ~/ 60, minute: total % 60);
  }

  static String _formatDurationVi(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (m == 0) return '$h giờ';
    if (h == 0) return '$m phút';
    return '$h giờ $m phút';
  }

  void _updateBudget(String text) {
    final normalized = text.replaceAll(',', '').replaceAll('.', '').trim();
    if (normalized.isEmpty) {
      setState(() {
        _budgetVnd = null;
        _budgetError = null;
      });
      return;
    }

    final parsed = double.tryParse(normalized);
    setState(() {
      _budgetVnd = parsed != null && parsed.isFinite && parsed > 0
          ? parsed
          : null;
      _budgetError = _budgetVnd == null
          ? 'Nhập ngân sách lớn hơn 0 hoặc để trống.'
          : null;
    });
  }

  Future<void> _pickStartDate() async {
    final now = planningWallClockNow();
    final date = await showCoastalDatePickerSheet(
      context: context,
      initialDate: _startAt,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    setState(() {
      _startAt = DateTime(
        date.year,
        date.month,
        date.day,
        _startAt.hour,
        _startAt.minute,
      );
    });
  }

  Future<void> _pickStartTimeOnly() async {
    final time = await showCoastalTimePickerSheet(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startAt),
      selectedDate: _startAt,
      availableMinutes: _availableMinutes,
    );
    if (time == null || !mounted) return;
    var nextEnd = _endTime;
    var evaluated = _evaluateTimeRange(time, nextEnd);
    if (evaluated.error != null) {
      nextEnd = _shiftTimeOfDay(time, _lastValidMinutes);
      evaluated = _evaluateTimeRange(time, nextEnd);
    }
    setState(() {
      _formError = null;
      _startAt = DateTime(
        _startAt.year,
        _startAt.month,
        _startAt.day,
        time.hour,
        time.minute,
      );
      _endTime = nextEnd;
      _availableMinutes = evaluated.minutes;
      _durationError = evaluated.error;
      if (evaluated.minutes case final mins?) {
        _lastValidMinutes = mins;
      }
    });
  }

  Future<void> _pickEndTimeOnly() async {
    final startClock = TimeOfDay.fromDateTime(_startAt);
    final time = await showCoastalTimePickerSheet(
      context: context,
      title: 'Chọn giờ kết thúc',
      initialTime: _endTime,
      selectedDate: _startAt,
      quickTimes: _endQuickTimes,
      previewBuilder: (selected) {
        final res = _evaluateTimeRange(startClock, selected);
        if (res.error != null) return res.error;
        final mins = res.minutes!;
        final dayNote = res.nextDay ? 'sang ngày hôm sau' : 'cùng ngày';
        return 'Thời lượng ${_formatDurationVi(mins)} ($dayNote)';
      },
    );
    if (time == null || !mounted) return;
    final evaluated = _evaluateTimeRange(startClock, time);
    setState(() {
      _formError = null;
      _endTime = time;
      _availableMinutes = evaluated.minutes;
      _durationError = evaluated.error;
      if (evaluated.minutes case final mins?) {
        _lastValidMinutes = mins;
      }
    });
  }

  Future<void> _showStartPicker() async {
    // The sheet is a separate route outside this page's provider subtree, so
    // the page's cubits are handed to it explicitly.
    final poiSearchCubit = context.read<PoiSearchCubit>();
    final addressSearchCubit = context.read<AddressSearchCubit>();
    final choice = await showModalBottomSheet<_StartChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.white,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: poiSearchCubit),
          BlocProvider.value(value: addressSearchCubit),
        ],
        child: _StartPlacePickerSheet(
          near: _startLocation ?? poiSearchCubit.state.currentLocation,
          plannedDays: _plannedDays,
          visitDate: _visitDate,
        ),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() {
      _formError = null;
      _waitingForCurrentLocation = false;
      _startLocation = DeviceLocation(
        latitude: choice.latitude,
        longitude: choice.longitude,
      );
      _startLabel = choice.label;
    });
  }

  Future<void> _showPoiPicker(_PoiTarget target, {String? initialQuery}) async {
    // The sheet is a separate route outside this page's provider subtree, so
    // the page's cubit is handed to it explicitly.
    final poiSearchCubit = context.read<PoiSearchCubit>();
    final enableFavorites = target != _PoiTarget.end;
    final isExploration = target == _PoiTarget.exploration;
    final hasLockedPrimary =
        _poiSelection.explorationPoi != null &&
        _poiSelection.searchOriginIds.contains(
          _poiSelection.explorationPoi!.id,
        );
    final result = await showModalBottomSheet<_PoiPickerResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.white,
      builder: (_) => BlocProvider.value(
        value: poiSearchCubit,
        child: _PoiPickerSheet(
          near: switch (target) {
            _PoiTarget.mandatory when _explorationPoi != null => DeviceLocation(
              latitude: _explorationPoi!.latitude,
              longitude: _explorationPoi!.longitude,
            ),
            _ => _startLocation,
          },
          radiusKm: target == _PoiTarget.exploration && _startLocation != null
              ? maxSearchRadiusKm
              : null,
          isExploration: isExploration,
          excludeAccommodation: target != _PoiTarget.end,
          initialQuery: initialQuery,
          enableFavoritesTab: enableFavorites,
          primaryPoiId: _poiSelection.explorationPoi?.id,
          hasLockedPrimary: isExploration && hasLockedPrimary,
          initialFavoriteSelections: isExploration
              ? _poiSelection.favoriteOriginPois
              : const [],
          alreadySelectedIds: isExploration
              ? _poiSelection.searchOriginIds
              : {for (final p in _poiSelection.mandatoryPois) p.id},
          maxSelectableCount: isExploration
              ? _poiSelection.maxFavoritesForExploration
              : _poiSelection.remainingSlots,
          chosenPoiIds: target == _PoiTarget.end
              ? const {}
              : {for (final p in _poiSelection.mandatoryPois) p.id},
          plannedDays: _plannedDays,
          visitDate: _visitDate,
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (result.favorites case final pickedFavorites?) {
      setState(() {
        _formError = null;
        _poiSelection = isExploration
            ? _poiSelection.applyExplorationFavorites(pickedFavorites)
            : _poiSelection.appendMandatoryFavorites(pickedFavorites);
      });
      return;
    }
    final selected = result.single;
    if (selected == null) return;
    if (target != _PoiTarget.end &&
        _dayCount > 1 &&
        _lodgingPoi != null &&
        selected.id == _lodgingPoi!.poiId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Địa điểm này đang được chọn làm nơi ở.')),
      );
      return;
    }
    if (target == _PoiTarget.mandatory &&
        _poiSelection.isFull &&
        !_poiSelection.mandatoryPois.any((poi) => poi.id == selected.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tối đa ${_poiSelection.maxCount} điểm')),
      );
      return;
    }
    setState(() {
      _formError = null;
      switch (target) {
        case _PoiTarget.exploration:
          _poiSelection = _poiSelection.replacePrimary(selected);
        case _PoiTarget.mandatory:
          _poiSelection = _poiSelection.addSingle(selected, fromSearch: true);
        case _PoiTarget.end:
          _endPoi = selected;
      }
    });
  }

  ({
    DateTime startAt,
    TimeOfDay endTime,
    int? availableMinutes,
    String? durationError,
    String windowLabel,
    bool isNextDayOfSelected,
  })
  _tomorrowScheduleSpec() {
    final now = planningWallClockNow();
    final today = DateTime.utc(now.year, now.month, now.day);
    final selectedDay = DateTime.utc(
      _startAt.year,
      _startAt.month,
      _startAt.day,
    );
    final isNextDayOfSelected = selectedDay.isAfter(today);
    final targetDay = (isNextDayOfSelected ? selectedDay : today).add(
      const Duration(days: 1),
    );
    const startClock = TimeOfDay(hour: 8, minute: 0);
    final duration = (_availableMinutes ?? _lastValidMinutes).clamp(
      minAvailableMinutes,
      maxAvailableMinutes,
    );
    final endClock = _shiftTimeOfDay(startClock, duration);
    final evaluated = _evaluateTimeRange(startClock, endClock);
    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return (
      startAt: DateTime(targetDay.year, targetDay.month, targetDay.day, 8, 0),
      endTime: endClock,
      availableMinutes: evaluated.minutes,
      durationError: evaluated.error,
      windowLabel: '${fmt(startClock)} – ${fmt(endClock)}',
      isNextDayOfSelected: isNextDayOfSelected,
    );
  }

  Future<void> _showInfeasibleDialog(CreateItineraryState state) async {
    if (!mounted || _isInfeasibleDialogOpen || state.message == null) return;
    _isInfeasibleDialogOpen = true;
    final spec = _tomorrowScheduleSpec();
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (_) => InfeasibleScheduleDialog(
          message: state.message!,
          feasibility: state.feasibility,
          selectedMandatoryPois: List.of(_mandatoryPois),
          explorationPoiId: _explorationPoi?.id,
          tomorrowWindowLabel: spec.windowLabel,
          isNextDayOfSelected: spec.isNextDayOfSelected,
          onDropPois: _dropBlockedPoisAndResubmit,
          onScheduleTomorrow: _shiftToTomorrowAndResubmit,
          onStartEarlier: _startEarlierAndResubmit,
          onStartLater: _startEarlierAndResubmit,
        ),
      );
    } finally {
      _isInfeasibleDialogOpen = false;
    }
  }

  void _dropBlockedPoisAndResubmit(Set<int> dropIds) {
    if (!mounted) return;
    setState(() {
      _formError = null;
      _poiSelection = _poiSelection.dropMandatoryIds(dropIds);
    });
    if (_explorationPoi == null) {
      // Nothing is left to plan around (BUG-07).
      setState(() => _markMissingPlaces = true);
      _scrollToPlaces();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã bỏ điểm này. Hãy chọn khu vực khám phá khác.'),
        ),
      );
      return;
    }
    _submit();
  }

  Future<void> _showLatePlanDialog(VeryLatePlan plan) async {
    String two(int value) => value.toString().padLeft(2, '0');
    final choice = await showDialog<LatePlanChoice>(
      context: context,
      builder: (_) => LatePlanConfirmDialog(
        lateMinutes: plan.lateMinutes,
        endTime: '${two(_endTime.hour)}:${two(_endTime.minute)}',
        dropNames: [
          for (final poi in _mandatoryPois)
            if (plan.droppedPoiIds.contains(poi.id)) poi.name,
        ],
        canSwitchToMotorbike: _transportMode == TransportMode.walking,
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case LatePlanChoice.dropPlaces:
        _dropBlockedPoisAndResubmit(plan.droppedPoiIds.toSet());
      case LatePlanChoice.switchToMotorbike:
        setState(() => _transportMode = TransportMode.motorbike);
        _submit();
      case LatePlanChoice.createAnyway:
        _submit(acceptLate: true);
    }
  }

  void _scrollToPlaces() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _shiftToTomorrowAndResubmit() {
    if (!mounted) return;
    final spec = _tomorrowScheduleSpec();
    setState(() {
      _formError = null;
      _startAt = spec.startAt;
      _endTime = spec.endTime;
      _availableMinutes = spec.availableMinutes;
      _durationError = spec.durationError;
      if (spec.availableMinutes case final mins?) {
        _lastValidMinutes = mins;
      }
    });
    _submit();
  }

  /// The start and window the server suggested for places that close too early.
  void _startEarlierAndResubmit(PlanOption option) {
    if (!mounted) return;
    final startAt = planningWallClockNow(option.startAtUtc);
    final endAt = startAt.add(Duration(minutes: option.availableMinutes));
    setState(() {
      _formError = null;
      _startAt = startAt;
      _endTime = TimeOfDay(hour: endAt.hour, minute: endAt.minute);
      _availableMinutes = option.availableMinutes;
      _lastValidMinutes = option.availableMinutes;
      _durationError = null;
    });
    _submit();
  }

  void _selectDayCount(int nextDays) {
    final clamped = nextDays.clamp(1, 4);
    if (clamped == _dayCount) return;
    final wasSingleDay = _dayCount == 1;
    final trimmed = _poiSelection.withMaxMandatoryPois(
      PlanningPoiSelection.maxMandatoryPois * clamped,
    );
    setState(() {
      _formError = null;
      _multiDayHoursError = null;
      _dayCount = clamped;
      _poiSelection = trimmed.selection;
      if (clamped > 1) {
        _dayHours = _resizeDayHours(_dayHours, clamped);
        final stay = widget.initialStay;
        if (_lodgingPoi == null &&
            stay != null &&
            !_mandatoryPois.any((p) => p.id == stay.poiId)) {
          _lodgingPoi = TripPlace(poiId: stay.poiId, name: stay.name);
        }
      } else {
        _dayHours = const [];
      }
    });
    if (wasSingleDay && clamped > 1) _moveTripStartOutOfThePast();
    if (trimmed.droppedCount > 0 && mounted) {
      final kept = trimmed.selection.mandatoryPois.length;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Đã giữ $kept điểm (ưu tiên điểm khám phá chính) theo giới hạn tối đa cho $clamped ngày.',
            ),
          ),
        );
    }
  }

  /// Day 1 defaults to 08:00, which is already over for a trip that starts
  /// today after that hour. Moves the start date forward and says so.
  void _moveTripStartOutOfThePast() {
    if (_dayHours.isEmpty) return;
    final moved = firstTripStartDate(
      selected: _startAt,
      day1: _dayHours.first,
      now: planningWallClockNow(),
    );
    if (moved == _startAt) return;
    setState(() => _startAt = moved);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Giờ bắt đầu Ngày 1 hôm nay đã qua, đã chuyển ngày đi sang '
          '${moved.day.toString().padLeft(2, '0')}/'
          '${moved.month.toString().padLeft(2, '0')}.',
        ),
      ),
    );
  }

  Future<void> _pickLodging() async {
    final repo = _stayRepository;
    if (repo == null) return;
    final picked = await showLodgingPickerSheet(
      context,
      repository: repo,
      excludedPoiIds: {for (final p in _mandatoryPois) p.id},
    );
    if (picked == null || !mounted) return;
    setState(() {
      _formError = null;
      _lodgingPoi = picked;
    });
  }

  Future<void> _pickMultiDayTime(int dayIndex, {required bool isStart}) async {
    if (dayIndex < 0 || dayIndex >= _dayHours.length) return;
    final current = _dayHours[dayIndex];
    final initialMinutes = isStart ? current.startMinutes : current.endMinutes;
    final picked = await showCoastalTimePickerSheet(
      context: context,
      title: isStart
          ? 'Giờ bắt đầu Ngày ${dayIndex + 1}'
          : 'Giờ kết thúc Ngày ${dayIndex + 1}',
      initialTime: TimeOfDay(
        hour: initialMinutes ~/ 60,
        minute: initialMinutes % 60,
      ),
      selectedDate: _startAt.add(Duration(days: dayIndex)),
    );
    if (picked == null || !mounted) return;
    final minutes = picked.hour * 60 + picked.minute;
    final updated = isStart
        ? TripDayHours(startMinutes: minutes, endMinutes: current.endMinutes)
        : TripDayHours(startMinutes: current.startMinutes, endMinutes: minutes);
    final nextList = List<TripDayHours>.of(_dayHours)..[dayIndex] = updated;
    setState(() {
      _formError = null;
      _dayHours = nextList;
      _multiDayHoursError = _validateMultiDayHours(nextList);
    });
  }

  static String? _validateMultiDayHours(List<TripDayHours> days) {
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      if (day.endMinutes <= day.startMinutes) {
        return 'Ngày ${i + 1}: giờ kết thúc phải sau giờ bắt đầu trong cùng ngày.';
      }
      if (day.durationMinutes < minAvailableMinutes) {
        return 'Ngày ${i + 1}: thời lượng tối thiểu là 1 giờ.';
      }
      if (day.durationMinutes > maxAvailableMinutes) {
        return 'Ngày ${i + 1}: thời lượng tối đa là 16 giờ.';
      }
    }
    return null;
  }

  /// [acceptLate]: the Traveler has already said yes to a plan that is back
  /// late.
  void _submit({bool acceptLate = false}) {
    final startLocation = _startLocation;
    final explorationPoi = _explorationPoi;
    if (startLocation == null || explorationPoi == null) {
      setState(() {
        _formError = 'Vui lòng chọn điểm xuất phát và khu vực khám phá.';
        _markMissingPlaces = true;
      });
      _scrollToPlaces();
      return;
    }

    if (!_returnToStart && _endPoi == null) {
      setState(() {
        _formError =
            'Vui lòng chọn điểm kết thúc hoặc bật "Quay về điểm xuất phát".';
        _markMissingPlaces = true;
      });
      _scrollToPlaces();
      return;
    }

    if (_budgetError != null) {
      setState(() => _formError = _budgetError);
      return;
    }

    if (_multiDayTripsEnabled && _dayCount > 1) {
      final days = _resizeDayHours(_dayHours, _dayCount);
      final hoursError = _validateMultiDayHours(days);
      if (hoursError != null) {
        setState(() {
          _multiDayHoursError = hoursError;
          _formError = hoursError;
        });
        return;
      }
      final day1Start = DateTime.utc(
        _startAt.year,
        _startAt.month,
        _startAt.day,
        days.first.startMinutes ~/ 60,
        days.first.startMinutes % 60,
      );
      if (day1Start.isBefore(planningWallClockNow())) {
        setState(() {
          _formError = 'Thời gian bắt đầu Ngày 1 không được ở quá khứ.';
        });
        return;
      }
      context.read<CreateItineraryCubit>().generateTrip(
        CreateTripRequest(
          title: _tripTitleController.text,
          startDate: DateTime(_startAt.year, _startAt.month, _startAt.day),
          days: days,
          timeZoneId: _planningTimeZone,
          startLatitude: startLocation.latitude,
          startLongitude: startLocation.longitude,
          startLocationName: normalizeStartLocationName(_startLabel),
          explorationLatitude: explorationPoi.latitude,
          explorationLongitude: explorationPoi.longitude,
          searchRadiusKm: _searchRadiusKm,
          endPoiId: _returnToStart ? null : _endPoi?.id,
          lodgingPoiId: _lodgingPoi?.poiId,
          transportMode: _transportMode,
          budgetVnd: _budgetVnd,
          mandatoryPoiIds: _mandatoryPois.map((poi) => poi.id).toList(),
          restPreference: _restPreference,
          lunchBreak: _lunchBreak,
        ),
      );
      return;
    }

    final availableMinutes = _availableMinutes;
    if (availableMinutes == null) {
      setState(() => _formError = _durationError);
      return;
    }

    context.read<CreateItineraryCubit>().generate(
      ItineraryGenerationRequest(
        startAt: formatPlanningDateTime(_startAt),
        timeZoneId: _planningTimeZone,
        startLatitude: startLocation.latitude,
        startLongitude: startLocation.longitude,
        explorationLatitude: explorationPoi.latitude,
        explorationLongitude: explorationPoi.longitude,
        endPoiId: _returnToStart ? null : _endPoi?.id,
        returnToStart: _returnToStart,
        availableMinutes: availableMinutes,
        transportMode: _transportMode,
        searchRadiusKm: _searchRadiusKm,
        mandatoryPoiIds: _mandatoryPois.map((poi) => poi.id).toList(),
        restPreference: _restPreference,
        lunchBreak: _lunchBreak,
        budgetVnd: _budgetVnd,
        startLocationName: normalizeStartLocationName(_startLabel),
      ),
      checkLate:
          !acceptLate &&
          _mandatoryPois.isNotEmpty &&
          mayBeVeryLate(
            _travelFeasibility?.transitMinutes ?? 0,
            _mandatoryPois.map((poi) => poi.averageVisitDurationMinutes),
            availableMinutes,
          ),
    );
  }
}

enum _PoiTarget { exploration, end, mandatory }

/// Above this radius the form warns that stops may be far apart (Review 2).
const _wideRadiusKm = 30;

/// A starting point picked from either a geocoded address or a catalog place.
final class _StartChoice {
  const _StartChoice({
    required this.label,
    required this.latitude,
    required this.longitude,
  });

  final String label;
  final double latitude;
  final double longitude;
}

final class _JourneyCard extends StatelessWidget {
  const _JourneyCard({
    required this.palette,
    required this.startLabel,
    required this.hasStartLocation,
    required this.explorationName,
    required this.endName,
    required this.returnToStart,
    required this.isLocating,
    required this.enabled,
    required this.quickAreas,
    required this.onCurrentLocation,
    required this.onChooseStart,
    required this.onChooseExploration,
    required this.onQuickAreaTap,
    required this.onChooseEnd,
    required this.onReturnChanged,
    required this.onClearStart,
    required this.onClearExploration,
    required this.markMissing,
    required this.endsWhereItStarts,
  });

  final CoastalPalette palette;
  final String? startLabel;
  final bool hasStartLocation;
  final String? explorationName;
  final String? endName;
  final bool returnToStart;
  final bool isLocating;
  final bool enabled;
  final List<String> quickAreas;
  final VoidCallback? onCurrentLocation;
  final VoidCallback? onChooseStart;
  final VoidCallback? onChooseExploration;
  final ValueChanged<String>? onQuickAreaTap;
  final VoidCallback? onChooseEnd;
  final ValueChanged<bool>? onReturnChanged;
  final VoidCallback? onClearStart;
  final VoidCallback? onClearExploration;
  final bool markMissing;
  final bool endsWhereItStarts;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '1. Hành trình của bạn',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Chọn tự do điểm xuất phát và khu vực muốn khám phá',
            style: TextStyle(fontSize: 11.5, color: palette.secondary),
          ),
          const SizedBox(height: 14),
          // Point A with vertical dashed connector down to Point B (Web parity)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      _RouteBadge(label: 'A', background: palette.primary),
                      Expanded(
                        child: CustomPaint(
                          size: const Size(2, double.infinity),
                          painter: _DashedConnectorPainter(
                            color: palette.border,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Điểm xuất phát',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: palette.ink,
                                ),
                              ),
                              FilledButton.tonal(
                                key: const Key('use_current_location_button'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: palette.softAccent,
                                  foregroundColor: palette.primary,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: const StadiumBorder(),
                                  textStyle: const TextStyle(
                                    fontFamily: AppTypography.uiFont,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                onPressed: onCurrentLocation,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isLocating) ...[
                                      const SizedBox.square(
                                        dimension: 12,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.8,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                    ],
                                    Flexible(
                                      child: Text(
                                        isLocating
                                            ? 'Đang tìm vị trí…'
                                            : 'Dùng vị trí hiện tại',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        _PickerBox(
                          key: const Key('choose_start_place_field'),
                          palette: palette,
                          text: startLabel ?? 'Chưa chọn điểm xuất phát',
                          actionLabel: startLabel == null ? 'Chọn' : 'Đổi',
                          hasValue: startLabel != null,
                          hasError: markMissing && !hasStartLocation,
                          clearTooltip: 'Bỏ điểm xuất phát',
                          onClear: onClearStart,
                          onTap: onChooseStart,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Point B: Exploration area
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      _RouteIconBadge(
                        icon: Icons.star,
                        background: palette.accent,
                      ),
                      if (!returnToStart)
                        Expanded(
                          child: CustomPaint(
                            size: const Size(2, double.infinity),
                            painter: _DashedConnectorPainter(
                              color: palette.border,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Khu vực khám phá',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _PickerBox(
                        key: const Key('explore_around_field'),
                        palette: palette,
                        text:
                            explorationName ??
                            (hasStartLocation
                                ? 'Chọn khu vực hoặc điểm tham quan...'
                                : 'Chọn điểm xuất phát trước để mở khóa'),
                        actionLabel: explorationName == null ? 'Chọn' : 'Đổi',
                        hasValue: explorationName != null,
                        hasError: markMissing && explorationName == null,
                        clearTooltip: 'Bỏ khu vực khám phá',
                        onClear: onClearExploration,
                        onTap: onChooseExploration,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Gợi ý nhanh:',
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.secondary,
                            ),
                          ),
                          for (final area in quickAreas)
                            Builder(
                              builder: (context) {
                                final isSelected =
                                    explorationName != null &&
                                    explorationName!.toLowerCase().contains(
                                      area.toLowerCase(),
                                    );
                                return InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: onQuickAreaTap == null
                                      ? null
                                      : () => onQuickAreaTap!(area),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? palette.softAccent
                                          : palette.surface,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: isSelected
                                            ? palette.primary
                                            : palette.border,
                                      ),
                                    ),
                                    child: Text(
                                      area,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: isSelected
                                            ? palette.primary
                                            : (onQuickAreaTap == null
                                                  ? palette.secondary
                                                  : palette.ink),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!returnToStart) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: _RouteIconBadge(
                    icon: Icons.flag_outlined,
                    background: palette.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Điểm kết thúc',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _PickerBox(
                        key: const Key('finish_at_field'),
                        palette: palette,
                        text: endName ?? 'Chọn nơi kết thúc chuyến đi...',
                        actionLabel: endName == null ? 'Chọn' : 'Đổi',
                        hasValue: endName != null,
                        hasError: markMissing && endName == null,
                        onTap: onChooseEnd,
                      ),
                      if (endsWhereItStarts) ...[
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('same_end_notice'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: palette.warningBg,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: palette.warningBorder),
                          ),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Điểm kết thúc trùng với điểm xuất phát.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.warningText,
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: palette.warningText,
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: onReturnChanged == null
                                    ? null
                                    : () => onReturnChanged!(true),
                                child: const Text(
                                  'Bật "Quay về điểm xuất phát"',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(color: palette.border, height: 1),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quay về điểm xuất phát khi kết thúc hành trình',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    Text(
                      'Tắt đi nếu bạn muốn kết thúc chuyến đi tại một địa điểm khác',
                      style: TextStyle(fontSize: 11, color: palette.secondary),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: returnToStart,
                activeThumbColor: Colors.white,
                activeTrackColor: palette.primary,
                onChanged: onReturnChanged,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final class _RouteBadge extends StatelessWidget {
  const _RouteBadge({required this.label, required this.background});

  final String label;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

final class _RouteIconBadge extends StatelessWidget {
  const _RouteIconBadge({required this.icon, required this.background});

  final IconData icon;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(icon, size: 12, color: Colors.white),
    );
  }
}

final class _PickerBox extends StatelessWidget {
  const _PickerBox({
    required this.palette,
    required this.text,
    required this.actionLabel,
    required this.hasValue,
    required this.onTap,
    this.hasError = false,
    this.onClear,
    this.clearTooltip,
    super.key,
  });

  final CoastalPalette palette;
  final String text;
  final String actionLabel;
  final bool hasValue;
  final VoidCallback? onTap;
  final bool hasError;

  /// Shows a × while the box has a value.
  final VoidCallback? onClear;
  final String? clearTooltip;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: enabled ? palette.surface : palette.canvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(
          color: hasError ? palette.error : palette.border,
          width: hasError ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
                    color: hasValue ? palette.ink : palette.secondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: enabled ? palette.primary : palette.secondary,
                ),
              ),
              if (hasValue && onClear != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  onPressed: onClear,
                  tooltip: clearTooltip,
                  icon: const Icon(Icons.close, size: 17),
                  color: palette.secondary,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 28,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

final class _DashedConnectorPainter extends CustomPainter {
  const _DashedConnectorPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    const dash = 4.0;
    const gap = 3.5;
    var y = 4.0;
    while (y < size.height - 4) {
      final endY = math.min(y + dash, size.height - 4);
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, endY),
        paint,
      );
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedConnectorPainter oldDelegate) =>
      oldDelegate.color != color;
}

final class _SearchRadiusMapCard extends StatelessWidget {
  const _SearchRadiusMapCard({
    required this.palette,
    required this.useMapbox,
    required this.startLocation,
    required this.explorationPoi,
    required this.searchRadiusKm,
    required this.enabled,
    required this.onRadiusChanged,
  });

  final CoastalPalette palette;
  final bool useMapbox;
  final DeviceLocation? startLocation;
  final SelectablePoi? explorationPoi;
  final double searchRadiusKm;
  final bool enabled;
  final ValueChanged<double> onRadiusChanged;

  @override
  Widget build(BuildContext context) {
    final radiusInt = searchRadiusKm.round();
    final hasAnyPoint = startLocation != null || explorationPoi != null;
    final circleCenter = explorationPoi != null
        ? NavigationCoordinate(
            latitude: explorationPoi!.latitude,
            longitude: explorationPoi!.longitude,
          )
        : (startLocation != null
              ? NavigationCoordinate(
                  latitude: startLocation!.latitude,
                  longitude: startLocation!.longitude,
                )
              : null);

    return Container(
      key: const Key('search_radius_map_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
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
                      'Bản đồ khu vực & Bán kính tìm kiếm',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Xem trước vị trí xuất phát và phạm vi gợi ý',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.softAccent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$radiusInt km',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: palette.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 185,
              decoration: BoxDecoration(
                border: Border.all(color: palette.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: !hasAnyPoint
                  ? _EmptyRadiusMapPlaceholder(
                      palette: palette,
                      radiusKm: radiusInt,
                    )
                  : (useMapbox
                        ? _buildLiveMap(circleCenter!)
                        : _RadiusFallbackCanvas(
                            palette: palette,
                            hasStart: startLocation != null,
                            hasExploration: explorationPoi != null,
                            radiusKm: radiusInt,
                          )),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bán kính tìm kiếm',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                  ),
                ),
              ),
              Text(
                'R = $radiusInt km',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: palette.primary,
              thumbColor: palette.primary,
              inactiveTrackColor: palette.border,
              trackHeight: 3.5,
            ),
            child: Slider(
              value: searchRadiusKm,
              min: minSearchRadiusKm.toDouble(),
              max: maxSearchRadiusKm.toDouble(),
              divisions: maxSearchRadiusKm - minSearchRadiusKm,
              label: '$radiusInt km',
              onChanged: enabled ? onRadiusChanged : null,
            ),
          ),
          Row(
            children: [
              Flexible(
                child: Text(
                  '1 km (Gần)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: palette.secondary),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '50 km (Ngoại ô)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: palette.secondary),
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '100 km (Liên tỉnh)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 10.5, color: palette.secondary),
                ),
              ),
            ],
          ),
          if (radiusInt > _wideRadiusKm)
            Padding(
              key: const Key('wide_radius_warning'),
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Trên $_wideRadiusKm km, các điểm có thể cách xa nhau: mất nhiều '
                'thời gian di chuyển hơn và ít điểm vừa lịch trình hơn.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.error),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLiveMap(NavigationCoordinate circleCenter) {
    final ring = tripMapCircleRing(circleCenter, searchRadiusKm);
    final markers = <TripMapMarker>[
      if (startLocation case final start?)
        TripMapMarker(
          id: 1,
          coordinate: NavigationCoordinate(
            latitude: start.latitude,
            longitude: start.longitude,
          ),
          label: 'Điểm xuất phát',
          badge: 'A',
          color: palette.primary,
          showLabel: false,
        ),
      if (explorationPoi case final exp?)
        TripMapMarker(
          id: 2,
          coordinate: NavigationCoordinate(
            latitude: exp.latitude,
            longitude: exp.longitude,
          ),
          label: exp.name,
          badge: '★',
          color: palette.accent,
          showLabel: false,
        ),
    ];
    return TripMap(
      mapWidgetKey: const ValueKey('mapbox-plan-radius-map'),
      styleUri: MapboxStyles.MAPBOX_STREETS,
      camera: TripMapCamera.fitMarkers,
      showUserLocation: false,
      markers: markers,
      polygons: [
        TripMapPolygon(
          points: ring,
          fillColor: palette.primary,
          fillOpacity: 0.14,
          outlineColor: palette.primary,
        ),
      ],
      lines: [
        TripMapLine(
          points: ring,
          color: palette.primary,
          width: 2.0,
          opacity: 0.72,
        ),
      ],
    );
  }
}

final class _EmptyRadiusMapPlaceholder extends StatelessWidget {
  const _EmptyRadiusMapPlaceholder({
    required this.palette,
    required this.radiusKm,
  });

  final CoastalPalette palette;
  final int radiusKm;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          painter: _CoastalMapBackdropPainter(
            primary: palette.primary,
            accent: palette.accent,
            showPins: false,
          ),
        ),
        Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: palette.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Chọn điểm xuất phát hoặc khu vực khám phá để kích hoạt bản đồ',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'TripMate sẽ tìm kiếm các địa điểm trong bán kính $radiusKm km',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: palette.secondary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

final class _RadiusFallbackCanvas extends StatelessWidget {
  const _RadiusFallbackCanvas({
    required this.palette,
    required this.hasStart,
    required this.hasExploration,
    required this.radiusKm,
  });

  final CoastalPalette palette;
  final bool hasStart;
  final bool hasExploration;
  final int radiusKm;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          painter: _CoastalMapBackdropPainter(
            primary: palette.primary,
            accent: palette.accent,
            showPins: true,
            hasStart: hasStart,
            hasExploration: hasExploration,
          ),
        ),
        Positioned(
          left: 10,
          bottom: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: palette.surface.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              'Phạm vi $radiusKm km',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: palette.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

final class _CoastalMapBackdropPainter extends CustomPainter {
  const _CoastalMapBackdropPainter({
    required this.primary,
    required this.accent,
    required this.showPins,
    this.hasStart = false,
    this.hasExploration = false,
  });

  final Color primary;
  final Color accent;
  final bool showPins;
  final bool hasStart;
  final bool hasExploration;

  @override
  void paint(Canvas canvas, Size size) {
    // Soft coastal sea + land backdrop matching Mapbox streets tone.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFD6EEF8),
    );
    final landPath = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.62, 0)
      ..quadraticBezierTo(
        size.width * 0.56,
        size.height * 0.45,
        size.width * 0.72,
        size.height,
      )
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(landPath, Paint()..color = const Color(0xFFF3F0E6));

    // Subtle river & road accents.
    final roadPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    canvas
      ..drawLine(
        Offset(size.width * 0.1, size.height * 0.35),
        Offset(size.width * 0.65, size.height * 0.55),
        roadPaint,
      )
      ..drawLine(
        Offset(size.width * 0.42, 0),
        Offset(size.width * 0.52, size.height),
        roadPaint,
      );

    // Translucent search radius circle + dashed outline.
    final center = Offset(size.width * 0.58, size.height * 0.48);
    final radius = math.min(size.width, size.height) * 0.33;
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = primary.withValues(alpha: 0.14),
    );
    final ringPaint = Paint()
      ..color = primary.withValues(alpha: 0.7)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    const dashCount = 24;
    for (var i = 0; i < dashCount; i++) {
      final startAngle = (2 * math.pi * i) / dashCount;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        (math.pi / dashCount) * 1.15,
        false,
        ringPaint,
      );
    }

    if (showPins) {
      if (hasStart) {
        final p = Offset(size.width * 0.42, size.height * 0.42);
        canvas
          ..drawCircle(p, 10, Paint()..color = primary)
          ..drawCircle(
            p,
            10,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
      }
      if (hasExploration) {
        canvas
          ..drawCircle(center, 10, Paint()..color = accent)
          ..drawCircle(
            center,
            10,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CoastalMapBackdropPainter oldDelegate) =>
      oldDelegate.showPins != showPins ||
      oldDelegate.hasStart != hasStart ||
      oldDelegate.hasExploration != hasExploration;
}

final class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.palette,
    required this.startAt,
    required this.endTime,
    required this.availableMinutes,
    required this.sessionPresets,
    required this.transportMode,
    required this.restPreference,
    required this.lunchBreak,
    required this.budgetController,
    required this.budgetError,
    required this.durationError,
    required this.enabled,
    required this.onPickDate,
    required this.onPickStartTime,
    required this.onPickEndTime,
    required this.onSessionPresetTap,
    required this.onTransportChanged,
    required this.onRestChanged,
    required this.onLunchBreakChanged,
    required this.onBudgetChanged,
    this.isMultiDay = false,
  });

  final CoastalPalette palette;
  final bool isMultiDay;
  final DateTime startAt;
  final TimeOfDay endTime;
  final int? availableMinutes;
  final List<(String, String, TimeOfDay, TimeOfDay)> sessionPresets;
  final String? durationError;
  final TransportMode transportMode;
  final RestPreference restPreference;
  final bool lunchBreak;
  final TextEditingController budgetController;
  final String? budgetError;
  final bool enabled;
  final VoidCallback onPickDate;
  final VoidCallback onPickStartTime;
  final VoidCallback onPickEndTime;
  final void Function(TimeOfDay start, TimeOfDay end) onSessionPresetTap;
  final ValueChanged<TransportMode> onTransportChanged;
  final ValueChanged<RestPreference> onRestChanged;
  final ValueChanged<bool> onLunchBreakChanged;
  final ValueChanged<String> onBudgetChanged;

  static const _supportedTransportModes = [
    (TransportMode.walking, Icons.directions_walk, 'Đi bộ'),
    (TransportMode.motorbike, Icons.two_wheeler, 'Xe máy'),
    (TransportMode.car, Icons.directions_car_outlined, 'Ô tô'),
  ];

  static const _restChoices = [
    (RestPreference.auto, 'Tự động'),
    (RestPreference.none, 'Không nghỉ'),
    (RestPreference.frequent, 'Nghỉ nhiều'),
  ];

  String _dateLabel() {
    final dd = startAt.day.toString().padLeft(2, '0');
    final mm = startAt.month.toString().padLeft(2, '0');
    return '$dd/$mm/${startAt.year}';
  }

  String _clockLabel(int hour, int minute) {
    final hh = hour.toString().padLeft(2, '0');
    final mm = minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _endBadgeLabel() {
    final minutes = availableMinutes;
    if (minutes == null) return '';
    final durationLabel = _CreateItineraryPageState._formatDurationVi(minutes);
    final end = startAt.add(Duration(minutes: minutes));
    final sameDay =
        end.year == startAt.year &&
        end.month == startAt.month &&
        end.day == startAt.day;
    final daySuffix = sameDay
        ? 'cùng ngày'
        : 'sang ngày ${end.day.toString().padLeft(2, '0')}/${end.month.toString().padLeft(2, '0')}';
    return '$durationLabel · $daySuffix';
  }

  String _endHelperLabel() {
    final minutes = availableMinutes;
    if (minutes == null) return '';
    final durationLabel = _CreateItineraryPageState._formatDurationVi(minutes);
    final end = startAt.add(Duration(minutes: minutes));
    final dd = end.day.toString().padLeft(2, '0');
    final mm = end.month.toString().padLeft(2, '0');
    return 'Từ 1 giờ đến 16 giờ. Thời lượng $durationLabel (kết thúc ${_clockLabel(end.hour, end.minute)} ngày $dd/$mm/${end.year}).';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '2. Thời gian & Phương tiện',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isMultiDay
                ? 'Chọn ngày bắt đầu, phương tiện và ngân sách cho cả chuyến'
                : 'Chuyến đi trong một ngày, từ 1 giờ đến 16 giờ',
            style: TextStyle(fontSize: 11.5, color: palette.secondary),
          ),
          const SizedBox(height: 12),
          _MiniTapField(
            fieldKey: const Key('start_date_field'),
            palette: palette,
            label: 'Ngày bắt đầu',
            value: _dateLabel(),
            icon: Icons.calendar_today_outlined,
            onTap: enabled ? onPickDate : null,
          ),
          if (!isMultiDay) ...[
            const SizedBox(height: 12),
            Text(
              'Khung giờ nhanh',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < sessionPresets.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 8),
              Row(
                children: [
                  for (
                    var j = i;
                    j < i + 2 && j < sessionPresets.length;
                    j++
                  ) ...[
                    if (j > i) const SizedBox(width: 8),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final (keyId, label, presetStart, presetEnd) =
                              sessionPresets[j];
                          final selected =
                              startAt.hour == presetStart.hour &&
                              startAt.minute == presetStart.minute &&
                              endTime.hour == presetEnd.hour &&
                              endTime.minute == presetEnd.minute;
                          final rangeText =
                              '${_clockLabel(presetStart.hour, presetStart.minute)}–${_clockLabel(presetEnd.hour, presetEnd.minute)}';
                          return InkWell(
                            key: Key('session_preset_$keyId'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: enabled
                                ? () =>
                                      onSessionPresetTap(presetStart, presetEnd)
                                : null,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? palette.primary
                                    : palette.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? palette.primary
                                      : palette.border,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? palette.onPrimary
                                          : palette.ink,
                                    ),
                                  ),
                                  Text(
                                    rangeText,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                      color: selected
                                          ? palette.onPrimary.withValues(
                                              alpha: 0.85,
                                            )
                                          : palette.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniTapField(
                    fieldKey: const Key('start_time_field'),
                    palette: palette,
                    label: 'Giờ xuất phát',
                    value: _clockLabel(startAt.hour, startAt.minute),
                    icon: Icons.schedule_outlined,
                    onTap: enabled ? onPickStartTime : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniTapField(
                    fieldKey: const Key('end_time_field'),
                    palette: palette,
                    label: 'Giờ kết thúc',
                    value: _clockLabel(endTime.hour, endTime.minute),
                    icon: Icons.schedule_outlined,
                    onTap: enabled ? onPickEndTime : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Thời lượng dự kiến',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
                    ),
                  ),
                  if (availableMinutes != null)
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
                        _endBadgeLabel(),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: palette.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                durationError ?? _endHelperLabel(),
                key: const Key('available_time_helper'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: durationError == null
                      ? palette.secondary
                      : palette.error,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Phương tiện di chuyển',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (mode, icon, label) in _supportedTransportModes) ...[
                Expanded(
                  child: InkWell(
                    key: ValueKey('transport_${mode.name}'),
                    borderRadius: BorderRadius.circular(11),
                    onTap: enabled ? () => onTransportChanged(mode) : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: transportMode == mode
                            ? palette.softAccent
                            : palette.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: transportMode == mode
                              ? palette.primary
                              : palette.border,
                          width: transportMode == mode ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            icon,
                            size: 16,
                            color: transportMode == mode
                                ? palette.primary
                                : palette.secondary,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: transportMode == mode
                                    ? palette.primary
                                    : palette.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (mode != TransportMode.car) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Nhịp độ nghỉ ngơi',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (pref, label) in _restChoices) ...[
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: enabled ? () => onRestChanged(pref) : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: restPreference == pref
                            ? palette.softAccent
                            : palette.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: restPreference == pref
                              ? palette.primary
                              : palette.border,
                          width: restPreference == pref ? 1.4 : 1,
                        ),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: restPreference == pref
                              ? palette.primary
                              : palette.ink,
                        ),
                      ),
                    ),
                  ),
                ),
                if (pref != RestPreference.frequent) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: budgetController,
            enabled: enabled,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: isMultiDay
                  ? 'Ngân sách cả chuyến (VNĐ, tùy chọn)'
                  : 'Ngân sách (VNĐ, tùy chọn)',
              helperText: isMultiDay
                  ? 'Ngân sách chung cho toàn bộ các ngày; chỉ tính vé tham quan và ăn uống dự kiến.'
                  : 'Chỉ tính vé tham quan và ăn uống dự kiến.',
              errorText: budgetError,
              prefixText: '₫ ',
            ),
            onChanged: enabled ? onBudgetChanged : null,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nghỉ trưa 45 phút',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    Text(
                      'Tự động chèn khoảng nghỉ trưa 45 phút nếu lịch trình qua buổi trưa',
                      style: TextStyle(fontSize: 11, color: palette.secondary),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                key: const Key('lunch_break_switch'),
                value: lunchBreak,
                activeThumbColor: Colors.white,
                activeTrackColor: palette.primary,
                onChanged: enabled ? onLunchBreakChanged : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final class _MiniTapField extends StatelessWidget {
  const _MiniTapField({
    required this.palette,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.fieldKey,
  });

  final CoastalPalette palette;
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        const SizedBox(height: 5),
        Material(
          key: fieldKey,
          color: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  Icon(icon, size: 15, color: palette.secondary),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

final class _MandatoryPois extends StatelessWidget {
  const _MandatoryPois({
    required this.palette,
    required this.pois,
    required this.enabled,
    required this.onAdd,
    required this.onRemove,
    this.maxCount = PlanningPoiSelection.maxMandatoryPois,
    this.onMakePrimary,
    this.primaryPoiId,
  });

  final CoastalPalette palette;
  final List<SelectablePoi> pois;
  final int maxCount;
  final bool enabled;
  final VoidCallback onAdd;
  final ValueChanged<SelectablePoi> onRemove;
  final ValueChanged<SelectablePoi>? onMakePrimary;
  final int? primaryPoiId;

  @override
  Widget build(BuildContext context) {
    final isAtLimit = pois.length >= maxCount;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '3. Điểm nhất định ghé (tùy chọn)',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isAtLimit
                ? 'Đã chọn tối đa $maxCount điểm.'
                : 'Chọn tối đa $maxCount địa điểm bạn không muốn bỏ lỡ.',
            style: TextStyle(fontSize: 11.5, color: palette.secondary),
          ),
          if (pois.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: 6,
              children: pois.map((poi) {
                final isPrimary = poi.id == primaryPoiId;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InputChip(
                      label: Text(
                        isPrimary ? '${poi.name} (Điểm chính)' : poi.name,
                      ),
                      onDeleted: enabled ? () => onRemove(poi) : null,
                    ),
                    if (!isPrimary && onMakePrimary != null && enabled)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, top: 2),
                        child: InkWell(
                          key: Key('make-primary-${poi.id}'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => onMakePrimary!(poi),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            child: Text(
                              '☆ Đặt làm điểm chính',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: palette.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.primary,
              side: BorderSide(color: palette.border),
            ),
            onPressed: enabled && !isAtLimit ? onAdd : null,
            icon: const Icon(Icons.add_location_alt_outlined, size: 18),
            label: const Text('Thêm điểm nhất định ghé'),
          ),
        ],
      ),
    );
  }
}

final class _StickyPlanFooter extends StatelessWidget {
  const _StickyPlanFooter({
    required this.palette,
    required this.routeLabel,
    required this.hasRoute,
    required this.startAt,
    required this.availableMinutes,
    required this.transportMode,
    required this.searchRadiusKm,
    required this.isGenerating,
    required this.onSubmit,
    this.dayCount = 1,
    this.retryAfterSeconds,
  });

  final CoastalPalette palette;
  final String routeLabel;
  final bool hasRoute;
  final DateTime startAt;
  final int? availableMinutes;
  final int dayCount;
  final int? retryAfterSeconds;
  final TransportMode transportMode;
  final double searchRadiusKm;
  final bool isGenerating;
  final VoidCallback onSubmit;

  String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  String _timeSummary() {
    final dd = startAt.day.toString().padLeft(2, '0');
    final mm = startAt.month.toString().padLeft(2, '0');
    if (dayCount > 1) {
      return '$dayCount ngày (từ $dd/$mm)';
    }
    final minutes = availableMinutes;
    if (minutes == null) return 'Thời lượng chưa hợp lệ';
    final end = startAt.add(Duration(minutes: minutes));
    final shortDur = minutes % 60 == 0
        ? '${minutes ~/ 60}h'
        : '${minutes ~/ 60}h${minutes % 60}p';
    final nextDay = end.day == startAt.day ? '' : ' (+1 ngày)';
    return '$shortDur ($dd/$mm • ${_hhmm(startAt)}–${_hhmm(end)}$nextDay)';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  _SummaryPill(
                    label: routeLabel,
                    palette: palette,
                    highlighted: hasRoute,
                    maxWidth: 132,
                  ),
                  _SummaryPill(label: _timeSummary(), palette: palette),
                  _SummaryPill(
                    label: transportLabel(transportMode),
                    palette: palette,
                  ),
                  _SummaryPill(
                    label: 'R = ${searchRadiusKm.round()} km',
                    palette: palette,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed:
                      isGenerating ||
                          (retryAfterSeconds != null && retryAfterSeconds! > 0)
                      ? null
                      : onSubmit,
                  child: isGenerating
                      ? SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: palette.onPrimary,
                          ),
                        )
                      : Text(
                          retryAfterSeconds != null && retryAfterSeconds! > 0
                              ? 'Thử lại sau $retryAfterSeconds giây'
                              : (dayCount > 1
                                    ? 'Tạo chuyến $dayCount ngày'
                                    : 'Tạo lịch trình tối ưu'),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.palette,
    this.highlighted = false,
    this.maxWidth,
  });

  final String label;
  final CoastalPalette palette;
  final bool highlighted;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: highlighted ? palette.primary : palette.ink,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlighted ? palette.softAccent : palette.canvas,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: highlighted ? palette.softAccent : palette.border,
        ),
      ),
      child: maxWidth == null
          ? text
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth!),
              child: text,
            ),
    );
  }
}

double _distanceKm(DeviceLocation from, SelectablePoi poi) => distanceKmBetween(
  (latitude: from.latitude, longitude: from.longitude),
  (latitude: poi.latitude, longitude: poi.longitude),
);

final class _PoiPickerResult {
  const _PoiPickerResult.single(SelectablePoi poi)
    : single = poi,
      favorites = null;
  const _PoiPickerResult.favorites(List<SelectablePoi> this.favorites)
    : single = null;

  final SelectablePoi? single;
  final List<SelectablePoi>? favorites;
}

final class _PoiPickerSheet extends StatefulWidget {
  const _PoiPickerSheet({
    this.near,
    this.radiusKm,
    this.isExploration = false,
    this.excludeAccommodation = false,
    this.initialQuery,
    this.enableFavoritesTab = false,
    this.primaryPoiId,
    this.hasLockedPrimary = false,
    this.initialFavoriteSelections = const [],
    this.alreadySelectedIds = const {},
    this.maxSelectableCount = PlanningPoiSelection.maxMandatoryPois,
    this.chosenPoiIds = const {},
    this.plannedDays = const [],
    this.visitDate,
  });

  final DeviceLocation? near;
  final int? radiusKm;
  final bool isExploration;
  final bool excludeAccommodation;
  final String? initialQuery;
  final bool enableFavoritesTab;
  final int? primaryPoiId;
  final bool hasLockedPrimary;
  final List<SelectablePoi> initialFavoriteSelections;
  final Set<int> alreadySelectedIds;
  final int maxSelectableCount;

  /// Places already on the list: marked in the search results, and not
  /// pickable again except as a new main place (BUG-19).
  final Set<int> chosenPoiIds;
  final List<TripDayHours> plannedDays;

  /// The trip day the opening hours are for (DN-01); null is today.
  final DateTime? visitDate;

  @override
  State<_PoiPickerSheet> createState() => _PoiPickerSheetState();
}

class _PoiPickerSheetState extends State<_PoiPickerSheet> {
  final _queryController = TextEditingController();
  final _scrollController = ScrollController();
  final _favoritesScrollController = ScrollController();
  late final List<SelectablePoi> _selectedFavorites = List.of(
    widget.initialFavoriteSelections,
  );
  Timer? _searchDebounce;
  int _tabIndex = 0;
  bool _favoritesLoaded = false;
  bool _onlyOpenFilter = false;

  static const _popularSuggestions = [
    'Bà Nà Hills',
    'Sơn Trà',
    'Ngũ Hành Sơn',
    'Cầu Rồng',
    'Mỹ Khê',
    'Hội An',
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_loadMoreWhenNearEnd);
    _favoritesScrollController.addListener(_loadMoreFavoritesWhenNearEnd);
    final seed = widget.initialQuery?.trim();
    if (seed != null && seed.isNotEmpty) {
      _queryController.text = seed;
    }
    context.read<PoiSearchCubit>().prepareScope(
      near: widget.near,
      radiusKm: widget.radiusKm,
      excludeAccommodation: widget.excludeAccommodation,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _search();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController
      ..removeListener(_loadMoreWhenNearEnd)
      ..dispose();
    _favoritesScrollController
      ..removeListener(_loadMoreFavoritesWhenNearEnd)
      ..dispose();
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.md,
        right: AppSpacing.md,
        top: AppSpacing.sm,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.84,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Chọn địa điểm',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            if (widget.enableFavoritesTab) ...[
              const SizedBox(height: AppSpacing.xs),
              _PickerTabToggle(tabIndex: _tabIndex, onChanged: _switchTab),
            ],
            const SizedBox(height: AppSpacing.sm),
            if (_tabIndex == 0)
              ..._buildSearchTab(context)
            else
              _buildFavoritesTab(context),
          ],
        ),
      ),
    ),
  );

  List<Widget> _buildSearchTab(BuildContext context) => [
    TextField(
      controller: _queryController,
      autofocus: true,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        labelText: 'Tìm kiếm địa điểm',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _queryController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Xoá từ khoá',
                onPressed: _clearQuery,
              )
            : null,
      ),
      onChanged: _onQueryChanged,
      onSubmitted: (_) => _search(),
    ),
    if (widget.enableFavoritesTab || widget.isExploration) ...[
      const SizedBox(height: AppSpacing.xs),
      Row(
        children: [
          Text(
            'Gợi ý:',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < _popularSuggestions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    ActionChip(
                      label: Text(_popularSuggestions[i]),
                      labelStyle: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1C2928),
                          ),
                      backgroundColor: const Color(0xFFF7F5EF),
                      side: const BorderSide(color: Color(0xFFDCE2DD)),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onPressed: () {
                        final suggestion = _popularSuggestions[i];
                        _queryController.text = suggestion;
                        setState(() {});
                        _search();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ],
    const SizedBox(height: AppSpacing.xs),
    Expanded(
      child: BlocBuilder<PoiSearchCubit, PoiSearchState>(
        builder: (context, state) {
          final activeScope = PoiSearchScope.fromLocation(
            near: widget.near,
            radiusKm: widget.radiusKm,
            excludeAccommodation: widget.excludeAccommodation,
          );
          if (state.scope != activeScope &&
              state.status != PoiSearchStatus.searching) {
            return const Center(
              child: Text('Đang chuẩn bị danh sách địa điểm...'),
            );
          }
          if (state.status == PoiSearchStatus.searching ||
              state.status == PoiSearchStatus.initial) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.status == PoiSearchStatus.failure) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    state.message ?? 'Không thể tải danh sách địa điểm.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  OutlinedButton(
                    onPressed: _search,
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            );
          }
          if (state.results.isEmpty) {
            return const Center(
              child: Text(
                'Không tìm thấy địa điểm phù hợp.',
                textAlign: TextAlign.center,
              ),
            );
          }

          final badgesById = <int, PoiHoursBadgeInfo?>{
            for (final poi in state.results)
              poi.id: evaluateTripHoursBadge(poi, widget.plannedDays),
          };
          final anyHasHours = badgesById.values.any((badge) => badge != null);
          final openCount = state.results
              .where(
                (poi) =>
                    badgesById[poi.id] == null ||
                    badgesById[poi.id]?.tone == PoiHoursTone.open,
              )
              .length;
          final visibleResults = _onlyOpenFilter && anyHasHours
              ? state.results
                    .where(
                      (poi) =>
                          badgesById[poi.id] == null ||
                          badgesById[poi.id]?.tone == PoiHoursTone.open,
                    )
                    .toList()
              : state.results;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (anyHasHours) ...[
                _PoiHoursFilterBar(
                  totalCount: state.results.length,
                  openCount: openCount,
                  onlyOpen: _onlyOpenFilter,
                  plannedDays: widget.plannedDays,
                  onChanged: (value) => setState(() => _onlyOpenFilter = value),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              Expanded(
                child: visibleResults.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Không có điểm nào phù hợp trong khung giờ này.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _onlyOpenFilter = false),
                              child: const Text('Hiện tất cả địa điểm'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        controller: _scrollController,
                        itemCount:
                            visibleResults.length +
                            (state.isLoadingMore && !_onlyOpenFilter ? 1 : 0),
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          thickness: 0.8,
                          color: Theme.of(
                            context,
                          ).colorScheme.outlineVariant.withValues(alpha: 0.65),
                        ),
                        itemBuilder: (context, index) {
                          if (index == visibleResults.length) {
                            return const Padding(
                              padding: EdgeInsets.all(AppSpacing.md),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final poi = visibleResults[index];
                          final kmLabel = widget.near != null
                              ? '${_distanceKm(widget.near!, poi).toStringAsFixed(1)} km'
                              : null;
                          final isMain =
                              widget.isExploration &&
                              poi.id == widget.primaryPoiId;
                          final isChosen = widget.chosenPoiIds.contains(poi.id);
                          final colors = Theme.of(context).colorScheme;
                          return _PoiPickerRow(
                            poi: poi,
                            hoursBadge: badgesById[poi.id],
                            kmLabel: kmLabel,
                            trailingBadge: isMain || isChosen
                                ? _PickerBadge(
                                    label: isMain ? '★ Điểm chính' : 'Đã chọn',
                                    background: colors.primaryContainer,
                                    foreground: colors.onPrimaryContainer,
                                  )
                                : null,
                            onTap: isMain || (isChosen && !widget.isExploration)
                                ? null
                                : () => Navigator.of(
                                    context,
                                  ).pop(_PoiPickerResult.single(poi)),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  ];

  Widget _buildFavoritesTab(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final atSelectionLimit =
        _selectedFavorites.length >= widget.maxSelectableCount;
    final candidatePrimaryId = _resolveCandidatePrimaryId();

    return Expanded(
      child: BlocBuilder<PoiSearchCubit, PoiSearchState>(
        builder: (context, state) {
          if (state.favoritesStatus == PoiSearchStatus.searching ||
              state.favoritesStatus == PoiSearchStatus.initial) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.favoritesStatus == PoiSearchStatus.failure) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    state.favoritesMessage ??
                        'Không thể tải địa điểm yêu thích.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton(
                    onPressed: _reloadFavorites,
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            );
          }
          if (state.favorites.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'Chưa có địa điểm yêu thích. Bấm ♥ ở trang địa điểm để lưu lại đây.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final canConfirm =
              _selectedFavorites.isNotEmpty ||
              widget.initialFavoriteSelections.isNotEmpty;
          final confirmLabel = widget.isExploration
              ? 'Chọn (${_selectedFavorites.length})'
              : 'Thêm (${_selectedFavorites.length})';
          final hiddenCount = state.hiddenFavoriteCount;
          final badgesById = <int, PoiHoursBadgeInfo?>{
            for (final poi in state.favorites)
              poi.id: evaluateTripHoursBadge(poi, widget.plannedDays),
          };
          final anyHasHours = badgesById.values.any((badge) => badge != null);
          final openCount = state.favorites
              .where(
                (poi) =>
                    badgesById[poi.id] == null ||
                    badgesById[poi.id]?.tone == PoiHoursTone.open,
              )
              .length;
          final visibleFavorites = _onlyOpenFilter && anyHasHours
              ? state.favorites
                    .where(
                      (poi) =>
                          badgesById[poi.id] == null ||
                          badgesById[poi.id]?.tone == PoiHoursTone.open,
                    )
                    .toList()
              : state.favorites;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            atSelectionLimit
                                ? 'Đã tích ${_selectedFavorites.length}/${widget.maxSelectableCount} điểm • Tối đa 6 điểm'
                                : 'Đã tích ${_selectedFavorites.length}/${widget.maxSelectableCount} điểm',
                            maxLines: 1,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color:
                                      _selectedFavorites.isNotEmpty ||
                                          atSelectionLimit
                                      ? colorScheme.primary
                                      : colorScheme.outline,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ),
                    ),
                    if (_selectedFavorites.isNotEmpty) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Semantics(
                        button: true,
                        child: InkWell(
                          key: const Key('picker-favorites-clear'),
                          borderRadius: BorderRadius.circular(6),
                          onTap: () {
                            setState(() {
                              _selectedFavorites.clear();
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: 2,
                            ),
                            child: Text(
                              'Bỏ chọn hết',
                              maxLines: 1,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (anyHasHours) ...[
                _PoiHoursFilterBar(
                  totalCount: state.favorites.length,
                  openCount: openCount,
                  onlyOpen: _onlyOpenFilter,
                  plannedDays: widget.plannedDays,
                  onChanged: (value) => setState(() => _onlyOpenFilter = value),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              Expanded(
                child: visibleFavorites.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Không có điểm yêu thích nào phù hợp trong khung giờ này.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _onlyOpenFilter = false),
                              child: const Text('Hiện tất cả địa điểm'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        controller: _favoritesScrollController,
                        itemCount:
                            visibleFavorites.length +
                            (state.favoritesLoadingMore && !_onlyOpenFilter
                                ? 1
                                : 0),
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          thickness: 0.8,
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.65,
                          ),
                        ),
                        itemBuilder: (context, index) {
                          if (index == visibleFavorites.length) {
                            return const Padding(
                              padding: EdgeInsets.all(AppSpacing.md),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final poi = visibleFavorites[index];
                          final isLocked = widget.alreadySelectedIds.contains(
                            poi.id,
                          );
                          final isChecked = _selectedFavorites.any(
                            (item) => item.id == poi.id,
                          );
                          final isDisabled =
                              isLocked || (!isChecked && atSelectionLimit);
                          final isPrimary = poi.id == candidatePrimaryId;
                          final kmLabel = widget.near != null
                              ? '${_distanceKm(widget.near!, poi).toStringAsFixed(1)} km'
                              : null;
                          final hoursBadge = badgesById[poi.id];

                          return Opacity(
                            opacity: isDisabled && !isLocked ? 0.45 : 1.0,
                            child: InkWell(
                              key: Key('fav-item-${poi.id}'),
                              onTap: isDisabled
                                  ? null
                                  : () => _toggleFavorite(poi),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Checkbox(
                                        value: isChecked || isLocked,
                                        onChanged: isDisabled
                                            ? null
                                            : (_) => _toggleFavorite(poi),
                                      ),
                                    ),
                                    Expanded(
                                      child: _PoiPickerRowBody(
                                        poi: poi,
                                        hoursBadge: hoursBadge,
                                        kmLabel: kmLabel,
                                        showCategoryTile: false,
                                        trailingBadge: isLocked
                                            ? _PickerBadge(
                                                label: 'Đã chọn',
                                                background: colorScheme
                                                    .surfaceContainerHighest,
                                                foreground: colorScheme.outline,
                                              )
                                            : isPrimary
                                            ? _PickerBadge(
                                                label: '★ Điểm chính',
                                                background: colorScheme
                                                    .primaryContainer,
                                                foreground: colorScheme
                                                    .onPrimaryContainer,
                                              )
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (hiddenCount > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Text(
                    '$hiddenCount điểm yêu thích bị ẩn (khách sạn hoặc chưa đủ thông tin).',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colorScheme.outline),
                  ),
                ),
              const SizedBox(height: AppSpacing.xs),
              FilledButton(
                key: const Key('picker-favorites-confirm'),
                onPressed: canConfirm
                    ? () => Navigator.of(context).pop(
                        _PoiPickerResult.favorites(List.of(_selectedFavorites)),
                      )
                    : null,
                child: Text(confirmLabel),
              ),
            ],
          );
        },
      ),
    );
  }

  int? _resolveCandidatePrimaryId() {
    if (!widget.isExploration) return widget.primaryPoiId;
    if (widget.hasLockedPrimary) return null;
    if (widget.primaryPoiId != null &&
        _selectedFavorites.any((poi) => poi.id == widget.primaryPoiId)) {
      return widget.primaryPoiId;
    }
    return _selectedFavorites.isNotEmpty ? _selectedFavorites.first.id : null;
  }

  void _switchTab(int index) {
    if (_tabIndex == index) return;
    setState(() => _tabIndex = index);
    if (index == 1 && !_favoritesLoaded) {
      _favoritesLoaded = true;
      _reloadFavorites();
    }
  }

  void _toggleFavorite(SelectablePoi poi) {
    setState(() {
      final index = _selectedFavorites.indexWhere((item) => item.id == poi.id);
      if (index >= 0) {
        _selectedFavorites.removeAt(index);
      } else if (_selectedFavorites.length < widget.maxSelectableCount) {
        _selectedFavorites.add(poi);
      }
    });
  }

  void _reloadFavorites() => context.read<PoiSearchCubit>().loadFavorites(
    near: widget.near,
    excludeAccommodation: widget.excludeAccommodation,
    visitDate: widget.visitDate,
  );

  void _onQueryChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _search();
    });
    setState(() {});
  }

  void _clearQuery() {
    _queryController.clear();
    setState(() {});
    _search();
  }

  void _search() {
    _searchDebounce?.cancel();
    context.read<PoiSearchCubit>().search(
      query: _queryController.text,
      near: widget.near,
      radiusKm: widget.radiusKm,
      excludeAccommodation: widget.excludeAccommodation,
      visitDate: widget.visitDate,
    );
  }

  void _loadMoreWhenNearEnd() {
    if (!_scrollController.hasClients ||
        _scrollController.position.extentAfter > 200) {
      return;
    }
    context.read<PoiSearchCubit>().loadMore();
  }

  void _loadMoreFavoritesWhenNearEnd() {
    if (!_favoritesScrollController.hasClients ||
        _favoritesScrollController.position.extentAfter > 200) {
      return;
    }
    context.read<PoiSearchCubit>().loadMoreFavorites();
  }
}

final class _PickerTabToggle extends StatelessWidget {
  const _PickerTabToggle({required this.tabIndex, required this.onChanged});

  final int tabIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F5EF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDCE2DD)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _PickerTabButton(
              key: const Key('picker-tab-search'),
              label: 'Tìm kiếm',
              selected: tabIndex == 0,
              onTap: () => onChanged(0),
            ),
          ),
          Expanded(
            child: _PickerTabButton(
              key: const Key('picker-tab-favorites'),
              label: 'Yêu thích ♥',
              selected: tabIndex == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

final class _PickerTabButton extends StatelessWidget {
  const _PickerTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: selected ? const Color(0xFF174B4A) : const Color(0xFF5B6E69),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

final class _PoiHoursFilterBar extends StatelessWidget {
  const _PoiHoursFilterBar({
    required this.totalCount,
    required this.openCount,
    required this.onlyOpen,
    required this.onChanged,
    required this.plannedDays,
  });

  final int totalCount;
  final int openCount;
  final bool onlyOpen;
  final List<TripDayHours> plannedDays;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheduleRange = plannedHoursLabel(plannedDays);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: Color(0xFFEEF1EE)),
        ),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _HoursFilterChip(
            label: 'Tất cả ($totalCount)',
            selected: !onlyOpen,
            onTap: () => onChanged(false),
          ),
          _HoursFilterChip(
            label: 'Mở hợp giờ đi ($openCount)',
            selected: onlyOpen,
            onTap: () => onChanged(true),
          ),
          if (scheduleRange != null)
            Text.rich(
              TextSpan(
                text: 'Lịch: ',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF5B6E69),
                  fontSize: 11.5,
                ),
                children: [
                  TextSpan(
                    text: scheduleRange,
                    style: const TextStyle(
                      color: Color(0xFF174B4A),
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

final class _HoursFilterChip extends StatelessWidget {
  const _HoursFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE8F0EA) : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? const Color(0xFFC5D9CE) : const Color(0xFFDCE2DD),
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: selected ? const Color(0xFF174B4A) : const Color(0xFF5B6E69),
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

final class _PoiCategoryTile extends StatelessWidget {
  const _PoiCategoryTile({this.categoryName, this.dimmed = false});

  final String? categoryName;
  final bool dimmed;

  IconData _resolveIcon() {
    final raw = (categoryName ?? '').toLowerCase();
    if (raw.contains('chùa') ||
        raw.contains('temple') ||
        raw.contains('bảo tàng') ||
        raw.contains('museum') ||
        raw.contains('heritage') ||
        raw.contains('di tích')) {
      return Icons.account_balance_outlined;
    }
    if (raw.contains('biển') ||
        raw.contains('beach') ||
        raw.contains('vịnh') ||
        raw.contains('đảo') ||
        raw.contains('cù lao')) {
      return Icons.beach_access_outlined;
    }
    if (raw.contains('chợ') ||
        raw.contains('market') ||
        raw.contains('ẩm thực') ||
        raw.contains('food') ||
        raw.contains('quán') ||
        raw.contains('cafe') ||
        raw.contains('nhà hàng')) {
      return Icons.storefront_outlined;
    }
    if (raw.contains('núi') ||
        raw.contains('đèo') ||
        raw.contains('công viên') ||
        raw.contains('park') ||
        raw.contains('mountain') ||
        raw.contains('nature') ||
        raw.contains('hill')) {
      return Icons.landscape_outlined;
    }
    if (raw.contains('khách sạn') ||
        raw.contains('hotel') ||
        raw.contains('resort') ||
        raw.contains('lưu trú') ||
        raw.contains('stay')) {
      return Icons.hotel_outlined;
    }
    return Icons.place_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: dimmed ? const Color(0xFFEFF1EE) : const Color(0xFFE8F0EA),
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(
        _resolveIcon(),
        size: 18,
        color: dimmed ? const Color(0xFF5B6E69) : const Color(0xFF174B4A),
      ),
    );
  }
}

final class _PoiHoursDotText extends StatelessWidget {
  const _PoiHoursDotText({required this.badge});

  final PoiHoursBadgeInfo? badge;

  @override
  Widget build(BuildContext context) {
    if (badge == null) {
      return Text(
        'Chưa rõ giờ',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: const Color(0xFF5B6E69),
          fontSize: 12,
        ),
      );
    }

    final (dotColor, textColor) = switch (badge!.tone) {
      PoiHoursTone.open => (const Color(0xFF0E7A56), const Color(0xFF174B4A)),
      PoiHoursTone.amber => (const Color(0xFFD97706), const Color(0xFFB45309)),
      PoiHoursTone.closed => (const Color(0xFFC8233F), const Color(0xFFB91C1C)),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6.5,
          height: 6.5,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            badge!.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

final class _PoiPickerRowBody extends StatelessWidget {
  const _PoiPickerRowBody({
    required this.poi,
    this.hoursBadge,
    this.kmLabel,
    this.trailingBadge,
    this.showCategoryTile = true,
    this.showPrice = true,
  });

  final SelectablePoi poi;
  final PoiHoursBadgeInfo? hoursBadge;
  final String? kmLabel;
  final Widget? trailingBadge;
  final bool showCategoryTile;
  final bool showPrice;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isClosed = hoursBadge?.tone == PoiHoursTone.closed;
    final categoryLabel = poi.categoryName?.trim().isNotEmpty == true
        ? poi.categoryName!.trim()
        : 'Điểm tham quan';
    final addressLabel = poi.address?.trim().isNotEmpty == true
        ? poi.address!.trim()
        : null;

    final titleStyle = textTheme.bodyMedium?.copyWith(
      fontSize: 14.5,
      fontWeight: FontWeight.w600,
      height: 1.35,
      color: const Color(0xFF1C2928),
    );

    return Opacity(
      opacity: isClosed ? 0.62 : 1.0,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showCategoryTile) ...[
            _PoiCategoryTile(categoryName: poi.categoryName, dimmed: isClosed),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (trailingBadge != null)
                  Text.rich(
                    TextSpan(
                      text: poi.name,
                      style: titleStyle,
                      children: [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: trailingBadge!,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  )
                else
                  Text(
                    poi.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(
                    text: categoryLabel,
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF465A56),
                    ),
                    children: [
                      if (addressLabel != null)
                        TextSpan(
                          text: ' · $addressLabel',
                          style: const TextStyle(
                            fontWeight: FontWeight.w400,
                            color: Color(0xFF5B6E69),
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  // Wraps instead of overflowing on a narrow phone with large
                  // text.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      _PoiHoursDotText(badge: hoursBadge),
                      if (showPrice)
                        Text(
                          switch (poi.estimatedVisitCost) {
                            null => 'Chưa có giá',
                            <= 0 => 'Miễn phí',
                            final cost => formatVnd(cost),
                          },
                          style: textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF174B4A),
                          ),
                        ),
                      if (kmLabel != null)
                        Text(
                          kmLabel!,
                          style: textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF5B6E69),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final class _PoiPickerRow extends StatelessWidget {
  const _PoiPickerRow({
    required this.poi,
    this.hoursBadge,
    this.kmLabel,
    this.trailingBadge,
    this.showPrice = true,
    this.onTap,
  });

  final SelectablePoi poi;
  final PoiHoursBadgeInfo? hoursBadge;
  final String? kmLabel;
  final Widget? trailingBadge;
  final bool showPrice;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      child: _PoiPickerRowBody(
        poi: poi,
        hoursBadge: hoursBadge,
        kmLabel: kmLabel,
        trailingBadge: trailingBadge,
        showPrice: showPrice,
      ),
    ),
  );
}

final class _PickerBadge extends StatelessWidget {
  const _PickerBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foreground,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Starting-point search over typed addresses (geocoded) and catalog places.
final class _StartPlacePickerSheet extends StatefulWidget {
  const _StartPlacePickerSheet({
    required this.plannedDays,
    this.near,
    this.visitDate,
  });

  /// Ranks addresses closer to the Traveler when a location is known.
  final DeviceLocation? near;
  final List<TripDayHours> plannedDays;

  /// The trip day the opening hours are for (DN-01); null is today.
  final DateTime? visitDate;

  @override
  State<_StartPlacePickerSheet> createState() => _StartPlacePickerSheetState();
}

class _StartPlacePickerSheetState extends State<_StartPlacePickerSheet> {
  final _queryController = TextEditingController();
  Timer? _searchDebounce;
  var _hasSearched = false;
  DeviceLocation? _near;

  @override
  void initState() {
    super.initState();
    _near = widget.near;
    context.read<PoiSearchCubit>().prepareScope();
    context.read<AddressSearchCubit>().reset();
    if (_near == null) _locateQuietly();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadInitialPlaces();
    });
  }

  /// Ranks address results near the Traveler even before a starting point is
  /// chosen, so "FPT University" finds the local campus first. Uses the
  /// location only when permission was already granted: opening this sheet
  /// must not raise a permission prompt.
  Future<void> _locateQuietly() async {
    if (!serviceLocator.isRegistered<DeviceLocationService>()) return;
    final service = serviceLocator<DeviceLocationService>();
    try {
      final permission = await service.checkPermission();
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return;
      }
      final location = await service.getCurrentLocation();
      if (mounted) setState(() => _near = location);
    } catch (_) {
      // Without a location the search simply is not ranked by distance.
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final addressAvailable = context.read<AddressSearchCubit>().isAvailable;
    final hasTypedQuery = _queryController.text.trim().isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.sm,
          bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chọn điểm xuất phát',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _queryController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: addressAvailable
                      ? 'Địa chỉ hoặc tên địa điểm'
                      : 'Tên địa điểm',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _queryController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Xoá từ khoá',
                          onPressed: _clearQuery,
                        )
                      : null,
                ),
                onChanged: _onQueryChanged,
                onSubmitted: (_) => _search(),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: _hasSearched
                    ? ListView(
                        children: [
                          if (addressAvailable && hasTypedQuery)
                            ..._addressSection(context),
                          ..._placeSection(context),
                        ],
                      )
                    : const Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _addressSection(BuildContext context) {
    final state = context.watch<AddressSearchCubit>().state;
    return [
      const _SectionHeader('Địa chỉ'),
      switch (state.status) {
        AddressSearchStatus.searching => const _SectionLoading(),
        AddressSearchStatus.failure => _SectionMessage(
          state.message ?? 'Tìm kiếm địa chỉ hiện không khả dụng.',
        ),
        _ when state.candidates.isEmpty => const _SectionMessage(
          'Không tìm thấy địa chỉ phù hợp.',
        ),
        _ => Column(
          children: [
            if (state.message != null) _SectionMessage(state.message!),
            for (final candidate in state.candidates)
              ListTile(
                leading: const Icon(Icons.home_work_outlined),
                title: Text(candidate.name),
                subtitle: Text(candidate.fullAddress),
                trailing: state.resolvingId == candidate.id
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                enabled: state.resolvingId == null,
                onTap: () => _pickAddress(candidate),
              ),
          ],
        ),
      },
    ];
  }

  List<Widget> _placeSection(BuildContext context) {
    final state = context.watch<PoiSearchCubit>().state;
    return [
      const _SectionHeader('Địa điểm'),
      switch (state.status) {
        PoiSearchStatus.searching => const _SectionLoading(),
        PoiSearchStatus.failure => _SectionMessage(
          state.message ?? 'Không thể tải danh sách địa điểm.',
        ),
        _ when state.results.isEmpty => const _SectionMessage(
          'Không tìm thấy địa điểm phù hợp.',
        ),
        _ => Column(
          children: [
            for (var i = 0; i < state.results.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 0.8,
                  color: Theme.of(
                    context,
                  ).colorScheme.outlineVariant.withValues(alpha: 0.65),
                ),
              _PoiPickerRow(
                poi: state.results[i],
                // A place to leave from: its ticket price does not matter.
                showPrice: false,
                hoursBadge: evaluateTripHoursBadge(
                  state.results[i],
                  widget.plannedDays,
                ),
                kmLabel: _near != null
                    ? '${_distanceKm(_near!, state.results[i]).toStringAsFixed(1)} km'
                    : null,
                onTap: () => Navigator.of(context).pop(
                  _StartChoice(
                    label: state.results[i].name,
                    latitude: state.results[i].latitude,
                    longitude: state.results[i].longitude,
                  ),
                ),
              ),
            ],
          ],
        ),
      },
    ];
  }

  Future<void> _pickAddress(AddressCandidate candidate) async {
    final address = await context.read<AddressSearchCubit>().resolve(candidate);
    if (address == null || !mounted) return;
    Navigator.of(context).pop(
      _StartChoice(
        label: address.label,
        latitude: address.latitude,
        longitude: address.longitude,
      ),
    );
  }

  void _onQueryChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (_queryController.text.trim().isEmpty) {
        _loadInitialPlaces();
      } else {
        _search();
      }
    });
    setState(() {});
  }

  void _clearQuery() {
    _queryController.clear();
    _loadInitialPlaces();
  }

  void _loadInitialPlaces() {
    _searchDebounce?.cancel();
    setState(() => _hasSearched = true);
    context.read<AddressSearchCubit>().reset();
    context.read<PoiSearchCubit>().search(
      query: '',
      visitDate: widget.visitDate,
    );
  }

  void _search() {
    _searchDebounce?.cancel();
    final query = _queryController.text;
    if (query.trim().isEmpty) {
      _loadInitialPlaces();
      return;
    }
    setState(() => _hasSearched = true);
    context.read<AddressSearchCubit>().search(query, near: _near);
    context.read<PoiSearchCubit>().search(
      query: query,
      visitDate: widget.visitDate,
    );
  }
}

final class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );
}

final class _SectionLoading extends StatelessWidget {
  const _SectionLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(AppSpacing.sm),
    child: Center(child: CircularProgressIndicator()),
  );
}

final class _SectionMessage extends StatelessWidget {
  const _SectionMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Text(message, style: Theme.of(context).textTheme.bodySmall),
  );
}
