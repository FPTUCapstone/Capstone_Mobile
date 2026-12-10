import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_favorite_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/list_favorite_pois_use_case.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/set_poi_favorite_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/favorite_pois_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/favorite_pois_state.dart';

void main() {
  FavoritePoisCubit build(FakeFavoriteListRepository repository) {
    final cubit = FavoritePoisCubit(
      listFavorites: ListFavoritePoisUseCase(repository),
      setFavorite: SetPoiFavoriteUseCase(repository),
    );
    addTearDown(cubit.close);
    return cubit;
  }

  test('load shows the first page', () async {
    final repository = FakeFavoriteListRepository(total: 3);
    final cubit = build(repository);

    await cubit.load();

    expect(cubit.state.status, FavoritePoisStatus.success);
    expect(cubit.state.items.map((poi) => poi.id), [1, 2, 3]);
    expect(cubit.state.totalCount, 3);
    expect(cubit.state.canLoadMore, isFalse);
    expect(repository.calls, ['list:1:${FavoritePoisCubit.pageSize}']);
  });

  test('a failed first load is a failure the page can retry', () async {
    final cubit = build(
      FakeFavoriteListRepository(listFailure: const NetworkFailure()),
    );

    await cubit.load();

    expect(cubit.state.status, FavoritePoisStatus.failure);
    expect(cubit.state.failure, const NetworkFailure());
  });

  test('the next page is appended without duplicates', () async {
    final repository = FakeFavoriteListRepository(
      total: FavoritePoisCubit.pageSize + 2,
    );
    final cubit = build(repository);
    await cubit.load();
    expect(cubit.state.canLoadMore, isTrue);

    await cubit.loadNextPage();

    expect(cubit.state.items, hasLength(FavoritePoisCubit.pageSize + 2));
    expect(cubit.state.canLoadMore, isFalse);
    expect(repository.calls.last, 'list:2:${FavoritePoisCubit.pageSize}');
  });

  test('removing takes the place out once the API confirms', () async {
    final repository = FakeFavoriteListRepository(total: 2)
      ..pendingSave = Completer<void>();
    final cubit = build(repository);
    await cubit.load();

    final removing = cubit.remove(1);
    expect(cubit.state.removingIds, {1});
    expect(cubit.state.items.map((poi) => poi.id), [1, 2]);
    repository.pendingSave!.complete();
    await removing;

    expect(cubit.state.items.map((poi) => poi.id), [2]);
    expect(cubit.state.totalCount, 1);
    expect(cubit.state.removingIds, isEmpty);
    expect(repository.calls.last, 'set:1:false');
  });

  test('a failed removal keeps the place and says so', () async {
    final repository = FakeFavoriteListRepository(total: 2)
      ..saveFailure = const NetworkFailure();
    final cubit = build(repository);
    await cubit.load();

    await cubit.remove(1);

    expect(cubit.state.items.map((poi) => poi.id), [1, 2]);
    expect(cubit.state.removingIds, isEmpty);
    expect(cubit.state.actionMessage, contains('Địa điểm 1'));
  });

  test('a second tap while removing is ignored', () async {
    final repository = FakeFavoriteListRepository(total: 1)
      ..pendingSave = Completer<void>();
    final cubit = build(repository);
    await cubit.load();

    final first = cubit.remove(1);
    await cubit.remove(1);
    repository.pendingSave!.complete();
    await first;

    expect(repository.calls.where((call) => call.startsWith('set:')), [
      'set:1:false',
    ]);
  });
}

PoiSummary favoritePoi(int id) => PoiSummary(
  id: id,
  name: 'Địa điểm $id',
  categoryId: 3,
  categoryName: 'Bảo tàng',
  latitude: 16.06,
  longitude: 108.22,
  indoorOutdoor: 'Indoor',
  averageVisitDurationMinutes: 60,
  hasShelter: true,
  reviewCount: 10,
  isOpenNow: true,
);

/// Pages over `total` favorites with ids 1..total; shared with the page test.
final class FakeFavoriteListRepository implements PoiFavoriteRepository {
  FakeFavoriteListRepository({this.total = 0, this.listFailure});

  int total;
  final Failure? listFailure;
  Failure? saveFailure;
  Completer<void>? pendingSave;
  final removed = <int>{};
  final calls = <String>[];

  @override
  Future<PagedPoiResult> listFavorites({
    required int page,
    required int pageSize,
  }) async {
    calls.add('list:$page:$pageSize');
    if (listFailure case final failure?) throw failure;
    final ids = [
      for (var id = 1; id <= total; id++)
        if (!removed.contains(id)) id,
    ];
    final start = (page - 1) * pageSize;
    final items = ids.skip(start).take(pageSize).map(favoritePoi).toList();
    return PagedPoiResult(
      page: page,
      pageSize: pageSize,
      totalCount: ids.length,
      totalPages: (ids.length / pageSize).ceil(),
      items: items,
    );
  }

  @override
  Future<bool> isFavorite(int poiId) async => !removed.contains(poiId);

  @override
  Future<bool> setFavorite(int poiId, {required bool isFavorite}) async {
    calls.add('set:$poiId:$isFavorite');
    await pendingSave?.future;
    if (saveFailure case final failure?) throw failure;
    if (!isFavorite) removed.add(poiId);
    return isFavorite;
  }
}
