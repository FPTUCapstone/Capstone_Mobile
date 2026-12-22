import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_location_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_pois_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/poi_discovery_use_cases.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/set_poi_favorite_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_list_state.dart';

final class PoiListCubit extends Cubit<PoiListState> {
  PoiListCubit({
    required GetPoisUseCase getPois,
    GetPoiLocationUseCase? getLocation,
    DiscoverPoisUseCase? discoverPois,
    GetPoiCitiesUseCase? getCities,
    GetNearbyPoiCityUseCase? getNearbyCity,
    GetPoiCategoriesUseCase? getCategories,
    GetPoiFavoriteStatusesUseCase? getFavoriteStatuses,
    SetPoiFavoriteUseCase? setFavorite,
    SendPoiNotInterestedUseCase? sendNotInterested,
  }) : _getPois = getPois,
       _getLocation = getLocation,
       _discoverPois = discoverPois,
       _getCities = getCities,
       _getNearbyCity = getNearbyCity,
       _getCategories = getCategories,
       _getFavoriteStatuses = getFavoriteStatuses,
       _setFavorite = setFavorite,
       _sendNotInterested = sendNotInterested,
       super(const PoiListState());

  final GetPoisUseCase _getPois;
  final GetPoiLocationUseCase? _getLocation;
  final DiscoverPoisUseCase? _discoverPois;
  final GetPoiCitiesUseCase? _getCities;
  final GetNearbyPoiCityUseCase? _getNearbyCity;
  final GetPoiCategoriesUseCase? _getCategories;
  final GetPoiFavoriteStatusesUseCase? _getFavoriteStatuses;
  final SetPoiFavoriteUseCase? _setFavorite;
  final SendPoiNotInterestedUseCase? _sendNotInterested;

  /// Places the traveler said "Không quan tâm" to: hidden from "Dành cho bạn"
  /// for the rest of the session, including later pages and refreshes.
  final Set<int> _dismissedIds = {};

  /// Dismissals still inside their undo window, with where to put them back.
  final Map<int, ({PoiSummary item, int index})> _pendingNotInterested = {};

  int _requestEpoch = 0;
  int _latestResolvedEpoch = 0;
  bool _isTraveler = false;
  bool _manualCitySelected = false;
  bool _metadataLoaded = false;
  String? _detectedCity;

  bool get _hasTravelerDiscovery => _isTraveler && _discoverPois != null;

  PoiFeed get _defaultFeed =>
      _hasTravelerDiscovery ? PoiFeed.personalized : PoiFeed.popular;

  PoiSort get _defaultSort => PoiSort.popular;

  Future<void> loadInitial({bool isTraveler = false}) {
    _isTraveler = isTraveler;
    if (!_metadataLoaded) {
      _metadataLoaded = true;
      unawaited(_loadMetadata());
    }
    return _replace(
      state.query.copyWith(sort: _defaultSort, page: 1),
      feed: _defaultFeed,
      isTraveler: isTraveler,
    );
  }

  Future<void> refresh() => _replace(state.query.copyWith(page: 1));

  Future<void> submitSearch(String search) =>
      _replace(state.query.copyWith(search: search.trim(), page: 1));

  Future<void> setOpenNow(bool value) =>
      _replace(state.query.copyWith(openNow: value, page: 1));

  Future<void> setSort(PoiSort sort) {
    final nextFeed = _syncFeedForSort(sort, state.feed);
    return _replace(state.query.copyWith(sort: sort, page: 1), feed: nextFeed);
  }

  Future<void> selectCategory(int? categoryId) =>
      _replace(state.query.copyWith(categoryId: categoryId, page: 1));

  Future<void> selectCity(String? city) {
    _manualCitySelected = true;
    final normalized = city?.trim();
    return _replace(
      state.query.copyWith(
        city: normalized != null && normalized.isNotEmpty ? normalized : null,
        maxDistanceKm: null,
        page: 1,
      ),
      locationMessage: null,
    );
  }

  Future<void> setMaxDistanceKm(double? maxDistanceKm) {
    if (!state.query.hasOrigin) return Future.value();
    return _replace(
      state.query.copyWith(maxDistanceKm: maxDistanceKm, page: 1),
    );
  }

  Future<void> expandRadius() {
    final current = state.query.maxDistanceKm;
    if (!state.query.hasOrigin || current == null) return Future.value();
    final next = current >= 50 ? null : (current * 2).clamp(1.0, 50.0);
    return _replace(state.query.copyWith(maxDistanceKm: next, page: 1));
  }

  Future<void> applyFilters({
    required bool openNow,
    required int? categoryId,
    required double? maxDistanceKm,
    required PoiSort sort,
  }) {
    final safeSort = sort == PoiSort.distance && !state.query.hasOrigin
        ? _defaultSort
        : sort;
    final nextFeed = _syncFeedForSort(safeSort, state.feed);
    return _replace(
      state.query.copyWith(
        openNow: openNow,
        categoryId: categoryId,
        maxDistanceKm: state.query.hasOrigin ? maxDistanceKm : null,
        sort: safeSort,
        page: 1,
      ),
      feed: nextFeed,
    );
  }

  Future<void> setFeed(PoiFeed feed) {
    if (feed == PoiFeed.nearby) {
      if (!state.query.hasOrigin) {
        return requestLocation(targetFeed: PoiFeed.nearby);
      }
      final targetCity =
          _detectedCity ??
          _nearestLoadedCity(
            state.query.originLatitude!,
            state.query.originLongitude!,
          )?.city ??
          state.query.city;
      final cityChanged = targetCity != state.query.city;
      return _replace(
        state.query.copyWith(
          city: targetCity,
          maxDistanceKm: cityChanged ? null : state.query.maxDistanceKm,
          sort: PoiSort.distance,
          page: 1,
        ),
        feed: PoiFeed.nearby,
      );
    }
    return _replace(
      state.query.copyWith(sort: PoiSort.popular, page: 1),
      feed: feed,
    );
  }

  Future<void> resetFilters() {
    _manualCitySelected = true;
    final nextFeed = state.feed == PoiFeed.favorites
        ? PoiFeed.favorites
        : _defaultFeed;
    return _replace(
      PoiQuery(
        originLatitude: state.query.originLatitude,
        originLongitude: state.query.originLongitude,
        sort: _defaultSort,
      ),
      feed: nextFeed,
    );
  }

  void setMapView(bool value) {
    if (isClosed) return;
    emit(state.copyWith(isMapView: value));
  }

  void selectPoi(int id) {
    if (isClosed) return;
    emit(state.copyWith(selectedPoiId: id));
  }

  void dismissLocationMessage() {
    if (isClosed) return;
    emit(state.copyWith(locationMessage: null));
  }

  void dismissFavoriteError() {
    if (isClosed) return;
    emit(state.copyWith(favoriteErrorMessage: null));
  }

  Future<void> toggleLocation() {
    if (state.query.hasOrigin) {
      return disableLocation();
    }
    return requestLocation();
  }

  Future<void> disableLocation() {
    _detectedCity = null;
    final nextSort = state.query.sort == PoiSort.distance
        ? _defaultSort
        : state.query.sort;
    final nextFeed = state.feed == PoiFeed.nearby ? _defaultFeed : state.feed;
    return _replace(
      state.query.copyWith(
        originLatitude: null,
        originLongitude: null,
        maxDistanceKm: null,
        sort: nextSort,
        page: 1,
      ),
      feed: nextFeed,
      locationMessage: null,
    );
  }

  Future<void> toggleFavorite(int poiId) async {
    if (isClosed || !_isTraveler || _setFavorite == null) return;
    if (state.pendingFavoriteIds.contains(poiId)) return;

    final wasFavorite = state.favoriteIds.contains(poiId);
    final nextFavorite = !wasFavorite;
    final previousItems = state.items;
    final previousTotalCount = state.totalCount;
    final wasFavoritesFeed = state.feed == PoiFeed.favorites;

    final optimistic = Set<int>.from(state.favoriteIds);
    if (nextFavorite) {
      optimistic.add(poiId);
    } else {
      optimistic.remove(poiId);
    }
    final pending = Set<int>.from(state.pendingFavoriteIds)..add(poiId);
    final nextItems = wasFavoritesFeed && !nextFavorite
        ? state.items.where((item) => item.id != poiId).toList(growable: false)
        : state.items;
    final nextTotalCount = wasFavoritesFeed && !nextFavorite
        ? (state.totalCount > 0 ? state.totalCount - 1 : 0)
        : state.totalCount;

    emit(
      state.copyWith(
        items: nextItems,
        totalCount: nextTotalCount,
        favoriteIds: optimistic,
        pendingFavoriteIds: pending,
        favoriteErrorMessage: null,
      ),
    );

    try {
      final saved = await _setFavorite(poiId, isFavorite: nextFavorite);
      if (isClosed) return;
      final confirmed = Set<int>.from(state.favoriteIds);
      if (saved) {
        confirmed.add(poiId);
      } else {
        confirmed.remove(poiId);
      }
      final updatedPending = Set<int>.from(state.pendingFavoriteIds)
        ..remove(poiId);
      emit(
        state.copyWith(
          favoriteIds: confirmed,
          pendingFavoriteIds: updatedPending,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed) return;
      final reverted = Set<int>.from(state.favoriteIds);
      if (wasFavorite) {
        reverted.add(poiId);
      } else {
        reverted.remove(poiId);
      }
      final updatedPending = Set<int>.from(state.pendingFavoriteIds)
        ..remove(poiId);
      final restoreItems =
          wasFavoritesFeed && !nextFavorite && state.feed == PoiFeed.favorites;
      emit(
        state.copyWith(
          items: restoreItems ? previousItems : state.items,
          totalCount: restoreItems ? previousTotalCount : state.totalCount,
          favoriteIds: reverted,
          pendingFavoriteIds: updatedPending,
          favoriteErrorMessage: failure.message,
        ),
      );
    }
  }

  /// "Không quan tâm" on a place in "Dành cho bạn": hides it at once. The
  /// dislike is sent by [confirmNotInterested] when the undo window is over, or
  /// when the cubit closes. Returns false when nothing was hidden.
  bool dismissNotInterested(int poiId) {
    if (isClosed ||
        !_isTraveler ||
        _sendNotInterested == null ||
        state.feed != PoiFeed.personalized) {
      return false;
    }
    final index = state.items.indexWhere((item) => item.id == poiId);
    if (index < 0) return false;
    _dismissedIds.add(poiId);
    _pendingNotInterested[poiId] = (item: state.items[index], index: index);
    emit(
      state.copyWith(
        items: [...state.items]..removeAt(index),
        selectedPoiId: state.selectedPoiId == poiId
            ? null
            : state.selectedPoiId,
      ),
    );
    return true;
  }

  /// "Hoàn tác": puts the place back where it was and sends nothing.
  void undoNotInterested(int poiId) {
    final pending = _pendingNotInterested.remove(poiId);
    if (pending == null) return;
    _dismissedIds.remove(poiId);
    if (isClosed ||
        state.feed != PoiFeed.personalized ||
        state.items.any((item) => item.id == poiId)) {
      return;
    }
    final index = pending.index.clamp(0, state.items.length);
    emit(state.copyWith(items: [...state.items]..insert(index, pending.item)));
  }

  /// Sends the dislike of a dismissal whose undo window is over.
  Future<void> confirmNotInterested(int poiId) async {
    if (_pendingNotInterested.remove(poiId) == null) return;
    await _sendDislike(poiId);
  }

  Future<void> _sendDislike(int poiId) async {
    final send = _sendNotInterested;
    if (send == null) return;
    try {
      await send(poiId);
    } on Failure {
      // Optional signal: the place is already hidden for this session.
    }
  }

  List<PoiSummary> _withoutDismissed(List<PoiSummary> items, PoiFeed feed) =>
      feed == PoiFeed.personalized && _dismissedIds.isNotEmpty
      ? items
            .where((item) => !_dismissedIds.contains(item.id))
            .toList(growable: false)
      : items;

  @override
  Future<void> close() {
    // Leaving the page must not lose a dismissal still inside its undo window.
    for (final poiId in _pendingNotInterested.keys.toList()) {
      unawaited(_sendDislike(poiId));
    }
    _pendingNotInterested.clear();
    return super.close();
  }

  Future<void> loadNextPage() async {
    if (isClosed ||
        state.isLoadingMore ||
        !state.canLoadMore ||
        _latestResolvedEpoch < _requestEpoch) {
      return;
    }
    final requestEpoch = _requestEpoch;
    final query = state.query;
    final feed = state.feed;
    final nextPage = state.page + 1;
    emit(state.copyWith(isLoadingMore: true, failure: null));
    try {
      final result = await _fetchPage(query.copyWith(page: nextPage), feed);
      if (isClosed || requestEpoch != _requestEpoch) return;
      final byId = {for (final item in state.items) item.id: item};
      for (final item in _withoutDismissed(result.items, feed)) {
        byId[item.id] = item;
      }
      final nextFavoriteIds = feed == PoiFeed.favorites
          ? {...state.favoriteIds, for (final item in result.items) item.id}
          : state.favoriteIds;
      emit(
        state.copyWith(
          status: PoiListStatus.success,
          items: byId.values.toList(growable: false),
          query: state.query.copyWith(page: result.page),
          page: result.page,
          totalCount: result.totalCount,
          totalPages: result.totalPages,
          hasPreferences: result.hasPreferences,
          personalizedCount: result.personalizedCount,
          favoriteIds: nextFavoriteIds,
          isLoadingMore: false,
          failure: null,
          validationFailure: null,
        ),
      );
      if (feed != PoiFeed.favorites) {
        _triggerFavoriteSync(
          result.items.map((item) => item.id).toList(growable: false),
          requestEpoch,
        );
      }
    } on ValidationFailure catch (failure) {
      if (isClosed || requestEpoch != _requestEpoch) return;
      emit(state.copyWith(isLoadingMore: false, validationFailure: failure));
    } on Failure catch (failure) {
      if (isClosed || requestEpoch != _requestEpoch) return;
      emit(state.copyWith(isLoadingMore: false, failure: failure));
    }
  }

  Future<bool> requestLocation({
    PoiFeed? targetFeed,
    bool forceCitySync = true,
  }) async {
    if (isClosed || _getLocation == null || state.isLocating) return false;
    final requestEpoch = ++_requestEpoch;
    if (forceCitySync) {
      _manualCitySelected = false;
    }
    final previousFeed = state.feed;
    final previousStatus = state.status;
    emit(
      state.copyWith(
        feed: targetFeed ?? state.feed,
        status: targetFeed != null ? PoiListStatus.loading : state.status,
        isLocating: true,
        locationMessage: targetFeed != null ? 'Đang xác định vị trí…' : null,
      ),
    );
    try {
      final location = await _getLocation();
      if (isClosed || requestEpoch != _requestEpoch) return false;

      String? detectedCity;
      String? notice;
      final shouldDetectCity =
          (forceCitySync ||
              (!_manualCitySelected && state.query.city == null)) &&
          (_getNearbyCity != null || state.cities.isNotEmpty);
      if (shouldDetectCity) {
        PoiCityOption? nearby;
        var resolvedFromApi = false;
        if (_getNearbyCity != null) {
          try {
            nearby = await _getNearbyCity(
              latitude: location.latitude,
              longitude: location.longitude,
            );
            resolvedFromApi = true;
            if (isClosed || requestEpoch != _requestEpoch) return false;
          } on Failure {
            if (isClosed || requestEpoch != _requestEpoch) return false;
            nearby = _nearestLoadedCity(location.latitude, location.longitude);
          }
        } else {
          nearby = _nearestLoadedCity(location.latitude, location.longitude);
        }

        if (nearby != null) {
          detectedCity = nearby.city;
          _detectedCity = nearby.city;
          notice = 'Đã bật vị trí · Đang khám phá ${nearby.city}.';
        } else if (resolvedFromApi) {
          _detectedCity = null;
          notice =
              'Đã bật vị trí. Khu vực hiện tại chưa nằm trong danh sách hỗ trợ.';
        }
      }

      final nextFeed = targetFeed ?? state.feed;
      final nextSort = targetFeed == PoiFeed.nearby
          ? PoiSort.distance
          : state.query.sort;
      final nextCity = detectedCity ?? state.query.city;
      final cityChanged = nextCity != state.query.city;
      await _replace(
        state.query.copyWith(
          originLatitude: location.latitude,
          originLongitude: location.longitude,
          city: nextCity,
          maxDistanceKm: cityChanged ? null : state.query.maxDistanceKm,
          sort: nextSort,
          page: 1,
        ),
        isLocating: true,
        feed: nextFeed,
        locationMessage: notice,
      );
      return !isClosed &&
          state.query.originLatitude == location.latitude &&
          state.query.originLongitude == location.longitude;
    } on LocationPermissionFailure catch (failure) {
      if (isClosed || requestEpoch != _requestEpoch) return false;
      _latestResolvedEpoch = requestEpoch;
      emit(
        state.copyWith(
          feed: targetFeed != null ? previousFeed : state.feed,
          status: targetFeed != null
              ? (previousStatus == PoiListStatus.initial
                    ? PoiListStatus.success
                    : previousStatus)
              : state.status,
          isLocating: false,
          locationMessage: failure.message,
        ),
      );
      return false;
    } on Failure catch (failure) {
      if (isClosed || requestEpoch != _requestEpoch) return false;
      _latestResolvedEpoch = requestEpoch;
      emit(
        state.copyWith(
          feed: targetFeed != null ? previousFeed : state.feed,
          status: targetFeed != null
              ? (previousStatus == PoiListStatus.initial
                    ? PoiListStatus.success
                    : previousStatus)
              : state.status,
          isLocating: false,
          locationMessage: failure.message,
        ),
      );
      return false;
    }
  }

  static const double _maxNearbyCityDistanceKm = 40.0;

  PoiCityOption? _nearestLoadedCity(double latitude, double longitude) {
    PoiCityOption? best;
    var bestDistance = double.infinity;
    for (final option in state.cities) {
      final distance = _haversineKm(
        latitude,
        longitude,
        option.centerLatitude,
        option.centerLongitude,
      );
      if (distance > _maxNearbyCityDistanceKm) continue;
      if (distance < bestDistance ||
          (distance == bestDistance &&
              best != null &&
              option.city.compareTo(best.city) < 0)) {
        best = option;
        bestDistance = distance;
      }
    }
    return best;
  }

  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const radians = math.pi / 180.0;
    final radLat1 = lat1 * radians;
    final radLat2 = lat2 * radians;
    final dLat = radLat2 - radLat1;
    final dLon = (lon2 - lon1) * radians;
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(radLat1) * math.cos(radLat2) * math.pow(math.sin(dLon / 2), 2);
    return 6371.0088 * 2 * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
  }

  PoiFeed _syncFeedForSort(PoiSort sort, PoiFeed currentFeed) {
    if (!_hasTravelerDiscovery) return currentFeed;
    if (currentFeed == PoiFeed.personalized) {
      if (sort == PoiSort.rating || sort == PoiSort.name) {
        return PoiFeed.popular;
      }
      if (sort == PoiSort.distance) {
        return PoiFeed.nearby;
      }
    }
    return currentFeed;
  }

  Future<void> _loadMetadata() async {
    if (_getCities != null) {
      try {
        final cities = await _getCities();
        if (!isClosed) {
          emit(state.copyWith(cities: cities));
        }
      } on Failure {
        // Non-blocking: list works without city chips.
      }
    }
    if (_getCategories != null) {
      try {
        final categories = await _getCategories();
        if (!isClosed) {
          emit(state.copyWith(categories: categories));
        }
      } on Failure {
        // Non-blocking: list works without category chips.
      }
    }
  }

  Future<PagedPoiResult> _fetchPage(PoiQuery query, PoiFeed feed) async {
    final usesDiscoveryEndpoint =
        _hasTravelerDiscovery &&
        (feed == PoiFeed.personalized || feed == PoiFeed.favorites);
    if (usesDiscoveryEndpoint) {
      try {
        return await _discoverPois!(query, feed: feed);
      } on Failure catch (failure) {
        if (feed == PoiFeed.favorites || failure is ValidationFailure) {
          rethrow;
        }
        if (failure is AuthenticationFailure ||
            failure is PermissionFailure ||
            failure is NotFoundFailure) {
          return _getPois(query);
        }
        rethrow;
      }
    }
    return _getPois(query);
  }

  void _triggerFavoriteSync(List<int> ids, int requestEpoch) {
    if (!_isTraveler || _getFavoriteStatuses == null || ids.isEmpty) return;
    unawaited(_syncFavorites(ids, requestEpoch));
  }

  Future<void> _syncFavorites(List<int> ids, int requestEpoch) async {
    try {
      final fetched = await _getFavoriteStatuses!(ids);
      if (isClosed || requestEpoch != _requestEpoch) return;
      final merged = Set<int>.from(state.favoriteIds);
      for (final id in ids) {
        if (state.pendingFavoriteIds.contains(id)) continue;
        if (fetched.contains(id)) {
          merged.add(id);
        } else {
          merged.remove(id);
        }
      }
      emit(state.copyWith(favoriteIds: merged));
    } on Failure {
      // Non-blocking: quick favorite status failure never breaks explore.
    }
  }

  Future<void> _replace(
    PoiQuery query, {
    bool isLocating = false,
    PoiFeed? feed,
    bool? isTraveler,
    Object? locationMessage = _keepLocationMessage,
  }) async {
    if (isClosed) return;
    final requestEpoch = ++_requestEpoch;
    final hasData = state.items.isNotEmpty;
    final effectiveFeed = feed ?? state.feed;
    emit(
      state.copyWith(
        status: hasData ? PoiListStatus.success : PoiListStatus.loading,
        query: query,
        feed: effectiveFeed,
        isTraveler: isTraveler ?? state.isTraveler,
        isLoadingMore: false,
        isLocating: isLocating,
        failure: null,
        validationFailure: null,
        locationMessage: identical(locationMessage, _keepLocationMessage)
            ? state.locationMessage
            : locationMessage,
      ),
    );
    try {
      final result = await _fetchPage(query, effectiveFeed);
      if (isClosed || requestEpoch != _requestEpoch) return;
      _latestResolvedEpoch = requestEpoch;
      final nextFavoriteIds = effectiveFeed == PoiFeed.favorites
          ? {...state.favoriteIds, for (final item in result.items) item.id}
          : state.favoriteIds;
      final items = _withoutDismissed(result.items, effectiveFeed);
      emit(
        state.copyWith(
          status: PoiListStatus.success,
          items: items,
          query: query.copyWith(page: result.page),
          page: result.page,
          totalCount: result.totalCount,
          totalPages: result.totalPages,
          hasPreferences: result.hasPreferences,
          personalizedCount: result.personalizedCount,
          favoriteIds: nextFavoriteIds,
          isLocating: false,
          failure: null,
          validationFailure: null,
          selectedPoiId: items.isEmpty ? null : items.first.id,
        ),
      );
      if (effectiveFeed != PoiFeed.favorites) {
        _triggerFavoriteSync(
          result.items.map((item) => item.id).toList(growable: false),
          requestEpoch,
        );
      }
    } on ValidationFailure catch (failure) {
      if (isClosed || requestEpoch != _requestEpoch) return;
      _latestResolvedEpoch = requestEpoch;
      emit(
        state.copyWith(
          status: hasData ? PoiListStatus.success : PoiListStatus.failure,
          isLocating: false,
          validationFailure: failure,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || requestEpoch != _requestEpoch) return;
      _latestResolvedEpoch = requestEpoch;
      emit(
        state.copyWith(
          status: hasData ? PoiListStatus.success : PoiListStatus.failure,
          isLocating: false,
          failure: failure,
        ),
      );
    }
  }

  static const _keepLocationMessage = Object();
}
