import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_summary.dart';

enum FavoritePoisStatus { initial, loading, success, failure }

final class FavoritePoisState extends Equatable {
  const FavoritePoisState({
    this.status = FavoritePoisStatus.initial,
    this.items = const [],
    this.page = 0,
    this.totalCount = 0,
    this.totalPages = 0,
    this.isLoadingMore = false,
    this.removingIds = const {},
    this.failure,
    this.actionMessage,
  });

  static const _unset = Object();

  final FavoritePoisStatus status;
  final List<PoiSummary> items;
  final int page;
  final int totalCount;
  final int totalPages;
  final bool isLoadingMore;

  /// Places whose "Bỏ yêu thích" call is still running.
  final Set<int> removingIds;
  final Failure? failure;

  /// A one-off message about a failed removal.
  final String? actionMessage;

  bool get canLoadMore => page < totalPages;

  FavoritePoisState copyWith({
    FavoritePoisStatus? status,
    List<PoiSummary>? items,
    int? page,
    int? totalCount,
    int? totalPages,
    bool? isLoadingMore,
    Set<int>? removingIds,
    Object? failure = _unset,
    Object? actionMessage = _unset,
  }) {
    return FavoritePoisState(
      status: status ?? this.status,
      items: items ?? this.items,
      page: page ?? this.page,
      totalCount: totalCount ?? this.totalCount,
      totalPages: totalPages ?? this.totalPages,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      removingIds: removingIds ?? this.removingIds,
      failure: identical(failure, _unset) ? this.failure : failure as Failure?,
      actionMessage: identical(actionMessage, _unset)
          ? this.actionMessage
          : actionMessage as String?,
    );
  }

  @override
  List<Object?> get props => [
    status,
    items,
    page,
    totalCount,
    totalPages,
    isLoadingMore,
    removingIds,
    failure,
    actionMessage,
  ];
}
