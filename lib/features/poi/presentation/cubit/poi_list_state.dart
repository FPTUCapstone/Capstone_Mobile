import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_category_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';

enum PoiListStatus { initial, loading, success, failure }

final class PoiListState extends Equatable {
  const PoiListState({
    this.status = PoiListStatus.initial,
    this.items = const [],
    this.query = const PoiQuery(),
    this.page = 0,
    this.totalCount = 0,
    this.totalPages = 0,
    this.isLoadingMore = false,
    this.isMapView = false,
    this.isLocating = false,
    this.isTraveler = false,
    this.feed = PoiFeed.popular,
    this.hasPreferences = false,
    this.personalizedCount = 0,
    this.cities = const [],
    this.categories = const [],
    this.favoriteIds = const {},
    this.pendingFavoriteIds = const {},
    this.failure,
    this.validationFailure,
    this.locationMessage,
    this.favoriteErrorMessage,
    this.selectedPoiId,
  });

  static const _unset = Object();

  final PoiListStatus status;
  final List<PoiSummary> items;
  final PoiQuery query;
  final int page;
  final int totalCount;
  final int totalPages;
  final bool isLoadingMore;
  final bool isMapView;
  final bool isLocating;
  final bool isTraveler;
  final PoiFeed feed;
  final bool hasPreferences;
  final int personalizedCount;
  final List<PoiCityOption> cities;
  final List<PoiCategoryOption> categories;
  final Set<int> favoriteIds;
  final Set<int> pendingFavoriteIds;
  final Failure? failure;
  final ValidationFailure? validationFailure;
  final String? locationMessage;
  final String? favoriteErrorMessage;
  final int? selectedPoiId;

  bool get canLoadMore => page < totalPages;

  PoiSort get defaultSort => isTraveler ? PoiSort.popular : PoiSort.name;

  bool get hasCustomSort {
    if (feed == PoiFeed.nearby && query.sort == PoiSort.distance) {
      return false;
    }
    return query.sort != defaultSort;
  }

  /// Count of secondary filters controlled inside the unified Filter Bottom Sheet.
  int get filterSheetCount {
    var count = 0;
    if (query.openNow) count++;
    if (query.categoryId != null) count++;
    if (query.maxDistanceKm != null) count++;
    if (hasCustomSort) count++;
    return count;
  }

  bool get hasActiveFilters =>
      (query.search?.trim().isNotEmpty ?? false) ||
      (query.city?.trim().isNotEmpty ?? false) ||
      filterSheetCount > 0 ||
      (isTraveler && feed == PoiFeed.favorites);

  int get activeFilterCount {
    var count = filterSheetCount;
    if (query.search?.trim().isNotEmpty ?? false) count++;
    if (query.city?.trim().isNotEmpty ?? false) count++;
    return count;
  }

  PoiSummary? get selectedPoi {
    for (final item in items) {
      if (item.id == selectedPoiId) return item;
    }
    return items.isEmpty ? null : items.first;
  }

  PoiListState copyWith({
    PoiListStatus? status,
    List<PoiSummary>? items,
    PoiQuery? query,
    int? page,
    int? totalCount,
    int? totalPages,
    bool? isLoadingMore,
    bool? isMapView,
    bool? isLocating,
    bool? isTraveler,
    PoiFeed? feed,
    bool? hasPreferences,
    int? personalizedCount,
    List<PoiCityOption>? cities,
    List<PoiCategoryOption>? categories,
    Set<int>? favoriteIds,
    Set<int>? pendingFavoriteIds,
    Object? failure = _unset,
    Object? validationFailure = _unset,
    Object? locationMessage = _unset,
    Object? favoriteErrorMessage = _unset,
    Object? selectedPoiId = _unset,
  }) {
    return PoiListState(
      status: status ?? this.status,
      items: items ?? this.items,
      query: query ?? this.query,
      page: page ?? this.page,
      totalCount: totalCount ?? this.totalCount,
      totalPages: totalPages ?? this.totalPages,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isMapView: isMapView ?? this.isMapView,
      isLocating: isLocating ?? this.isLocating,
      isTraveler: isTraveler ?? this.isTraveler,
      feed: feed ?? this.feed,
      hasPreferences: hasPreferences ?? this.hasPreferences,
      personalizedCount: personalizedCount ?? this.personalizedCount,
      cities: cities ?? this.cities,
      categories: categories ?? this.categories,
      favoriteIds: favoriteIds ?? this.favoriteIds,
      pendingFavoriteIds: pendingFavoriteIds ?? this.pendingFavoriteIds,
      failure: identical(failure, _unset) ? this.failure : failure as Failure?,
      validationFailure: identical(validationFailure, _unset)
          ? this.validationFailure
          : validationFailure as ValidationFailure?,
      locationMessage: identical(locationMessage, _unset)
          ? this.locationMessage
          : locationMessage as String?,
      favoriteErrorMessage: identical(favoriteErrorMessage, _unset)
          ? this.favoriteErrorMessage
          : favoriteErrorMessage as String?,
      selectedPoiId: identical(selectedPoiId, _unset)
          ? this.selectedPoiId
          : selectedPoiId as int?,
    );
  }

  @override
  List<Object?> get props => [
    status,
    items,
    query,
    page,
    totalCount,
    totalPages,
    isLoadingMore,
    isMapView,
    isLocating,
    isTraveler,
    feed,
    hasPreferences,
    personalizedCount,
    cities,
    categories,
    favoriteIds,
    pendingFavoriteIds,
    failure,
    validationFailure,
    locationMessage,
    favoriteErrorMessage,
    selectedPoiId,
  ];
}
