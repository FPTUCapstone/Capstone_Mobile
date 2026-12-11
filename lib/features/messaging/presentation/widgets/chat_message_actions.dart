import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';

const chatReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
final _replyPattern = RegExp(r'^tripmate:reply:([1-9][0-9]{0,15})\n([\s\S]+)$');
({int id, String body})? parseChatReply(String text) {
  final match = _replyPattern.firstMatch(text);
  return match == null ? null : (id: int.parse(match[1]!), body: match[2]!);
}

String _path(ChatThread thread, int id) {
  final kind = switch (thread.kind) {
    ChatKind.direct => 'direct-conversations',
    ChatKind.chatGroup => 'chat-groups',
    ChatKind.group => 'travel-groups',
  };
  return '/api/v1/$kind/${thread.id}/chat-images/actions/$id';
}

Future<Map<String, dynamic>> chatMessageDetails(
  ChatThread thread,
  int id,
) async =>
    (await serviceLocator<DioClient>().dio.get<Map<String, dynamic>>(
      _path(thread, id),
    )).data ??
    {};

Future<void> setChatReaction(ChatThread thread, int id, String? emoji) async {
  await serviceLocator<DioClient>().dio.put<Map<String, dynamic>>(
    '${_path(thread, id)}/reaction',
    data: {'emoji': emoji},
  );
}

class ChatMessageContext extends StatefulWidget {
  const ChatMessageContext({
    required this.thread,
    required this.id,
    required this.content,
    required this.child,
    required this.own,
    this.onJump,

    super.key,
  });
  final ChatThread thread;
  final int id;
  final String content;
  final bool own;
  final Widget Function(String reactions, Map<String, dynamic>? details) child;
  final bool Function(int)? onJump;

  @override
  State<ChatMessageContext> createState() => _ChatMessageContextState();
}

class _ChatMessageContextState extends State<ChatMessageContext> {
  late final Future<Map<String, dynamic>> _details = chatMessageDetails(
    widget.thread,
    widget.id,
  );

  late final Future<Map<String, dynamic>>? _original = _loadOriginal();

  Future<Map<String, dynamic>>? _loadOriginal() {
    final reply = parseChatReply(widget.content);
    return reply == null ? null : chatMessageDetails(widget.thread, reply.id);
  }

  @override
  Widget build(BuildContext context) {
    final reply = parseChatReply(widget.content);
    return FutureBuilder<Map<String, dynamic>>(
      future: _details,
      builder: (context, snapshot) {
        final details = snapshot.data;
        final reactions = details?['reactions'] as Map<String, dynamic>?;
        final counts = reactions?['counts'] as Map<String, dynamic>?;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (reply != null && details?['recalled'] != true)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: widget.own
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: FutureBuilder<Map<String, dynamic>>(
                    future: _original,
                    builder: (context, snapshot) {
                      final original = snapshot.data;
                      final sender = original?['senderName'] as String?;
                      final raw = original?['content'] as String?;
                      final excerpt = formatChatMessagePreview(
                        raw == null ? null : parseChatReply(raw)?.body ?? raw,
                        fallback: 'Xem tin nhắn gốc',
                      );
                      return TextButton(
                        onPressed: () async {
                          if (widget.onJump?.call(reply.id) ?? false) return;
                          await showDialog<void>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: Text(sender ?? 'Tin nhắn gốc'),
                              content: SingleChildScrollView(
                                child: Text(
                                  raw == null
                                      ? 'Không tải được tin nhắn gốc.'
                                      : excerpt,
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialog),
                                  child: const Text('Đóng'),
                                ),
                              ],
                            ),
                          );
                        },
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .65,
                          ),
                          child: Column(
                            crossAxisAlignment: widget.own
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.reply, size: 15),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      sender == null
                                          ? 'Tin nhắn gốc'
                                          : '${widget.own ? 'Bạn đã trả lời' : 'Trả lời'} $sender',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelSmall,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Text(
                                  excerpt,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            widget.child(
              counts?.entries
                      .map((entry) => '${entry.key} ${entry.value}')
                      .join('  ') ??
                  '',
              details,
            ),
          ],
        );
      },
    );
  }
}

Future<void> updateChatMessage(
  ChatThread thread,
  int id,
  String operation, [
  String? content,
]) async {
  await serviceLocator<DioClient>().dio.put<void>(
    _path(thread, id),
    data: {'operation': operation, 'content': content},
  );
}

Future<List<Map<String, dynamic>>> pinnedChatMessages(ChatThread thread) async {
  final response = await serviceLocator<DioClient>().dio.get<List<dynamic>>(
    _path(
      thread,
      0,
    ).replaceFirst('/0', '/pinned', _path(thread, 0).lastIndexOf('/')),
  );
  return (response.data ?? []).whereType<Map<String, dynamic>>().toList();
}
