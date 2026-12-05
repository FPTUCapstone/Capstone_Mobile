import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/data/datasources/messaging_remote_data_source.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/group_friend_invite_repository.dart';

final class GroupFriendInviteRepositoryImpl
    implements GroupFriendInviteRepository {
  const GroupFriendInviteRepositoryImpl(this._remote);

  final MessagingRemoteDataSource _remote;

  Future<T> _safe<T>(Future<T> Function() work) async {
    try {
      return await work();
    } catch (error) {
      if (error is Failure) rethrow;
      if (error is DioException) {
        switch (error.response?.statusCode) {
          case 400:
            throw const ValidationFailure(
              'Danh sách bạn bè không hợp lệ. Vui lòng thử lại.',
            );
          case 401:
            throw const AuthenticationFailure();
          case 403:
            throw const PermissionFailure(
              'Bạn chỉ có thể thêm bạn bè đã kết bạn vào nhóm này.',
            );
          case 404:
            throw const NotFoundFailure('Nhóm không còn tồn tại.');
          case 409:
            throw const ConflictFailure(
              'Nhóm đã đóng hoặc đã đạt giới hạn thành viên.',
            );
        }
      }
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<void> addChatGroupMembers({
    required int groupId,
    required List<int> memberUserIds,
  }) => _safe(() async {
    await _remote.post(
      '/api/v1/chat-groups/$groupId/members',
      body: {'memberUserIds': memberUserIds},
    );
  });

  @override
  Future<int> addTravelGroupMembersFromFriends({
    required int groupId,
    required List<int> friendUserIds,
  }) => _safe(() async {
    final body = await _remote.post(
      '/api/v1/travel-groups/$groupId/members/from-friends',
      body: {'friendUserIds': friendUserIds},
    );
    if (body is Map<String, dynamic> && body['addedCount'] is num) {
      return (body['addedCount'] as num).toInt();
    }
    return friendUserIds.length;
  });
}
