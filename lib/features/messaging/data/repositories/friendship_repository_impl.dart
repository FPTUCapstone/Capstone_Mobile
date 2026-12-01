import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/data/datasources/messaging_remote_data_source.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/friendship_dto.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/friendship_repository.dart';

final class FriendshipRepositoryImpl implements FriendshipRepository {
  const FriendshipRepositoryImpl(this._remote);
  final MessagingRemoteDataSource _remote;
  static const _path = '/api/v1/friendships';

  Future<T> _safe<T>(Future<T> Function() work) async {
    try {
      return await work();
    } catch (error) {
      if (error is Failure) rethrow;
      if (error is FormatException || error is TypeError) {
        throw const ServerFailure(
          'Không thể đọc danh sách bạn bè. Vui lòng thử lại.',
        );
      }
      if (error is DioException) {
        switch (error.response?.statusCode) {
          case 400:
            throw const ValidationFailure(
              'Thao tác không hợp lệ. Vui lòng tải lại danh sách.',
            );
          case 401:
            throw const AuthenticationFailure();
          case 403:
            throw const PermissionFailure(
              'Bạn không thể thực hiện thao tác này.',
            );
          case 404:
            throw const NotFoundFailure(
              'Người dùng hoặc lời mời không còn khả dụng.',
            );
          case 409:
            throw const ConflictFailure(
              'Trạng thái kết bạn đã thay đổi. Vui lòng tải lại danh sách.',
            );
        }
      }
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<List<Friendship>> list() => _safe(() async {
    final rows = chatArray(
      await _remote.get(_path),
    ).map((row) => FriendshipDto.fromJson(row).toDomain()).toList();
    if (rows.map((r) => r.userId).toSet().length != rows.length) {
      throw const FormatException('Duplicate friendships.');
    }
    return List.unmodifiable(rows);
  });

  @override
  Future<void> update(int otherUserId, FriendshipAction action) => _safe(
    () => _remote.put('$_path/$otherUserId', body: {'action': action.name}),
  );
}
