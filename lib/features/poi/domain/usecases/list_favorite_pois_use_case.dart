import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_favorite_repository.dart';

final class ListFavoritePoisUseCase {
  const ListFavoritePoisUseCase(this._repository);
  final PoiFavoriteRepository _repository;

  Future<PagedPoiResult> call({required int page, required int pageSize}) =>
      _repository.listFavorites(page: page, pageSize: pageSize);
}
