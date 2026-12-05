import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';

final class FriendshipDto {
  FriendshipDto.fromJson(Object? value) : _data = chatObject(value);
  final Map<String, dynamic> _data;
  Friendship toDomain() {
    final name = _data['displayName'];
    final avatar = _data['avatarUrl'];
    if (name is! String ||
        name.trim().isEmpty ||
        (avatar != null && avatar is! String)) {
      throw const FormatException('Invalid friendship.');
    }
    return Friendship(
      userId: chatInt(_data['userId'], min: 1),
      displayName: name,
      avatarUrl: avatar as String?,
      requestedByUserId: chatInt(_data['requestedByUserId'], min: 1),
      status: switch (_data['status']) {
        'Pending' => FriendshipStatus.pending,
        'Accepted' => FriendshipStatus.accepted,
        _ => throw const FormatException('Invalid friendship status.'),
      },
    );
  }
}
