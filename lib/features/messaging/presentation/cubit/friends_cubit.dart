import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/domain/usecases/friendship_use_cases.dart';

final class FriendsState {
  FriendsState({
    List<Friendship> friendships = const [],
    List<ChatUser> results = const [],
    this.loading = false,
    this.loaded = false,
    this.searching = false,
    this.busyUserId,
    this.error,
    this.searchError,
    this.actionError,
    this.query = '',
    this.needsSignIn = false,
  }) : friendships = List.unmodifiable(friendships),
       results = List.unmodifiable(results);
  final List<Friendship> friendships;
  final List<ChatUser> results;
  final bool loading, loaded, searching, needsSignIn;
  final int? busyUserId;
  final String? error, searchError, actionError;
  final String query;

  FriendsState copyWith({
    List<Friendship>? friendships,
    List<ChatUser>? results,
    bool? loading,
    bool? loaded,
    bool? searching,
    bool? needsSignIn,
    String? query,
    int? busyUserId,
    bool clearBusy = false,
    String? error,
    bool clearError = false,
    String? searchError,
    bool clearSearchError = false,
    String? actionError,
    bool clearActionError = false,
  }) => FriendsState(
    friendships: friendships ?? this.friendships,
    results: results ?? this.results,
    loading: loading ?? this.loading,
    loaded: loaded ?? this.loaded,
    searching: searching ?? this.searching,
    query: query ?? this.query,
    needsSignIn: needsSignIn ?? this.needsSignIn,
    busyUserId: clearBusy ? null : busyUserId ?? this.busyUserId,
    error: clearError ? null : error ?? this.error,
    searchError: clearSearchError ? null : searchError ?? this.searchError,
    actionError: clearActionError ? null : actionError ?? this.actionError,
  );
}

final class FriendsCubit extends Cubit<FriendsState> {
  FriendsCubit(this._friends, this._messaging, this.userId)
    : super(FriendsState()) {
    if (userId <= 0) throw ArgumentError.value(userId, 'userId');
  }
  final FriendshipUseCases _friends;
  final MessagingUseCases _messaging;
  final int userId;
  int _searchEpoch = 0;
  int _loadEpoch = 0;
  bool get _alive => !isClosed && !state.needsSignIn;

  Friendship? friendshipFor(int otherUserId) {
    for (final row in state.friendships) {
      if (row.userId == otherUserId) return row;
    }
    return null;
  }

  Future<void> load() async {
    if (!_alive || state.busyUserId != null) return;
    final epoch = ++_loadEpoch;
    emit(
      state.copyWith(loading: true, clearError: true, clearActionError: true),
    );
    try {
      final rows = await _friends.list();
      if (!_alive || epoch != _loadEpoch) return;
      if (rows.any(
        (r) =>
            r.userId == userId ||
            (r.requestedByUserId != userId && r.requestedByUserId != r.userId),
      )) {
        throw const ServerFailure();
      }
      emit(state.copyWith(friendships: rows, loading: false, loaded: true));
    } catch (error) {
      if (_alive && epoch == _loadEpoch) {
        emit(
          state.copyWith(
            loading: false,
            loaded: false,
            error: _message(error),
            needsSignIn: error is AuthenticationFailure,
          ),
        );
      }
    }
  }

  Future<void> search(String query) async {
    if (!_alive) return;
    final epoch = ++_searchEpoch;
    final text = query.trim().replaceAll(RegExp(r'\s'), '');
    final validPhone = RegExp(r'^\d{10,11}$').hasMatch(text);
    emit(
      state.copyWith(
        query: text,
        searching: validPhone,
        results: [],
        clearSearchError: true,
      ),
    );
    if (!validPhone) return;
    try {
      final rows = await _messaging.searchUsers(text);
      if (_alive && epoch == _searchEpoch) {
        emit(
          state.copyWith(
            results: rows.where((u) => u.userId != userId).toList(),
            searching: false,
          ),
        );
      }
    } catch (error) {
      if (_alive && epoch == _searchEpoch) {
        emit(
          state.copyWith(
            searching: false,
            searchError: _message(error),
            needsSignIn: error is AuthenticationFailure,
          ),
        );
      }
    }
  }

  Future<void> update(ChatUser user, FriendshipAction action) async {
    if (!_alive || !state.loaded || state.loading || state.busyUserId != null) {
      return;
    }
    final friendship = friendshipFor(user.userId);
    emit(state.copyWith(busyUserId: user.userId, clearActionError: true));
    // Invalidate an older list read before applying a confirmed mutation.
    _loadEpoch++;
    try {
      await _friends.update(
        currentUserId: userId,
        otherUserId: user.userId,
        action: action,
        friendship: friendship,
      );
      if (!_alive) return;
      // A 204 carries no relationship. Re-read because crossed requests may
      // preserve a different requester and other clients can change the pair.
      emit(state.copyWith(clearBusy: true, loaded: false));
      await load();
    } catch (error) {
      if (_alive) {
        emit(
          state.copyWith(
            clearBusy: true,
            actionError: _message(error),
            needsSignIn: error is AuthenticationFailure,
          ),
        );
      }
    }
  }

  String _message(Object error) => switch (error) {
    AuthenticationFailure() =>
      'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
    NetworkFailure() => 'Không có kết nối. Vui lòng kiểm tra mạng và thử lại.',
    ValidationFailure() =>
      'Thao tác hoặc tên tìm kiếm không hợp lệ. Hãy kiểm tra và thử lại.',
    PermissionFailure() =>
      'Bạn không thể thực hiện thao tác này. Hãy tải lại danh sách.',
    ConflictFailure() =>
      'Trạng thái kết bạn đã thay đổi. Hãy tải lại danh sách.',
    NotFoundFailure() =>
      'Người dùng hoặc lời mời không còn khả dụng. Hãy tải lại danh sách.',
    RateLimitFailure() => 'Bạn thao tác quá nhanh. Vui lòng chờ rồi thử lại.',
    _ => 'Không thể tải hoặc cập nhật bạn bè. Vui lòng thử lại.',
  };
}
