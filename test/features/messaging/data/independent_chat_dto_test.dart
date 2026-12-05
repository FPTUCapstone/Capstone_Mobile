import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';

void main() {
  test('independent members map only the supplied identity fields', () {
    final member = ChatMemberDto.independent({
      'userId': 7,
      'displayName': 'An',
      'avatarUrl': null,
      'isHost': true,
    }).toDomain();
    expect(member.userId, 7);
    expect(member.isHost, isTrue);
    expect(member.canReceiveHost, isFalse);
    expect(member.joinedAtUtc, isNull);
    expect(member.locationSharingEnabled, isNull);

    final eligible = ChatMemberDto.independent({
      'userId': 8,
      'displayName': 'Binh',
      'avatarUrl': null,
      'isHost': false,
      'canReceiveHost': true,
    }).toDomain();
    expect(eligible.canReceiveHost, isTrue);
    expect(
      () => ChatMemberDto.independent({
        'userId': 8,
        'displayName': 'Binh',
        'avatarUrl': null,
        'isHost': false,
        'canReceiveHost': 'yes',
      }),
      throwsFormatException,
    );
  });

  test('independent thread parses isClosed into active or closed status', () {
    final closed = ChatThreadDto.fromJson({
      'groupId': 3,
      'groupName': 'Archived Friends',
      'memberCount': 3,
      'hostUserId': 7,
      'unreadCount': 0,
      'lastMessage': 'Bye',
      'lastMessageAtUtc': '2026-11-28T00:00:00Z',
      'isClosed': true,
    }, ChatKind.chatGroup).toDomain();
    expect(closed.status, ChatThreadStatus.closed);
    expect(closed.isReadOnly, isTrue);

    final active = ChatThreadDto.fromJson({
      'groupId': 4,
      'groupName': 'Active Friends',
      'memberCount': 3,
      'hostUserId': 7,
      'unreadCount': 0,
      'lastMessage': null,
      'lastMessageAtUtc': null,
      'isClosed': false,
    }, ChatKind.chatGroup).toDomain();
    expect(active.status, ChatThreadStatus.active);
    expect(active.isReadOnly, isFalse);

    expect(
      () => ChatThreadDto.fromJson({
        'groupId': 5,
        'groupName': 'Bad',
        'memberCount': 3,
        'hostUserId': 7,
        'unreadCount': 0,
        'isClosed': 'true',
      }, ChatKind.chatGroup),
      throwsFormatException,
    );
  });

  test('independent leave receipt parses committed Left status', () {
    final receipt = ChatGroupLeaveResultDto.fromJson({
      'groupId': 12,
      'membershipStatus': 'Left',
      'newHostUserId': 9,
      'leftAtUtc': '2026-11-28T10:00:00Z',
    }).toDomain();
    expect(receipt.groupId, 12);
    expect(receipt.membershipStatus, 'Left');
    expect(receipt.newHostUserId, 9);
    expect(receipt.leftAtUtc, DateTime.utc(2026, 11, 28, 10));
    expect(
      () => ChatGroupLeaveResultDto.fromJson({
        'groupId': 12,
        'membershipStatus': 'Active',
        'newHostUserId': 9,
        'leftAtUtc': '2026-11-28T10:00:00Z',
      }),
      throwsFormatException,
    );
  });
  test('independent group identity cannot collide with travel group or DM', () {
    const independent = ChatThreadRef(kind: ChatKind.chatGroup, id: 1);
    expect(
      independent,
      isNot(const ChatThreadRef(kind: ChatKind.group, id: 1)),
    );
    expect(
      independent,
      isNot(const ChatThreadRef(kind: ChatKind.direct, id: 1)),
    );
    final thread = ChatThreadDto.fromJson({
      'groupId': 1,
      'groupName': 'Friends',
      'memberCount': 3,
      'hostUserId': 7,
      'unreadCount': 0,
      'lastMessage': null,
      'lastMessageAtUtc': null,
    }, ChatKind.chatGroup).toDomain();
    expect(thread.ref, independent);
    expect(thread.itineraryId, isNull);
    expect(thread.memberCount, 3);
  });

  test(
    'independent text requires no travel interaction or direct receipt fields',
    () {
      const ref = ChatThreadRef(kind: ChatKind.chatGroup, id: 1);
      final payload = {
        'messageId': 9,
        'groupId': 1,
        'senderUserId': 7,
        'senderName': 'An',
        'content': 'Hello',
        'createdAtUtc': '2026-11-27T00:00:00Z',
        'clientMessageId': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      };
      final message = ChatMessageDto.fromJson(payload, ref).toDomain();
      expect(message.type, ChatMessageType.text);
      expect(message.groupState, isNull);
      expect(message.isReadByOther, isNull);
      expect(
        () => ChatMessageDto.fromJson({...payload, 'groupId': 2}, ref),
        throwsFormatException,
      );
      expect(
        () =>
            ChatMessageDto.fromJson({...payload, 'clientMessageId': null}, ref),
        throwsFormatException,
      );
    },
  );
}
