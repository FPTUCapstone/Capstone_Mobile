import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';

abstract interface class FriendshipRepository {
  Future<List<Friendship>> list();
  Future<void> update(int otherUserId, FriendshipAction action);
}
