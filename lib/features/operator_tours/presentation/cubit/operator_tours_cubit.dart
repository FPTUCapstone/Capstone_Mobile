import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/tour_package_use_cases.dart';

enum OperatorToursStatus { loading, ready, failure }

final class OperatorToursState extends Equatable {
  const OperatorToursState({
    this.status = OperatorToursStatus.loading,
    this.items = const [],
    this.filter,
    this.page = 0,
    this.totalCount = 0,
    this.loadingMore = false,
    this.reachedEnd = false,
    this.failure,
  });
  final OperatorToursStatus status;
  final List<TourPackageSummary> items;

  /// Null shows every status.
  final TourPackageStatus? filter;
  final int page;
  final int totalCount;
  final bool loadingMore;
  final bool reachedEnd;
  final Failure? failure;

  bool get hasMore => !reachedEnd && items.length < totalCount;

  @override
  List<Object?> get props => [
    status,
    items,
    filter,
    page,
    totalCount,
    loadingMore,
    reachedEnd,
    failure,
  ];
}

/// The operator's own tour packages, filtered by status on the server and paged.
final class OperatorToursCubit extends Cubit<OperatorToursState> {
  OperatorToursCubit({required ListTourPackagesUseCase listTours})
    : _listTours = listTours,
      super(const OperatorToursState());
  final ListTourPackagesUseCase _listTours;
  int _requestEpoch = 0;

  Future<void> load({TourPackageStatus? filter}) async {
    final epoch = ++_requestEpoch;
    emit(OperatorToursState(filter: filter));
    try {
      final result = await _listTours(status: filter?.apiName, page: 1);
      if (isClosed || epoch != _requestEpoch) return;
      emit(
        OperatorToursState(
          status: OperatorToursStatus.ready,
          items: result.items,
          filter: filter,
          page: result.page,
          totalCount: result.totalCount,
          reachedEnd:
              result.items.isEmpty || result.items.length >= result.totalCount,
        ),
      );
    } on Failure catch (failure) {
      if (!isClosed && epoch == _requestEpoch) {
        emit(
          OperatorToursState(
            status: OperatorToursStatus.failure,
            filter: filter,
            failure: failure,
          ),
        );
      }
    }
  }

  Future<void> refresh() => load(filter: state.filter);

  Future<void> loadMore() async {
    if (state.loadingMore ||
        !state.hasMore ||
        state.status != OperatorToursStatus.ready) {
      return;
    }
    final epoch = _requestEpoch;
    final filter = state.filter;
    final nextPage = state.page + 1;
    emit(
      OperatorToursState(
        status: state.status,
        items: state.items,
        filter: filter,
        page: state.page,
        totalCount: state.totalCount,
        loadingMore: true,
        reachedEnd: state.reachedEnd,
      ),
    );
    try {
      final result = await _listTours(status: filter?.apiName, page: nextPage);
      if (isClosed || epoch != _requestEpoch || state.filter != filter) return;
      final seen = {for (final item in state.items) item.id};
      final appended = [
        for (final item in result.items)
          if (seen.add(item.id)) item,
      ];
      final merged = [...state.items, ...appended];
      emit(
        OperatorToursState(
          status: OperatorToursStatus.ready,
          items: merged,
          filter: filter,
          page: result.page,
          totalCount: result.totalCount,
          reachedEnd:
              result.items.isEmpty ||
              appended.isEmpty ||
              merged.length >= result.totalCount,
        ),
      );
    } on Failure catch (failure) {
      if (!isClosed && epoch == _requestEpoch && state.filter == filter) {
        emit(
          OperatorToursState(
            status: OperatorToursStatus.ready,
            items: state.items,
            filter: filter,
            page: state.page,
            totalCount: state.totalCount,
            reachedEnd: state.reachedEnd,
            failure: failure,
          ),
        );
      }
    }
  }
}
