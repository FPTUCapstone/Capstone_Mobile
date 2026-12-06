import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/data/datasources/messaging_remote_data_source.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';

final class MessagingRepositoryImpl implements MessagingRepository {
  MessagingRepositoryImpl(this._remote);
  final MessagingRemoteDataSource _remote;
  final _editPayloads =
      <
        String,
        ({
          int revision,
          String content,
          ChatMetadata metadata,
          Map<String, Object?> body,
        })
      >{};
  static const _groups = '/api/v1/travel-groups';
  static const _direct = '/api/v1/direct-conversations';
  static const _chatGroups = '/api/v1/chat-groups';
  static String _root(ChatKind kind) => switch (kind) {
    ChatKind.group => _groups,
    ChatKind.direct => _direct,
    ChatKind.chatGroup => _chatGroups,
  };
  static String _base(ChatThreadRef ref) => '${_root(ref.kind)}/${ref.id}';
  static String _messages(ChatThreadRef ref) => '${_base(ref)}/messages';

  Future<T> _safe<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      if (error is Failure) rethrow;
      if (error is FormatException || error is TypeError) {
        throw const ServerFailure(
          'Không thể tải dữ liệu trò chuyện. Vui lòng thử lại.',
        );
      }
      // Never expose ProblemDetails titles or validation fields containing private data.
      if (error is DioException) {
        switch (error.response?.statusCode) {
          case 400:
            throw const ValidationFailure(
              'Vui lòng kiểm tra tin nhắn hoặc thao tác đã chọn.',
            );
          case 401:
            throw const AuthenticationFailure();
          case 403:
            throw const PermissionFailure(
              'Bạn không còn quyền truy cập cuộc trò chuyện này.',
            );
          case 404:
            throw const NotFoundFailure(
              'Cuộc trò chuyện hoặc tin nhắn này không còn khả dụng.',
            );
          case 409:
            throw const ConflictFailure(
              'Nhóm này đã đóng hoặc thao tác xung đột với yêu cầu trước đó. Vui lòng tải lại cuộc trò chuyện.',
            );
          case 429:
            throw const RateLimitFailure();
        }
      }
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ChatPage<ChatThread>> listThreads(ChatKind kind, {int? beforeId}) =>
      _safe(() async {
        final group = kind != ChatKind.direct;
        final key = group ? 'nextBeforeGroupId' : 'nextBeforeConversationId';
        final data = chatObject(
          await _remote.get(
            kind == ChatKind.group ? '$_groups/conversations' : _root(kind),
            query: {
              'limit': 50,
              (group ? 'beforeGroupId' : 'beforeConversationId'): ?beforeId,
            },
          ),
        );
        if (!data.containsKey(key)) {
          throw const FormatException('Missing cursor.');
        }
        final items = chatArray(
          data['items'],
        ).map((v) => ChatThreadDto.fromJson(v, kind).toDomain()).toList();
        final next = chatCursor(data[key]);
        _descending(items.map((e) => e.id).toList(), beforeId);
        if (items.length > 50 ||
            (next != null && (items.isEmpty || next != items.last.id))) {
          throw const FormatException('Invalid conversation page.');
        }
        return ChatPage(items: items, nextBeforeId: next);
      });

  @override
  Future<ChatPage<ChatMessage>> history(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) => _safe(() async {
    final raw = await _remote.get(
      _messages(thread),
      query: {'limit': 50, 'beforeMessageId': ?beforeMessageId},
    );
    final messages = chatArray(
      raw,
    ).map((m) => ChatMessageDto.fromJson(m, thread).toDomain()).toList();
    if (messages.length > 50) {
      throw const FormatException('History is not bounded.');
    }
    var previous = 0;
    for (final message in messages) {
      if (message.id <= previous ||
          (beforeMessageId != null && message.id >= beforeMessageId)) {
        throw const FormatException('Invalid history ordering.');
      }
      previous = message.id;
    }
    // Array history has no hasMore field; a full page permits one further request.
    return ChatPage(
      items: messages,
      nextBeforeId: messages.length == 50 ? messages.first.id : null,
    );
  });

  @override
  Future<List<ChatUser>> searchUsers(String query) => _safe(() async {
    final users = chatArray(
      await _remote.get('$_direct/users', query: {'phone': query}),
    ).map((v) => ChatUserDto.fromJson(v).toDomain()).toList();
    if (users.length > 20 ||
        users.map((u) => u.userId).toSet().length != users.length) {
      throw const FormatException('Invalid search results.');
    }
    return List.unmodifiable(users);
  });

  @override
  Future<ChatThread> createChatGroup({
    required String name,
    required List<int> memberUserIds,
    required String clientRequestId,
  }) => _safe(
    () async => ChatThreadDto.fromJson(
      await _remote.post(
        _chatGroups,
        body: {
          'name': name,
          'memberUserIds': memberUserIds,
          'clientRequestId': clientRequestId,
        },
      ),
      ChatKind.chatGroup,
    ).toDomain(),
  );

  @override
  Future<ChatThread> renameChatGroup({
    required int groupId,
    required String name,
  }) => _safe(() async {
    final thread = ChatThreadDto.fromJson(
      await _remote.putMessage(
        '$_chatGroups/$groupId/name',
        body: {'name': name},
      ),
      ChatKind.chatGroup,
    ).toDomain();
    if (thread.id != groupId) {
      throw const FormatException('Unexpected renamed chat group.');
    }
    return thread;
  });

  @override
  Future<void> kickChatGroupMember({
    required int groupId,
    required int memberUserId,
  }) => _safe(() async {
    await _remote.delete('$_chatGroups/$groupId/members/$memberUserId');
  });

  @override
  Future<void> dissolveChatGroup({required int groupId}) => _safe(() async {
    await _remote.post('$_chatGroups/$groupId/dissolve', status: 204);
  });

  @override
  Future<ChatGroupLeaveResult> leaveChatGroup({
    required int groupId,
    required String idempotencyKey,
    int? replacementHostUserId,
  }) => _safe(() async {
    final result = ChatGroupLeaveResultDto.fromJson(
      await _remote.post(
        '$_chatGroups/$groupId/leave',
        body: {'replacementHostUserId': replacementHostUserId},
        headers: {'Idempotency-Key': idempotencyKey},
      ),
    ).toDomain();
    if (result.groupId != groupId) {
      throw const FormatException('Unexpected leave chat group receipt.');
    }
    return result;
  });

  @override
  Future<ChatThread> startDirect(int otherUserId) => _safe(() async {
    final thread = ChatThreadDto.fromJson(
      await _remote.post(_direct, body: {'otherUserId': otherUserId}),
      ChatKind.direct,
    ).toDomain();
    if (thread.otherUserId != otherUserId) {
      throw const FormatException('Unexpected recipient.');
    }
    return thread;
  });

  @override
  Future<ChatMessage> send({
    required ChatThreadRef thread,
    required String content,
    required String clientMessageId,
    required ChatMessageType type,
    ChatMetadata? metadata,
  }) => _safe(() async {
    final raw = await _remote.post(
      _messages(thread),
      status: thread.kind == ChatKind.group ? 201 : 200,
      body: {
        'content': content,
        'clientMessageId': clientMessageId,
        if (thread.kind == ChatKind.group) 'messageType': chatTypeName(type),
        if (metadata != null) 'metadataJson': ChatMetadataDto.encode(metadata),
      },
    );
    final message = ChatMessageDto.fromJson(raw, thread).toDomain();
    if (message.clientMessageId?.toLowerCase() !=
            clientMessageId.toLowerCase() ||
        message.type != type ||
        message.content != content) {
      throw const FormatException('Unexpected saved message.');
    }
    return message;
  });

  @override
  Future<void> markRead(ChatThreadRef thread, int throughMessageId) =>
      _safe(() async {
        final group = thread.kind == ChatKind.group;
        final result = await _remote.post(
          group ? '${_messages(thread)}/read' : '${_base(thread)}/read',
          body: {'throughMessageId': throughMessageId},
          status: group ? 200 : 204,
        );
        if (group &&
            chatInt(chatObject(result)['lastReadChatMessageId'], min: 1) <
                throughMessageId) {
          throw const FormatException('Read cursor did not advance.');
        }
      });

  @override
  Future<List<ChatPollVoter>> voters(ChatMessage message) => _safe(() async {
    if (message.thread.kind != ChatKind.group ||
        message.type != ChatMessageType.poll) {
      throw const ValidationFailure(
        'Vui lòng chọn một bình chọn trong nhóm du lịch.',
      );
    }
    final rows = chatArray(
      await _remote.get('${_messages(message.thread)}/${message.id}/votes'),
    ).map(chatPollVoter).toList();
    if (rows.any(
          (v) => v.optionIndex >= (message.metadata?.pollOptions.length ?? 0),
        ) ||
        rows.map((v) => v.userId).toSet().length != rows.length) {
      throw const FormatException('Invalid poll voters.');
    }
    return List.unmodifiable(rows);
  });

  @override
  Future<ChatMessage> edit({
    required ChatMessage message,
    required String content,
    required ChatMetadata metadata,
    required String clientRequestId,
  }) => _safe(() async {
    if (message.thread.kind != ChatKind.group ||
        ![
          ChatMessageType.poll,
          ChatMessageType.broadcast,
          ChatMessageType.splitBill,
        ].contains(message.type)) {
      throw const ValidationFailure(
        'Vui lòng chọn một thẻ du lịch có thể chỉnh sửa.',
      );
    }
    final key = '${message.thread.key}:${message.id}:$clientRequestId';
    var prepared = _editPayloads[key];
    if (prepared != null &&
        (prepared.revision != message.revision ||
            prepared.content != content ||
            prepared.metadata != metadata)) {
      throw const ConflictFailure();
    }
    if (prepared == null) {
      // Fetch the exact original metadata before the first edit. Preserve option
      // IDs/unknown metadata and pin this payload for uncertain-response retries.
      final rows = chatArray(
        await _remote.get(
          _messages(message.thread),
          query: {'limit': 1, 'beforeMessageId': message.id + 1},
        ),
      );
      if (rows.length != 1) throw const NotFoundFailure();
      final raw = chatObject(rows.single);
      final original = ChatMessageDto.fromJson(raw, message.thread).toDomain();
      if (original.id != message.id) throw const NotFoundFailure();
      if (original.revision != message.revision) throw const ConflictFailure();
      final oldMetadata = raw['metadataJson'] == null
          ? <String, dynamic>{}
          : chatObject(jsonDecode(raw['metadataJson'] as String));
      final replacement = chatObject(
        jsonDecode(ChatMetadataDto.encode(metadata)),
      );
      final voted =
          original.groupState?.pollVoteCounts.values.any(
            (count) => count > 0,
          ) ??
          false;
      Map<String, dynamic> merged;
      if (message.type == ChatMessageType.poll && voted) {
        final options = original.metadata?.pollOptions ?? const <String>[];
        if (content != original.content ||
            metadata.pollOptions.length < options.length ||
            List.generate(
              options.length,
              (i) => i,
            ).any((i) => metadata.pollOptions[i] != options[i])) {
          throw const ConflictFailure();
        }
        merged = {
          ...oldMetadata,
          'options': [
            ...chatArray(oldMetadata['options']),
            for (var i = options.length; i < metadata.pollOptions.length; i++)
              {'id': '$i', 'text': metadata.pollOptions[i]},
          ],
        };
      } else {
        merged = {...oldMetadata, ...replacement};
        if (message.type == ChatMessageType.poll &&
            oldMetadata.containsKey('question')) {
          merged['question'] = content;
        }
      }
      final encoded = jsonEncode(merged);
      if (encoded.length > 16000) {
        throw const ValidationFailure('Nội dung thẻ quá dài.');
      }
      prepared = (
        revision: message.revision,
        content: content,
        metadata: metadata,
        body: {
          'content': content,
          'metadataJson': encoded,
          'expectedRevision': message.revision,
          'clientRequestId': clientRequestId,
        },
      );
      _editPayloads[key] = prepared;
    }
    final result = ChatMessageDto.fromJson(
      await _remote.putMessage(
        '${_messages(message.thread)}/${message.id}',
        body: prepared.body,
      ),
      message.thread,
    ).toDomain();
    if (result.id != message.id ||
        result.type != message.type ||
        result.senderUserId != message.senderUserId ||
        result.revision < message.revision) {
      throw const FormatException('Unexpected edited card.');
    }
    _editPayloads.remove(key);
    return result;
  });

  @override
  Future<ChatPage<ChatMessage>> important(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) => _safe(() async {
    if (thread.kind != ChatKind.group) {
      throw const ValidationFailure('Vui lòng chọn một nhóm du lịch.');
    }
    final data = chatObject(
      await _remote.get(
        '${_messages(thread)}/important',
        query: {'limit': 20, 'beforeMessageId': ?beforeMessageId},
      ),
    );
    if (!data.containsKey('nextBeforeMessageId')) {
      throw const FormatException('Missing cursor.');
    }
    final rows = chatArray(
      data['items'],
    ).map((m) => ChatMessageDto.fromJson(m, thread).toDomain()).toList();
    final next = chatCursor(data['nextBeforeMessageId']);
    _descending(rows.map((m) => m.id).toList(), beforeMessageId);
    if (rows.length > 20 ||
        rows.any(
          (m) => ![
            ChatMessageType.poll,
            ChatMessageType.broadcast,
            ChatMessageType.rollCall,
          ].contains(m.type),
        ) ||
        (next != null && (rows.isEmpty || next != rows.last.id))) {
      throw const FormatException('Invalid important messages.');
    }
    return ChatPage(items: rows, nextBeforeId: next);
  });

  @override
  Future<List<ChatMember>> members(ChatThreadRef thread) => _safe(() async {
    if (thread.kind == ChatKind.direct) {
      throw const ValidationFailure(
        'Danh sách thành viên chỉ khả dụng cho trò chuyện nhóm.',
      );
    }
    final data = chatObject(await _remote.get('${_base(thread)}/members'));
    if (chatInt(data['groupId'], min: 1) != thread.id ||
        data['groupName'] is! String) {
      throw const FormatException('Unexpected group.');
    }
    if (thread.kind == ChatKind.group) chatInt(data['itineraryId'], min: 1);
    if (thread.kind == ChatKind.chatGroup &&
        data['isClosed'] != null &&
        data['isClosed'] is! bool) {
      throw const FormatException('Invalid closure status.');
    }
    final members = chatArray(data['members'])
        .map(
          (m) =>
              (thread.kind == ChatKind.chatGroup
                      ? ChatMemberDto.independent(m)
                      : ChatMemberDto.fromJson(m))
                  .toDomain(),
        )
        .toList();
    if (chatInt(data['memberCount']) != members.length ||
        members.where((m) => m.isHost).length != 1 ||
        members.map((m) => m.userId).toSet().length != members.length) {
      throw const FormatException('Invalid membership.');
    }
    return List.unmodifiable(members);
  });

  @override
  Future<ChatMessage> interact({
    required ChatMessage message,
    required ChatInteraction action,
    int? optionIndex,
    bool? isPaid,
  }) => _safe(() async {
    final old = message.groupState;
    if (old == null || message.thread.kind != ChatKind.group) {
      throw const ValidationFailure('Vui lòng chọn một tin nhắn trong nhóm.');
    }
    final suffix = switch (action) {
      ChatInteraction.acknowledge => 'acknowledge',
      ChatInteraction.checkin => 'checkin',
      ChatInteraction.togglePayment => 'toggle-payment',
      ChatInteraction.vote => 'vote',
    };
    final raw = await _remote.post(
      '${_messages(message.thread)}/${message.id}/$suffix${action == ChatInteraction.acknowledge ? '?expectedRevision=${message.revision}' : ''}',
      body: switch (action) {
        ChatInteraction.vote => {
          'optionIndex': optionIndex,
          'expectedRevision': message.revision,
        },
        ChatInteraction.togglePayment => {
          'isPaid': isPaid,
          'expectedRevision': message.revision,
        },
        _ => null,
      },
    );
    final state = ChatGroupState(
      readByCount: action == ChatInteraction.acknowledge
          ? chatInt(raw, min: 1)
          : old.readByCount,
      isReadByMe: action == ChatInteraction.acknowledge ? true : old.isReadByMe,
      presentCount: action == ChatInteraction.checkin
          ? chatInt(raw, min: 1)
          : old.presentCount,
      isPresentByMe: action == ChatInteraction.checkin
          ? true
          : old.isPresentByMe,
      paidUserIds: action == ChatInteraction.togglePayment
          ? chatIds(raw)
          : old.paidUserIds,
      pollVoteCounts: action == ChatInteraction.vote
          ? chatVotes(
              raw,
              optionCount: message.metadata?.pollOptions.length ?? 0,
            )
          : old.pollVoteCounts,
      myPollVoteOption: action == ChatInteraction.vote
          ? (optionIndex == -1 ? null : optionIndex)
          : old.myPollVoteOption,
    );
    return ChatMessage(
      id: message.id,
      thread: message.thread,
      senderUserId: message.senderUserId,
      senderName: message.senderName,
      type: message.type,
      content: message.content,
      createdAtUtc: message.createdAtUtc,
      senderAvatarUrl: message.senderAvatarUrl,
      clientMessageId: message.clientMessageId,
      metadata: message.metadata,
      groupState: state,
      isReadByOther: message.isReadByOther,
      revision: message.revision,
      editedAtUtc: message.editedAtUtc,
    );
  });

  static void _descending(List<int> ids, int? before) {
    int? previous = before;
    for (final id in ids) {
      if (previous != null && id >= previous) {
        throw const FormatException('Invalid conversation ordering.');
      }
      previous = id;
    }
  }
}
