import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/operator_tours/data/models/tour_package_parsers.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/repositories/operator_tour_repository.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/tour_package_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/operator_tours_cubit.dart';

import '../../operator_tours_fakes.dart';

final class _ControlledTourListRepository implements OperatorTourRepository {
  _ControlledTourListRepository(this._handler);
  final Future<TourPackagePage> Function(String? status, int page, int pageSize)
  _handler;

  @override
  Future<TourPackagePage> listTours({
    String? status,
    int page = 1,
    int pageSize = 20,
  }) => _handler(status, page, pageSize);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TourPackageSummary _tour(int id, TourPackageStatus status, {String? title}) =>
    TourPackageSummary(
      id: id,
      title: title ?? 'Tour $id',
      status: status,
      basePrice: 1000,
      durationDays: 1,
      destination: 'Da Nang',
    );

void main() {
  test('loads the first page and exposes whether more exist', () async {
    final repository = FakeOperatorTourRepository()
      ..allTours = [
        for (var id = 1; id <= 25; id++) _tour(id, TourPackageStatus.draft),
      ];
    final cubit = OperatorToursCubit(
      listTours: ListTourPackagesUseCase(repository),
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.status, OperatorToursStatus.ready);
    expect(cubit.state.items, hasLength(20));
    expect(cubit.state.totalCount, 25);
    expect(cubit.state.hasMore, isTrue);
  });

  test('load more appends the next page without duplicating items', () async {
    final repository = FakeOperatorTourRepository()
      ..allTours = [
        for (var id = 1; id <= 25; id++) _tour(id, TourPackageStatus.draft),
      ];
    final cubit = OperatorToursCubit(
      listTours: ListTourPackagesUseCase(repository),
    );
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.loadMore();

    expect(cubit.state.items.map((tour) => tour.id), [
      for (var id = 1; id <= 25; id++) id,
    ]);
    expect(cubit.state.hasMore, isFalse);
    expect(repository.listCalls.last, (status: null, page: 2));
  });

  test(
    'filtering asks the server for that status and restarts at page one',
    () async {
      final repository = FakeOperatorTourRepository()
        ..allTours = [
          _tour(1, TourPackageStatus.draft),
          _tour(2, TourPackageStatus.rejected),
          _tour(3, TourPackageStatus.rejected),
        ];
      final cubit = OperatorToursCubit(
        listTours: ListTourPackagesUseCase(repository),
      );
      addTearDown(cubit.close);

      await cubit.load(filter: TourPackageStatus.rejected);

      expect(repository.listCalls.single, (status: 'Rejected', page: 1));
      expect(cubit.state.items.map((tour) => tour.id), [2, 3]);
      expect(cubit.state.filter, TourPackageStatus.rejected);
    },
  );

  test('a failed load is a retryable failure, not an empty list', () async {
    final repository = FakeOperatorTourRepository()
      ..allTours = [_tour(1, TourPackageStatus.draft, title: 'FAIL')];
    final cubit = OperatorToursCubit(
      listTours: ListTourPackagesUseCase(repository),
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.status, OperatorToursStatus.failure);
    expect(cubit.state.failure, isNotNull);
    expect(cubit.state.items, isEmpty);
  });

  test('only Draft and Rejected packages are editable', () {
    expect(TourPackageStatus.values.where((status) => status.isEditable), [
      TourPackageStatus.draft,
      TourPackageStatus.rejected,
    ]);
  });

  test(
    'loadMore deduplicates overlapping IDs and stops when server returns empty page',
    () async {
      final repository = _ControlledTourListRepository((status, page, _) async {
        if (page == 1) {
          return TourPackagePage(
            items: [
              _tour(1, TourPackageStatus.draft),
              _tour(2, TourPackageStatus.draft),
            ],
            page: 1,
            totalCount: 5,
          );
        }
        if (page == 2) {
          return TourPackagePage(
            items: [
              _tour(2, TourPackageStatus.draft),
              _tour(3, TourPackageStatus.draft),
            ],
            page: 2,
            totalCount: 5,
          );
        }
        return const TourPackagePage(items: [], page: 3, totalCount: 5);
      });
      final cubit = OperatorToursCubit(
        listTours: ListTourPackagesUseCase(repository),
      );
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.loadMore();
      expect(cubit.state.items.map((t) => t.id), [1, 2, 3]);
      expect(cubit.state.hasMore, isTrue);

      await cubit.loadMore();
      expect(cubit.state.items.map((t) => t.id), [1, 2, 3]);
      expect(cubit.state.hasMore, isFalse);
    },
  );

  test(
    'drops stale load responses when a newer load supersedes them',
    () async {
      final firstCompleter = Completer<TourPackagePage>();
      final secondCompleter = Completer<TourPackagePage>();
      var calls = 0;
      final repository = _ControlledTourListRepository((status, page, _) {
        calls++;
        return calls == 1 ? firstCompleter.future : secondCompleter.future;
      });
      final cubit = OperatorToursCubit(
        listTours: ListTourPackagesUseCase(repository),
      );
      addTearDown(cubit.close);

      final firstLoad = cubit.load(filter: TourPackageStatus.draft);
      final secondLoad = cubit.load(filter: TourPackageStatus.published);

      secondCompleter.complete(
        TourPackagePage(
          items: [_tour(99, TourPackageStatus.published)],
          page: 1,
          totalCount: 1,
        ),
      );
      await secondLoad;

      firstCompleter.complete(
        TourPackagePage(
          items: [_tour(1, TourPackageStatus.draft)],
          page: 1,
          totalCount: 1,
        ),
      );
      await firstLoad;

      expect(cubit.state.filter, TourPackageStatus.published);
      expect(cubit.state.items.map((t) => t.id), [99]);
    },
  );

  test(
    'parseTourPackagePage safely ignores additive totalPages and statusCounts fields',
    () {
      final parsed = parseTourPackagePage({
        'items': [
          {
            'id': 10,
            'title': 'Da Nang Sunset',
            'status': 'Published',
            'basePrice': 500000,
            'durationDays': 1,
            'versionNo': 1,
            'updatedAtUtc': '2026-12-20T00:00:00Z',
            'destination': 'Da Nang',
          },
        ],
        'page': 1,
        'pageSize': 20,
        'totalCount': 1,
        'totalPages': 1,
        'statusCounts': {
          'all': 5,
          'draft': 1,
          'pending': 1,
          'approved': 1,
          'published': 1,
          'inactive': 1,
          'rejected': 0,
        },
      });
      expect(parsed.page, 1);
      expect(parsed.totalCount, 1);
      expect(parsed.items.single.id, 10);
    },
  );
}
