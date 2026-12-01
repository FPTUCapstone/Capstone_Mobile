import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';

/// All operations throw application Failure objects, never transport exceptions.
abstract interface class MessagingRepository {
  Future<ChatPage<ChatThread>> listThreads(ChatKind kind, {int? beforeId});
  Future<ChatPage<ChatMessage>> history(
    ChatThreadRef thread, {
    int? beforeMessageId,
  });
  Future<List<ChatUser>> searchUsers(String query);
  Future<ChatThread> startDirect(int otherUserId);
  Future<ChatThread> createChatGroup({
    required String name,
    required List<int> memberUserIds,
    required String clientRequestId,
  });
  Future<ChatThread> renameChatGroup({
    required int groupId,
    required String name,
  });
  Future<void> kickChatGroupMember({
    required int groupId,
    required int memberUserId,
  });
  Future<void> dissolveChatGroup({required int groupId});
  Future<ChatGroupLeaveResult> leaveChatGroup({
    required int groupId,
    required String idempotencyKey,
    int? replacementHostUserId,
  });
  Future<ChatMessage> send({
    required ChatThreadRef thread,
    required String content,
    required String clientMessageId,
    required ChatMessageType type,
    ChatMetadata? metadata,
  });
  Future<void> markRead(ChatThreadRef thread, int throughMessageId);
  Future<List<ChatMember>> members(ChatThreadRef thread);
  Future<List<ChatPollVoter>> voters(ChatMessage message);
  Future<ChatMessage> edit({
    required ChatMessage message,
    required String content,
    required ChatMetadata metadata,
    required String clientRequestId,
  });
  Future<ChatPage<ChatMessage>> important(
    ChatThreadRef thread, {
    int? beforeMessageId,
  });
  Future<ChatMessage> interact({
    required ChatMessage message,
    required ChatInteraction action,
    int? optionIndex,
    bool? isPaid,
  });
}
