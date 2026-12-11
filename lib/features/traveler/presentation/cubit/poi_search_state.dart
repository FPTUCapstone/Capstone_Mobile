import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';

enum PoiSearchStatus { initial, locating, searching, ready, failure }

final class PoiSearchScope extends Equatable {
  const PoiSearchScope({
    this.latitude,
    this.longitude,
    this.radiusKm,
    this.excludeFoodAndDrink = false,
    this.excludeAccommodation = false,
  });

  factory PoiSearchScope.fromLocation({
    DeviceLocation? near,
    int? radiusKm,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
  }) => PoiSearchScope(
    latitude: near?.latitude,
    longitude: near?.longitude,
    radiusKm: near == null ? null : radiusKm ?? maxSearchRadiusKm,
    excludeFoodAndDrink: excludeFoodAndDrink,
    excludeAccommodation: excludeAccommodation,
  );

  final double? latitude;
  final double? longitude;
  final int? radiusKm;
  final bool excludeFoodAndDrink;
  final bool excludeAccommodation;

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    radiusKm,
    excludeFoodAndDrink,
    excludeAccommodation,
  ];
}

final class PoiSearchState extends Equatable {
  const PoiSearchState._({
    required this.status,
    this.currentLocation,
    this.results = const [],
    this.totalCount = 0,
    this.isLoadingMore = false,
    this.scope,
    this.message,
    this.favoritesStatus = PoiSearchStatus.initial,
    this.favorites = const [],
    this.favoritesTotalCount = 0,
    this.hiddenFavoriteCount = 0,
    this.favoritesLoadingMore = false,
    this.favoritesMessage,
  });

  const PoiSearchState.initial({PoiSearchScope? scope})
    : this._(status: PoiSearchStatus.initial, scope: scope);
  const PoiSearchState.locating() : this._(status: PoiSearchStatus.locating);
  const PoiSearchState.searching({PoiSearchScope? scope})
    : this._(status: PoiSearchStatus.searching, scope: scope);
  const PoiSearchState.locationReady(DeviceLocation location)
    : this._(status: PoiSearchStatus.ready, currentLocation: location);
  const PoiSearchState.resultsReady(
    List<SelectablePoi> results, {
    required int totalCount,
    PoiSearchScope? scope,
    bool isLoadingMore = false,
  }) : this._(
         status: PoiSearchStatus.ready,
         results: results,
         totalCount: totalCount,
         isLoadingMore: isLoadingMore,
         scope: scope,
       );
  const PoiSearchState.failure(String message, {PoiSearchScope? scope})
    : this._(status: PoiSearchStatus.failure, message: message, scope: scope);

  static const _unset = Object();

  final PoiSearchStatus status;
  final DeviceLocation? currentLocation;
  final List<SelectablePoi> results;
  final int totalCount;
  final bool isLoadingMore;
  final PoiSearchScope? scope;
  final String? message;

  final PoiSearchStatus favoritesStatus;
  final List<SelectablePoi> favorites;
  final int favoritesTotalCount;
  final int hiddenFavoriteCount;
  final bool favoritesLoadingMore;
  final String? favoritesMessage;

  PoiSearchState copyWith({
    PoiSearchStatus? status,
    Object? currentLocation = _unset,
    List<SelectablePoi>? results,
    int? totalCount,
    bool? isLoadingMore,
    Object? scope = _unset,
    Object? message = _unset,
    PoiSearchStatus? favoritesStatus,
    List<SelectablePoi>? favorites,
    int? favoritesTotalCount,
    int? hiddenFavoriteCount,
    bool? favoritesLoadingMore,
    Object? favoritesMessage = _unset,
  }) => PoiSearchState._(
    status: status ?? this.status,
    currentLocation: identical(currentLocation, _unset)
        ? this.currentLocation
        : currentLocation as DeviceLocation?,
    results: results ?? this.results,
    totalCount: totalCount ?? this.totalCount,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    scope: identical(scope, _unset) ? this.scope : scope as PoiSearchScope?,
    message: identical(message, _unset) ? this.message : message as String?,
    favoritesStatus: favoritesStatus ?? this.favoritesStatus,
    favorites: favorites ?? this.favorites,
    favoritesTotalCount: favoritesTotalCount ?? this.favoritesTotalCount,
    hiddenFavoriteCount: hiddenFavoriteCount ?? this.hiddenFavoriteCount,
    favoritesLoadingMore: favoritesLoadingMore ?? this.favoritesLoadingMore,
    favoritesMessage: identical(favoritesMessage, _unset)
        ? this.favoritesMessage
        : favoritesMessage as String?,
  );

  @override
  List<Object?> get props => [
    status,
    currentLocation,
    results,
    totalCount,
    isLoadingMore,
    scope,
    message,
    favoritesStatus,
    favorites,
    favoritesTotalCount,
    hiddenFavoriteCount,
    favoritesLoadingMore,
    favoritesMessage,
  ];
}
