import 'package:equatable/equatable.dart';

enum FriendshipStatus { pending, accepted }

enum FriendshipAction { request, accept, decline, cancel, remove }

final class Friendship extends Equatable {
  const Friendship({
    required this.userId,
    required this.displayName,
    required this.status,
    required this.requestedByUserId,
    this.avatarUrl,
  });
  final int userId;
  final String displayName;
  final String? avatarUrl;
  final FriendshipStatus status;
  final int requestedByUserId;

  List<FriendshipAction> actionsFor(int currentUserId) => switch (status) {
    FriendshipStatus.accepted => const [FriendshipAction.remove],
    FriendshipStatus.pending when requestedByUserId == currentUserId => const [
      FriendshipAction.cancel,
    ],
    FriendshipStatus.pending when requestedByUserId == userId => const [
      FriendshipAction.accept,
      FriendshipAction.decline,
    ],
    _ => const [],
  };

  @override
  List<Object?> get props => [
    userId,
    displayName,
    avatarUrl,
    status,
    requestedByUserId,
  ];
}
