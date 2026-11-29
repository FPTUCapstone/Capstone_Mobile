import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/messenger_cubit.dart';

import 'messenger_cubit_test.dart'
    show TestRepository, TestRealtime, directThread;

const _travel = ChatThread(
  ref: ChatThreadRef(kind: ChatKind.group, id: 7),
  title: 'Travel',
  unreadCount: 0,
);
ChatMessage _card(int id) => ChatMessage(
  id: id,
  thread: _travel.ref,
  senderUserId: 8,
  senderName: 'An',
  type: ChatMessageType.broadcast,
  content: 'Notice $id',
  createdAtUtc: DateTime.utc(2026),
);

void main() {
  late _Repository repository;
  late MessengerCubit cubit;
  setUp(() {
    repository = _Repository();
    cubit = MessengerCubit(MessagingUseCases(repository), TestRealtime(), 7);
    addTearDown(cubit.close);
  });
  test(
    'important pagination survives head refresh without losing older cards',
    () async {
      await cubit.select(_travel);
      // Selection loads the latest important page for the fixed preview.
      expect(repository.cursors, [null]);
      await cubit.loadImportant(more: true);
      await cubit.loadImportant();
      expect(repository.cursors, [null, 80, null]);
      expect(cubit.state.importantMessages.map((m) => m.id), [100, 80, 60]);
      expect(cubit.state.hasMoreImportant, isFalse);
      expect(cubit.state.messages, isEmpty);
    },
  );
  test(
    'denied important read clears cached private messages and blocks tools',
    () async {
      await cubit.select(_travel);
      await cubit.loadImportant();
      repository.denied = true;
      await cubit.loadImportant();
      expect(cubit.state.importantMessages, isEmpty);
      expect(cubit.state.blocked, isTrue);
      expect(cubit.state.importantError, isNotNull);
      expect(cubit.state.loadingImportant, isFalse);
    },
  );
  test('late important page cannot cross conversation selection', () async {
    await cubit.select(_travel);
    repository.pending = Completer<ChatPage<ChatMessage>>();
    final request = cubit.loadImportant();
    await cubit.select(directThread);
    repository.pending!.complete(
      ChatPage(items: [_card(80)], nextBeforeId: null),
    );
    await request;
    expect(cubit.state.selected, directThread);
    expect(cubit.state.importantMessages, isEmpty);
    expect(cubit.state.loadingImportant, isFalse);
  });
}

class _Repository extends TestRepository {
  final cursors = <int?>[];
  bool denied = false;
  Completer<ChatPage<ChatMessage>>? pending;
  @override
  Future<List<ChatMember>> members(ChatThreadRef thread) async => [];
  @override
  Future<ChatPage<ChatMessage>> important(
    ChatThreadRef thread, {
    int? beforeMessageId,
  }) async {
    cursors.add(beforeMessageId);
    if (denied) throw const PermissionFailure();
    if (pending != null) return pending!.future;
    if (beforeMessageId != null) {
      return ChatPage(items: [_card(60)], nextBeforeId: null);
    }
    return ChatPage(
      items: [if (cursors.length > 1) _card(100), _card(80)],
      nextBeforeId: 80,
    );
  }
}
