import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';

/// FCM push payload for a new chat message (`type == 'chat_message'`).
final class ChatPushHint {
  const ChatPushHint({
    required this.thread,
    required this.messageId,
    required this.senderName,
    required this.conversationTitle,
    required this.preview,
    required this.opened,
  });

  final ChatThreadRef thread;
  final int messageId;
  final String senderName;
  final String conversationTitle;
  final String preview;
  final bool opened;

  String get dedupeKey => 'chat:${thread.key}:$messageId:$opened';

  String get notificationTitle => thread.kind == ChatKind.direct
      ? (senderName.isNotEmpty ? senderName : 'Tin nhắn mới')
      : (conversationTitle.isNotEmpty ? conversationTitle : senderName);

  String get notificationBody =>
      thread.kind == ChatKind.direct ? preview : '$senderName: $preview';

  static ChatPushHint? tryParse(
    Map<String, dynamic> data, {
    required bool opened,
  }) {
    if (data['type'] != 'chat_message') return null;
    final kind = parseConversationKindApiName(
      data['conversationKind']?.toString(),
    );
    final conversationId = int.tryParse('${data['conversationId']}');
    final messageId = int.tryParse('${data['messageId']}');
    if (kind == null ||
        conversationId == null ||
        conversationId <= 0 ||
        messageId == null ||
        messageId <= 0) {
      return null;
    }
    return ChatPushHint(
      thread: ChatThreadRef(kind: kind, id: conversationId),
      messageId: messageId,
      senderName: (data['senderName']?.toString() ?? '').trim(),
      conversationTitle: (data['conversationTitle']?.toString() ?? '').trim(),
      preview: (data['preview']?.toString() ?? 'Tin nhắn mới').trim(),
      opened: opened,
    );
  }
}
