abstract interface class GroupFriendInviteRepository {
  /// Adds accepted friends to an independent chat group (`POST /api/v1/chat-groups/{id}/members`).
  /// Callable by any active member of an open chat group.
  Future<void> addChatGroupMembers({
    required int groupId,
    required List<int> memberUserIds,
  });

  /// Adds accepted friends directly to an active travel group
  /// (`POST /api/v1/travel-groups/{id}/members/from-friends`).
  /// Callable by any active member of the travel group.
  /// Returns the number of newly added/reactivated members.
  Future<int> addTravelGroupMembersFromFriends({
    required int groupId,
    required List<int> friendUserIds,
  });
}
