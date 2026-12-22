import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_state.dart';

final class PoiSearchCubit extends Cubit<PoiSearchState> {
  PoiSearchCubit({
    required DeviceLocationService locationService,
    required PointOfInterestRepository repository,
  }) : _locationService = locationService,
       _repository = repository,
       super(const PoiSearchState.initial());

  static const _favoritesPageSize = 20;

  final DeviceLocationService _locationService;
  final PointOfInterestRepository _repository;
  int _operationGeneration = 0;
  int _favoritesGeneration = 0;
  _PoiSearchParameters? _activeSearch;
  _PoiSearchParameters? _activeFavorites;
  bool _isLoadingMore = false;
  bool _isLoadingMoreFavorites = false;
  int _currentPage = 0;
  int _favoritesPage = 0;

  Future<void> useCurrentLocation() async {
    final generation = ++_operationGeneration;
    if (isClosed) return;
    emit(const PoiSearchState.locating());
    try {
      final location = await _locationService.getCurrentLocation();
      if (generation != _operationGeneration || isClosed) return;
      emit(PoiSearchState.locationReady(location));
    } on LocationServiceDisabledException {
      if (generation != _operationGeneration || isClosed) return;
      emit(
        const PoiSearchState.failure(
          'Hãy bật dịch vụ vị trí hoặc chọn một địa điểm.',
        ),
      );
    } on LocationPermissionDeniedException {
      if (generation != _operationGeneration || isClosed) return;
      emit(
        const PoiSearchState.failure(
          'Chưa cấp quyền truy cập vị trí. Vui lòng chọn một địa điểm.',
        ),
      );
    } catch (_) {
      if (generation != _operationGeneration || isClosed) return;
      emit(
        const PoiSearchState.failure(
          'Không thể xác định vị trí hiện tại của bạn. Vui lòng chọn một địa điểm.',
        ),
      );
    }
  }

  void reset({PoiSearchScope? scope}) {
    _operationGeneration++;
    _activeSearch = null;
    _isLoadingMore = false;
    _currentPage = 0;
    emit(
      state.copyWith(
        status: PoiSearchStatus.initial,
        currentLocation: null,
        results: const [],
        totalCount: 0,
        isLoadingMore: false,
        scope: scope,
        message: null,
      ),
    );
  }

  void prepareScope({
    DeviceLocation? near,
    int? radiusKm,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
  }) {
    final targetScope = PoiSearchScope.fromLocation(
      near: near,
      radiusKm: radiusKm,
      excludeFoodAndDrink: excludeFoodAndDrink,
      excludeAccommodation: excludeAccommodation,
    );
    if (state.scope != targetScope || state.status != PoiSearchStatus.initial) {
      reset(scope: targetScope);
    }
  }

  Future<void> search({
    String? query,
    DeviceLocation? near,
    int? radiusKm,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    DateTime? visitDate,
  }) async {
    final generation = ++_operationGeneration;
    final parameters = _PoiSearchParameters(
      query: query?.trim(),
      near: near,
      radiusKm: near == null ? null : radiusKm,
      excludeFoodAndDrink: excludeFoodAndDrink,
      excludeAccommodation: excludeAccommodation,
      visitDate: visitDate,
    );
    final scope = PoiSearchScope.fromLocation(
      near: near,
      radiusKm: radiusKm,
      excludeFoodAndDrink: excludeFoodAndDrink,
      excludeAccommodation: excludeAccommodation,
    );
    _activeSearch = parameters;
    _isLoadingMore = false;
    _currentPage = 0;
    if (isClosed) return;
    emit(
      state.copyWith(
        status: PoiSearchStatus.searching,
        currentLocation: null,
        results: const [],
        totalCount: 0,
        isLoadingMore: false,
        scope: scope,
        message: null,
      ),
    );
    try {
      final results = await _search(parameters, page: 1);
      if (generation != _operationGeneration || isClosed) return;
      _currentPage = 1;
      emit(
        state.copyWith(
          status: PoiSearchStatus.ready,
          currentLocation: null,
          results: results.items,
          totalCount: results.totalCount,
          isLoadingMore: false,
          scope: scope,
          message: null,
        ),
      );
    } catch (_) {
      if (generation != _operationGeneration || isClosed) return;
      emit(
        state.copyWith(
          status: PoiSearchStatus.failure,
          currentLocation: null,
          results: const [],
          totalCount: 0,
          isLoadingMore: false,
          scope: scope,
          message: 'Hiện không thể tải danh sách địa điểm. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> loadMore() async {
    final parameters = _activeSearch;
    if (parameters == null || _isLoadingMore || isClosed) return;
    final current = state;
    if (current.status != PoiSearchStatus.ready ||
        current.results.length >= current.totalCount) {
      return;
    }

    final generation = _operationGeneration;
    _isLoadingMore = true;
    emit(state.copyWith(isLoadingMore: true));
    try {
      final nextPage = _currentPage + 1;
      final next = await _search(parameters, page: nextPage);
      if (generation != _operationGeneration || isClosed) return;
      final existingIds = current.results.map((poi) => poi.id).toSet();
      final merged = [
        ...current.results,
        ...next.items.where((poi) => existingIds.add(poi.id)),
      ];
      _currentPage = nextPage;
      emit(
        state.copyWith(
          status: PoiSearchStatus.ready,
          results: merged,
          totalCount: next.totalCount,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      if (generation == _operationGeneration && !isClosed) {
        emit(state.copyWith(isLoadingMore: false));
      }
    } finally {
      if (generation == _operationGeneration) _isLoadingMore = false;
    }
  }

  Future<void> loadFavorites({
    String? query,
    DeviceLocation? near,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    DateTime? visitDate,
  }) async {
    final generation = ++_favoritesGeneration;
    final parameters = _PoiSearchParameters(
      query: query?.trim(),
      near: near,
      excludeFoodAndDrink: excludeFoodAndDrink,
      excludeAccommodation: excludeAccommodation,
      visitDate: visitDate,
    );
    _activeFavorites = parameters;
    _isLoadingMoreFavorites = false;
    _favoritesPage = 0;
    if (isClosed) return;
    emit(
      state.copyWith(
        favoritesStatus: PoiSearchStatus.searching,
        favorites: const [],
        favoritesTotalCount: 0,
        hiddenFavoriteCount: 0,
        favoritesLoadingMore: false,
        favoritesMessage: null,
      ),
    );
    try {
      final result = await _searchFavorites(parameters, page: 1);
      if (generation != _favoritesGeneration || isClosed) return;
      _favoritesPage = 1;
      emit(
        state.copyWith(
          favoritesStatus: PoiSearchStatus.ready,
          favorites: result.items,
          favoritesTotalCount: result.totalCount,
          hiddenFavoriteCount: result.hiddenFavoriteCount ?? 0,
          favoritesLoadingMore: false,
          favoritesMessage: null,
        ),
      );
    } catch (_) {
      if (generation != _favoritesGeneration || isClosed) return;
      emit(
        state.copyWith(
          favoritesStatus: PoiSearchStatus.failure,
          favoritesLoadingMore: false,
          favoritesMessage:
              'Không thể tải danh sách điểm yêu thích. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> loadMoreFavorites() async {
    final parameters = _activeFavorites;
    if (parameters == null || _isLoadingMoreFavorites || isClosed) return;
    final current = state;
    if (current.favoritesStatus != PoiSearchStatus.ready ||
        current.favorites.length >= current.favoritesTotalCount) {
      return;
    }
    final generation = _favoritesGeneration;
    _isLoadingMoreFavorites = true;
    emit(state.copyWith(favoritesLoadingMore: true));
    try {
      final nextPage = _favoritesPage + 1;
      final next = await _searchFavorites(parameters, page: nextPage);
      if (generation != _favoritesGeneration || isClosed) return;
      final existingIds = current.favorites.map((poi) => poi.id).toSet();
      final merged = [
        ...current.favorites,
        ...next.items.where((poi) => existingIds.add(poi.id)),
      ];
      _favoritesPage = nextPage;
      emit(
        state.copyWith(
          favoritesStatus: PoiSearchStatus.ready,
          favorites: merged,
          favoritesTotalCount: next.totalCount,
          hiddenFavoriteCount:
              next.hiddenFavoriteCount ?? current.hiddenFavoriteCount,
          favoritesLoadingMore: false,
        ),
      );
    } catch (_) {
      if (generation == _favoritesGeneration && !isClosed) {
        emit(state.copyWith(favoritesLoadingMore: false));
      }
    } finally {
      if (generation == _favoritesGeneration) _isLoadingMoreFavorites = false;
    }
  }

  Future<SelectablePoiSearchResult> _searchFavorites(
    _PoiSearchParameters parameters, {
    required int page,
  }) => _repository.search(
    query: parameters.query,
    latitude: parameters.near?.latitude,
    longitude: parameters.near?.longitude,
    page: page,
    pageSize: _favoritesPageSize,
    excludeFoodAndDrink: parameters.excludeFoodAndDrink,
    excludeAccommodation: parameters.excludeAccommodation,
    favoritesOnly: true,
    visitDate: parameters.visitDate,
  );

  Future<SelectablePoiSearchResult> _search(
    _PoiSearchParameters parameters, {
    required int page,
  }) => _repository.search(
    query: parameters.query,
    latitude: parameters.near?.latitude,
    longitude: parameters.near?.longitude,
    radiusKm: parameters.radiusKm,
    page: page,
    excludeFoodAndDrink: parameters.excludeFoodAndDrink,
    excludeAccommodation: parameters.excludeAccommodation,
    visitDate: parameters.visitDate,
  );
}

final class _PoiSearchParameters {
  const _PoiSearchParameters({
    this.query,
    this.near,
    this.radiusKm,
    this.excludeFoodAndDrink = false,
    this.excludeAccommodation = false,
    this.visitDate,
  });

  final String? query;
  final DeviceLocation? near;
  final int? radiusKm;
  final bool excludeFoodAndDrink;
  final bool excludeAccommodation;

  /// The trip day the opening hours are for (DN-01); null is today.
  final DateTime? visitDate;
}
