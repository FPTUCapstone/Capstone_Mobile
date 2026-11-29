import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_retry_store.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';

final class ItineraryShareState {
  const ItineraryShareState({
    this.items = const [],
    this.selectedId,
    this.loading = false,
    this.sending = false,
    this.sent = false,
    this.hasMore = true,
    this.error,
  });
  final List<ItinerarySummary> items;
  final int? selectedId;
  final bool loading, sending, sent, hasMore;
  final String? error;

  ItineraryShareState copyWith({
    List<ItinerarySummary>? items,
    int? selectedId,
    bool? loading,
    bool? sending,
    bool? sent,
    bool? hasMore,
    String? error,
    bool clearSelection = false,
  }) => ItineraryShareState(
    items: items ?? this.items,
    selectedId: clearSelection ? null : selectedId ?? this.selectedId,
    loading: loading ?? this.loading,
    sending: sending ?? this.sending,
    sent: sent ?? this.sent,
    hasMore: hasMore ?? this.hasMore,
    error: error,
  );
}

/// Route UI state; unresolved operations belong to the session retry store.
final class ItineraryShareCubit extends Cubit<ItineraryShareState> {
  ItineraryShareCubit(
    this._shares,
    this._list, {
    required this.canShare,
    required this.userId,
    required ItineraryShareRetryStore retryStore,
  }) : _retries = retryStore,
       super(const ItineraryShareState()) {
    _sessionGeneration = _retries.bindUser(userId);
  }

  final ItineraryShareRepository _shares;
  final ItineraryListRepository _list;
  final bool Function(ChatThreadRef conversation) canShare;
  final int userId;
  final ItineraryShareRetryStore _retries;
  late final int _sessionGeneration;
  bool get _currentSession => _retries.isCurrent(userId, _sessionGeneration);
  ChatThreadRef? _conversation;
  int _page = 1;
  int _epoch = 0;

  Future<void> open(ChatThreadRef conversation) async {
    if (isClosed || state.sending || !_currentSession) return;
    if (_conversation != conversation || state.sent) {
      _epoch++;
      _conversation = conversation;
      _page = 1;
      final pending = _retries.pendingFor(userId, conversation);
      emit(
        ItineraryShareState(
          items: List.unmodifiable(pending),
          selectedId: pending.isEmpty ? null : pending.last.itineraryId,
        ),
      );
    }
    await refresh();
  }

  Future<void> refresh() async {
    final conversation = _conversation;
    if (isClosed || state.sending || !_currentSession || conversation == null) {
      return;
    }
    _epoch++;
    _page = 1;
    emit(
      state.copyWith(
        items: _retries.pendingFor(userId, conversation),
        loading: false,
        hasMore: true,
      ),
    );
    await loadMore();
  }

  Future<void> loadMore() async {
    if (isClosed ||
        !_currentSession ||
        state.loading ||
        state.sending ||
        !state.hasMore) {
      return;
    }
    final epoch = _epoch;
    emit(state.copyWith(loading: true));
    try {
      final page = await _list.listMine(page: _page);
      if (isClosed || !_currentSession || epoch != _epoch) return;
      // The list also includes group-accessible itineraries. Only owners appear.
      final items = {for (final item in state.items) item.itineraryId: item};
      for (final item in page.items.where((item) => item.canManage)) {
        items[item.itineraryId] = item;
      }
      if (isClosed || !_currentSession || epoch != _epoch) return;
      _page++;
      emit(
        state.copyWith(
          items: List.unmodifiable(items.values),
          loading: false,
          hasMore:
              page.items.isNotEmpty &&
              page.page * page.pageSize < page.totalCount,
          clearSelection:
              state.selectedId != null && !items.containsKey(state.selectedId),
        ),
      );
    } catch (error) {
      if (!isClosed && _currentSession && epoch == _epoch) {
        emit(state.copyWith(loading: false, error: _message(error)));
      }
    }
  }

  void select(int id) {
    if (state.sending ||
        state.sent ||
        state.selectedId == id ||
        !state.items.any((item) => item.itineraryId == id)) {
      return;
    }
    emit(state.copyWith(selectedId: id));
  }

  Future<void> share() async {
    final conversation = _conversation;
    final id = state.selectedId;
    if (isClosed ||
        !_currentSession ||
        conversation == null ||
        id == null ||
        state.sending ||
        state.sent ||
        !state.items.any((item) => item.itineraryId == id)) {
      return;
    }
    if (!canShare(conversation)) {
      emit(state.copyWith(error: 'Bạn không thể gửi vào cuộc trò chuyện này.'));
      return;
    }
    final epoch = _epoch;
    final item = state.items.firstWhere((item) => item.itineraryId == id);
    final requestId = _retries.begin(userId, conversation, item);
    emit(state.copyWith(sending: true));
    try {
      // POST authorizes ownership and replays unresolved requests even when the
      // original itinerary has changed or been deleted after the first request.
      await _shares.share(
        itineraryId: id,
        conversation: conversation,
        clientRequestId: requestId,
      );
      _retries.complete(userId, conversation, id, requestId);
      if (!isClosed && _currentSession && epoch == _epoch) {
        emit(state.copyWith(sending: false, sent: true));
      }
    } catch (error) {
      if (!isClosed && _currentSession && epoch == _epoch) {
        emit(state.copyWith(sending: false, error: _message(error)));
      }
    }
  }

  void clearPendingRequests() {
    _epoch++;
    if (_currentSession) _retries.clear();
    _conversation = null;
    _page = 1;
    if (!isClosed) emit(const ItineraryShareState());
  }

  @override
  Future<void> close() {
    _epoch++;
    return super.close();
  }

  static String _message(Object error) => error is Failure
      ? error.message
      : 'Không thể chia sẻ lịch trình. Vui lòng thử lại.';
}
