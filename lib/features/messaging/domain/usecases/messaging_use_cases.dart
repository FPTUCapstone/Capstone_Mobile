import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/messaging_repository.dart';

/// Validates user intent before transport; never automatically repeats mutations.
class MessagingUseCases {
  const MessagingUseCases(this.repository);
  final MessagingRepository repository;

  Future<ChatPage<ChatThread>> listThreads(
    ChatKind kind, {
    int? beforeId,
  }) async {
    _cursor(beforeId);
    return repository.listThreads(kind, beforeId: beforeId);
  }

  Future<ChatPage<ChatMessage>> history(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) async {
    _thread(thread);
    _cursor(beforeMessageId);
    return repository.history(thread, beforeMessageId: beforeMessageId);
  }

  Future<List<ChatUser>> searchUsers(String query) async {
    final name = query.trim();
    if (name.length < 2) return const [];
    if (name.length > 100 ||
        name.contains('@') ||
        RegExp(r'^\+?[\d\s().-]{7,}$').hasMatch(name)) {
      throw const ValidationFailure(
        'Tìm kiếm theo tên hiển thị từ 2 đến 100 ký tự.',
      );
    }
    return repository.searchUsers(name);
  }

  Future<ChatThread> startDirect({
    required int otherUserId,
    required int currentUserId,
  }) async {
    if (currentUserId <= 0) throw const AuthenticationFailure();
    if (otherUserId <= 0 || otherUserId == currentUserId) {
      throw const ValidationFailure(
        'Vui lòng chọn người dùng khác để bắt đầu cuộc trò chuyện.',
      );
    }
    return repository.startDirect(otherUserId);
  }

  Future<ChatMessage> send({
    required ChatThread thread,
    required String content,
    required String clientMessageId,
    ChatMessageType type = ChatMessageType.text,
    ChatMetadata? metadata,
  }) async {
    _writable(thread);
    final text = content.trim();
    if (text.isEmpty || text.length > 4000) {
      throw const ValidationFailure(
        'Vui lòng nhập tin nhắn từ 1 đến 4.000 ký tự.',
      );
    }
    if (!isChatNonce(clientMessageId)) {
      throw const ValidationFailure('Mã tin nhắn hợp lệ là bắt buộc.');
    }
    if (thread.kind != ChatKind.group &&
        (type != ChatMessageType.text || metadata != null)) {
      throw const ValidationFailure(
        'Trò chuyện riêng tư chỉ hỗ trợ tin nhắn văn bản.',
      );
    }
    await _validateTool(thread, type, metadata);
    return repository.send(
      thread: thread.ref,
      content: text,
      clientMessageId: clientMessageId,
      type: type,
      metadata: metadata,
    );
  }

  Future<void> _validateTool(
    ChatThread thread,
    ChatMessageType type,
    ChatMetadata? metadata,
  ) async {
    if (type == ChatMessageType.poll &&
        (metadata == null ||
            metadata.pollOptions.length < 2 ||
            metadata.pollOptions.length > 6 ||
            metadata.pollOptions.any((o) => o.trim().isEmpty))) {
      throw const ValidationFailure(
        'Bình chọn cần từ 2 đến 6 lựa chọn hợp lệ.',
      );
    }
    if (type == ChatMessageType.splitBill) {
      final shares = metadata?.shares ?? const <ChatExpenseShare>[];
      final total = metadata?.totalAmountVnd;
      if (total == null ||
          total <= 0 ||
          total > 9007199254740991 ||
          shares.isEmpty ||
          shares.any(
            (s) =>
                s.userId <= 0 ||
                s.displayName.trim().isEmpty ||
                s.amountVnd < 0,
          ) ||
          shares.map((s) => s.userId).toSet().length != shares.length ||
          shares.fold<int>(0, (sum, s) => sum + s.amountVnd) != total ||
          [
            metadata?.bankCode,
            metadata?.accountNumber,
            metadata?.accountName,
          ].any((s) => s == null || s.trim().isEmpty)) {
        throw const ValidationFailure(
          'Vui lòng nhập thông tin người nhận và số tiền chia hợp lệ khớp với tổng chi phí.',
        );
      }
      // Membership comes from the authorized endpoint, never display names or a fallback count.
      final active = await repository.members(thread.ref);
      final ids = active.map((m) => m.userId).toSet();
      if (shares.any((s) => !ids.contains(s.userId))) {
        throw const ValidationFailure(
          'Khoản chia tiền chỉ áp dụng cho thành viên hiện tại của nhóm.',
        );
      }
    }
  }

  Future<List<ChatPollVoter>> voters(ChatMessage message) async {
    _thread(message.thread);
    _id(message.id);
    if (message.thread.kind != ChatKind.group ||
        message.type != ChatMessageType.poll) {
      throw const ValidationFailure('Choose a travel group poll.');
    }
    return repository.voters(message);
  }

  Future<ChatMessage> edit({
    required ChatThread thread,
    required ChatMessage message,
    required int currentUserId,
    required String content,
    required ChatMetadata metadata,
    required String clientRequestId,
  }) async {
    _writable(thread);
    _id(message.id);
    final text = content.trim();
    if (thread.kind != ChatKind.group ||
        message.thread != thread.ref ||
        message.senderUserId != currentUserId ||
        currentUserId <= 0 ||
        ![
          ChatMessageType.poll,
          ChatMessageType.broadcast,
          ChatMessageType.splitBill,
        ].contains(message.type) ||
        text.isEmpty ||
        text.length > 4000 ||
        !isChatNonce(clientRequestId)) {
      throw const ValidationFailure(
        'Only the creator can edit this group card.',
      );
    }
    await _validateTool(thread, message.type, metadata);
    if (message.type == ChatMessageType.broadcast &&
        (message.groupState?.readByCount ?? 0) > 0) {
      throw const ConflictFailure(
        'Acknowledged announcements cannot be edited.',
      );
    }
    if (message.type == ChatMessageType.poll &&
        (message.groupState?.pollVoteCounts.values.any((count) => count > 0) ??
            false)) {
      final before = message.metadata?.pollOptions ?? const <String>[];
      if (text != message.content ||
          metadata.title != message.metadata?.title ||
          metadata.pollOptions.length < before.length ||
          List.generate(
            before.length,
            (i) => i,
          ).any((i) => metadata.pollOptions[i] != before[i])) {
        throw const ConflictFailure(
          'Only new options may be appended after voting begins.',
        );
      }
    }
    return repository.edit(
      message: message,
      content: text,
      metadata: metadata,
      clientRequestId: clientRequestId,
    );
  }

  Future<void> markRead(ChatThreadRef thread, int throughMessageId) async {
    _thread(thread);
    _id(throughMessageId);
    await repository.markRead(thread, throughMessageId);
  }

  Future<ChatThread> createChatGroup({
    required String name,
    required Iterable<int> memberUserIds,
    required int currentUserId,
    required String clientRequestId,
  }) async {
    if (currentUserId <= 0) throw const AuthenticationFailure();
    final ids = memberUserIds.toSet()..remove(currentUserId);
    final title = name.trim();
    if (title.isEmpty ||
        title.length > 100 ||
        ids.length < 2 ||
        ids.length > 49 ||
        ids.any((id) => id <= 0) ||
        !isChatNonce(clientRequestId)) {
      throw const ValidationFailure(
        'Enter a group name and choose 2 to 49 other people.',
      );
    }
    return repository.createChatGroup(
      name: title,
      memberUserIds: ids.toList()..sort(),
      clientRequestId: clientRequestId,
    );
  }

  Future<ChatThread> renameChatGroup({
    required ChatThread thread,
    required int currentUserId,
    required String name,
  }) async {
    _writable(thread);
    if (currentUserId <= 0) throw const AuthenticationFailure();
    if (thread.kind != ChatKind.chatGroup) {
      throw const ValidationFailure('Choose an independent chat group.');
    }
    if (thread.hostUserId != currentUserId) {
      throw const PermissionFailure(
        'Only the group host can rename this group.',
      );
    }
    final title = name.trim();
    if (title.isEmpty || title.length > 100) {
      throw const ValidationFailure(
        'Enter a group name of 1 to 100 characters.',
      );
    }
    return repository.renameChatGroup(groupId: thread.id, name: title);
  }

  Future<void> kickChatGroupMember({
    required ChatThread thread,
    required int currentUserId,
    required int memberUserId,
  }) async {
    _writable(thread);
    if (currentUserId <= 0) throw const AuthenticationFailure();
    _id(memberUserId);
    if (thread.kind != ChatKind.chatGroup) {
      throw const ValidationFailure('Choose an independent chat group.');
    }
    if (thread.hostUserId != currentUserId) {
      throw const PermissionFailure('Only the group host can remove members.');
    }
    if (memberUserId == currentUserId || memberUserId == thread.hostUserId) {
      throw const ValidationFailure('The group host cannot be removed.');
    }
    await repository.kickChatGroupMember(
      groupId: thread.id,
      memberUserId: memberUserId,
    );
  }

  Future<void> dissolveChatGroup({
    required ChatThread thread,
    required int currentUserId,
  }) async {
    _writable(thread);
    if (currentUserId <= 0) throw const AuthenticationFailure();
    if (thread.kind != ChatKind.chatGroup) {
      throw const ValidationFailure('Choose an independent chat group.');
    }
    if (thread.hostUserId != currentUserId) {
      throw const PermissionFailure(
        'Only the group host can dissolve this group.',
      );
    }
    await repository.dissolveChatGroup(groupId: thread.id);
  }

  Future<ChatGroupLeaveResult> leaveChatGroup({
    required ChatThread thread,
    required int currentUserId,
    required String idempotencyKey,
    int? replacementHostUserId,
  }) async {
    _writable(thread);
    if (currentUserId <= 0) throw const AuthenticationFailure();
    if (thread.kind != ChatKind.chatGroup) {
      throw const ValidationFailure('Choose an independent chat group.');
    }
    if (!isChatNonce(idempotencyKey)) {
      throw const ValidationFailure('A valid idempotency key is required.');
    }
    final isHost = thread.hostUserId == currentUserId;
    if (isHost) {
      if (replacementHostUserId == null ||
          replacementHostUserId <= 0 ||
          replacementHostUserId == currentUserId) {
        throw const ValidationFailure(
          'Select an eligible member as the new host before leaving.',
        );
      }
    } else if (replacementHostUserId != null) {
      throw const ValidationFailure(
        'Only the group host can transfer host privileges.',
      );
    }
    return repository.leaveChatGroup(
      groupId: thread.id,
      idempotencyKey: idempotencyKey,
      replacementHostUserId: replacementHostUserId,
    );
  }

  Future<List<ChatMember>> members(ChatThreadRef thread) async {
    _thread(thread);
    if (thread.kind == ChatKind.direct) {
      throw const ValidationFailure(
        'Danh sách thành viên chỉ khả dụng cho trò chuyện nhóm.',
      );
    }
    return repository.members(thread);
  }

  Future<ChatPage<ChatMessage>> important(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) async {
    _thread(thread);
    _cursor(beforeMessageId);
    if (thread.kind != ChatKind.group) {
      throw const ValidationFailure('Choose a travel group.');
    }
    return repository.important(thread, beforeMessageId: beforeMessageId);
  }

  Future<ChatMessage> interact({
    required ChatThread thread,
    required ChatMessage message,
    required ChatInteraction action,
    int? optionIndex,
    bool? isPaid,
  }) async {
    _writable(thread);
    _id(message.id);
    if (thread.kind != ChatKind.group || message.thread != thread.ref) {
      throw const ValidationFailure(
        'Vui lòng chọn một tin nhắn trong nhóm này.',
      );
    }
    final expected = switch (action) {
      ChatInteraction.acknowledge => ChatMessageType.broadcast,
      ChatInteraction.checkin => ChatMessageType.rollCall,
      ChatInteraction.togglePayment => ChatMessageType.splitBill,
      ChatInteraction.vote => ChatMessageType.poll,
    };
    if (message.type != expected || message.groupState == null) {
      throw const ValidationFailure(
        'Thao tác này không khả dụng cho tin nhắn đã chọn.',
      );
    }
    if (action == ChatInteraction.togglePayment && isPaid == null) {
      throw const ValidationFailure('Vui lòng xác nhận trạng thái thanh toán.');
    }
    if (action == ChatInteraction.vote &&
        (optionIndex == null ||
            optionIndex < -1 ||
            optionIndex >= (message.metadata?.pollOptions.length ?? 0))) {
      throw const ValidationFailure(
        'Vui lòng chọn một phương án bình chọn hợp lệ hoặc hủy bình chọn.',
      );
    }
    return repository.interact(
      message: message,
      action: action,
      optionIndex: optionIndex,
      isPaid: isPaid,
    );
  }

  static void _id(int id) {
    if (id <= 0) throw const ValidationFailure('Mã định danh không hợp lệ.');
  }

  static void _cursor(int? id) {
    if (id != null) _id(id);
  }

  static void _thread(ChatThreadRef thread) => _id(thread.id);
  static void _writable(ChatThread thread) {
    _thread(thread.ref);
    if (thread.isReadOnly) {
      throw const ConflictFailure('Nhóm đã đóng. Bạn chỉ có thể xem lịch sử.');
    }
  }
}

bool isChatNonce(String value) =>
    RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value) &&
    value != '00000000-0000-0000-0000-000000000000';
