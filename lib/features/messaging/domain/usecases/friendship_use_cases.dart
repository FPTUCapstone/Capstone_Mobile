import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';

class FriendshipUseCases {
  const FriendshipUseCases(this.repository);
  final FriendshipRepository repository;
  Future<List<Friendship>> list() => repository.list();

  Future<void> update({
    required int currentUserId,
    required int otherUserId,
    required FriendshipAction action,
    Friendship? friendship,
  }) async {
    if (currentUserId <= 0) throw const AuthenticationFailure();
    if (otherUserId <= 0 ||
        otherUserId == currentUserId ||
        (friendship != null && friendship.userId != otherUserId) ||
        !(friendship?.actionsFor(currentUserId) ??
                const [FriendshipAction.request])
            .contains(action)) {
      throw const ValidationFailure(
        'Thao tác kết bạn không hợp lệ. Vui lòng tải lại danh sách.',
      );
    }
    await repository.update(otherUserId, action);
  }
}
