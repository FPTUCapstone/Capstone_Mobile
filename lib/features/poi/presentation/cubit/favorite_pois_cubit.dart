import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/list_favorite_pois_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/set_poi_favorite_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/favorite_pois_state.dart';

/// The signed-in traveler's favorite places, page by page.
final class FavoritePoisCubit extends Cubit<FavoritePoisState> {
  FavoritePoisCubit({
    required ListFavoritePoisUseCase listFavorites,
    required SetPoiFavoriteUseCase setFavorite,
  }) : _listFavorites = listFavorites,
       _setFavorite = setFavorite,
       super(const FavoritePoisState());

  static const pageSize = 20;

  final ListFavoritePoisUseCase _listFavorites;
  final SetPoiFavoriteUseCase _setFavorite;

  /// Bumped by every reload so an older answer never overwrites a newer one.
  int _epoch = 0;

  Future<void> load() async {
    if (isClosed) return;
    final epoch = ++_epoch;
    final hasData = state.items.isNotEmpty;
    emit(
      state.copyWith(
        status: hasData
            ? FavoritePoisStatus.success
            : FavoritePoisStatus.loading,
        isLoadingMore: false,
        failure: null,
      ),
    );
    try {
      final result = await _listFavorites(page: 1, pageSize: pageSize);
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: FavoritePoisStatus.success,
          items: result.items,
          page: result.page,
          totalCount: result.totalCount,
          totalPages: result.totalPages,
          failure: null,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || epoch != _epoch) return;
      emit(
        state.copyWith(
          status: hasData
              ? FavoritePoisStatus.success
              : FavoritePoisStatus.failure,
          failure: failure,
        ),
      );
    }
  }

  Future<void> loadNextPage() async {
    if (isClosed ||
        state.status != FavoritePoisStatus.success ||
        state.isLoadingMore ||
        !state.canLoadMore) {
      return;
    }
    final epoch = _epoch;
    emit(state.copyWith(isLoadingMore: true, failure: null));
    try {
      final result = await _listFavorites(
        page: state.page + 1,
        pageSize: pageSize,
      );
      if (isClosed || epoch != _epoch) return;
      final byId = {for (final item in state.items) item.id: item};
      for (final item in result.items) {
        byId[item.id] = item;
      }
      emit(
        state.copyWith(
          items: byId.values.toList(growable: false),
          page: result.page,
          totalCount: result.totalCount,
          totalPages: result.totalPages,
          isLoadingMore: false,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || epoch != _epoch) return;
      emit(state.copyWith(isLoadingMore: false, failure: failure));
    }
  }

  /// Turns the heart off; the place leaves the list once the API confirms.
  Future<void> remove(int poiId) async {
    if (isClosed || state.removingIds.contains(poiId)) return;
    emit(
      state.copyWith(
        removingIds: {...state.removingIds, poiId},
        actionMessage: null,
      ),
    );
    try {
      await _setFavorite(poiId, isFavorite: false);
      if (isClosed) return;
      final kept = state.items.where((poi) => poi.id != poiId).toList();
      emit(
        state.copyWith(
          items: kept,
          totalCount: kept.length < state.items.length
              ? state.totalCount - 1
              : state.totalCount,
          removingIds: {...state.removingIds}..remove(poiId),
        ),
      );
    } on Failure {
      if (isClosed) return;
      final name = state.items
          .where((poi) => poi.id == poiId)
          .map((poi) => poi.name)
          .firstOrNull;
      emit(
        state.copyWith(
          removingIds: {...state.removingIds}..remove(poiId),
          actionMessage: name == null
              ? 'Chưa gỡ được địa điểm khỏi danh sách yêu thích. Vui lòng thử lại.'
              : 'Chưa gỡ được "$name" khỏi danh sách yêu thích. Vui lòng thử lại.',
        ),
      );
    }
  }

  void dismissActionMessage() {
    if (isClosed) return;
    emit(state.copyWith(actionMessage: null));
  }
}
