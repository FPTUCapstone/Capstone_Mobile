import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/messaging/data/datasources/messaging_remote_data_source.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/data/repositories/messaging_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';

import 'chat_dto_test.dart' show groupMessage;

const _nonce = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _ref = ChatThreadRef(kind: ChatKind.chatGroup, id: 1);
final _conversation = {
  'groupId': 1,
  'groupName': 'Friends',
  'memberCount': 3,
  'hostUserId': 7,
  'unreadCount': 0,
  'lastMessage': null,
  'lastMessageAtUtc': null,
};
final _message = {
  'messageId': 2,
  'groupId': 1,
  'senderUserId': 7,
  'senderName': 'An',
  'content': 'Hello',
  'createdAtUtc': '2026-11-27T00:00:00Z',
  'clientMessageId': _nonce,
};

void main() {
  late MessagingRepositoryImpl repository;
  late _Adapter adapter;
  setUp(() {
    final client = DioClient(
      config: AppConfig(
        environment: Environment.production,
        apiBaseUrl: Uri.parse('https://example.test'),
      ),
      secureStorage: _Storage(),
    );
    adapter = _Adapter();
    client.dio.httpClientAdapter = adapter;
    repository = MessagingRepositoryImpl(MessagingRemoteDataSource(client));
  });
  test(
    'poll edit preserves voted option objects and retries exact revision/body after lost response',
    () async {
      final original = {
        ...groupMessage(),
        'revision': 4,
        'metadataJson': jsonEncode({
          'question': 'Where?',
          'custom': 'keep',
          'options': [
            {'id': 'blue', 'text': 'Here'},
            {'id': 'green', 'text': 'There'},
          ],
        }),
      };
      const ref = ChatThreadRef(kind: ChatKind.group, id: 7);
      final old = ChatMessageDto.fromJson(original, ref).toDomain();
      final metadata = ChatMetadata(
        title: 'Where?',
        pollOptions: ['Here', 'There', 'Elsewhere'],
      );
      adapter.responses.addAll([
        ([original], 200),
        ({'title': 'Unavailable'}, 503),
      ]);
      await expectLater(
        repository.edit(
          message: old,
          content: 'Where?',
          metadata: metadata,
          clientRequestId: _nonce,
        ),
        throwsA(isA<ServerFailure>()),
      );
      final body = Map<String, dynamic>.from(adapter.request!.data as Map);
      final encoded = jsonDecode(body['metadataJson'] as String) as Map;
      expect(encoded['custom'], 'keep');
      expect((encoded['options'] as List).first, {
        'id': 'blue',
        'text': 'Here',
      });
      expect(encoded.containsKey('title'), isFalse);
      expect(body['expectedRevision'], 4);
      expect(body['clientRequestId'], _nonce);
      adapter.body = {
        ...original,
        'revision': 5,
        'editedAtUtc': '2026-11-27T01:00:00Z',
        'metadataJson': body['metadataJson'],
      };
      final updated = await repository.edit(
        message: old,
        content: 'Where?',
        metadata: metadata,
        clientRequestId: _nonce,
      );
      expect(updated.revision, 5);
      expect(adapter.requests.map((r) => r.method), ['GET', 'PUT', 'PUT']);
      expect(adapter.request!.data, body);
    },
  );

  test(
    'voters use the authorized poll endpoint and reject invalid option identities',
    () async {
      const ref = ChatThreadRef(kind: ChatKind.group, id: 7);
      final poll = ChatMessageDto.fromJson(groupMessage(), ref).toDomain();
      adapter.body = [
        {
          'userId': 8,
          'displayName': 'Binh',
          'avatarUrl': null,
          'optionIndex': 1,
          'votedAtUtc': '2026-11-27T01:00:00Z',
        },
      ];
      final rows = await repository.voters(poll);
      expect(
        adapter.request!.path,
        '/api/v1/travel-groups/7/messages/90/votes',
      );
      expect(rows.single.optionIndex, 1);
      adapter.body = [
        {
          'userId': 8,
          'displayName': 'Binh',
          'avatarUrl': null,
          'optionIndex': 2,
          'votedAtUtc': '2026-11-27T01:00:00Z',
        },
      ];
      await expectLater(repository.voters(poll), throwsA(isA<ServerFailure>()));
    },
  );
  test(
    'creation and pagination use independent APIs and exact payloads',
    () async {
      adapter.body = _conversation;
      final thread = await repository.createChatGroup(
        name: 'Friends',
        memberUserIds: [8, 9],
        clientRequestId: _nonce,
      );
      expect(thread.ref, _ref);
      expect(adapter.request!.path, '/api/v1/chat-groups');
      expect(adapter.request!.data, {
        'name': 'Friends',
        'memberUserIds': [8, 9],
        'clientRequestId': _nonce,
      });
      adapter.body = {
        'items': [_conversation],
        'nextBeforeGroupId': null,
      };
      final page = await repository.listThreads(
        ChatKind.chatGroup,
        beforeId: 2,
      );
      expect(page.items.single.ref, _ref);
      expect(adapter.request!.queryParameters, {
        'limit': 50,
        'beforeGroupId': 2,
      });
      expect(adapter.request!.headers['Authorization'], 'Bearer test-token');
    },
  );
  test(
    'independent history/send/read do not use travel types or read response',
    () async {
      adapter.body = [_message];
      expect((await repository.history(_ref)).items.single.thread, _ref);
      expect(adapter.request!.path, '/api/v1/chat-groups/1/messages');
      adapter.body = _message;
      await repository.send(
        thread: _ref,
        content: 'Hello',
        clientMessageId: _nonce,
        type: ChatMessageType.text,
      );
      expect(adapter.request!.data, {
        'content': 'Hello',
        'clientMessageId': _nonce,
      });
      adapter.status = 204;
      await repository.markRead(_ref, 2);
      expect(adapter.request!.path, '/api/v1/chat-groups/1/read');
      expect(adapter.request!.data, {'throughMessageId': 2});
    },
  );
  test(
    'member endpoint validates group identity and unique current identities',
    () async {
      adapter.body = {
        'groupId': 1,
        'groupName': 'Friends',
        'memberCount': 2,
        'members': [
          {'userId': 7, 'displayName': 'An', 'avatarUrl': null, 'isHost': true},
          {
            'userId': 8,
            'displayName': 'Binh',
            'avatarUrl': null,
            'isHost': false,
          },
        ],
      };
      final members = await repository.members(_ref);
      expect(adapter.request!.path, '/api/v1/chat-groups/1/members');
      expect(members.map((m) => m.userId), [7, 8]);
      expect(members.first.locationSharingEnabled, isNull);
      adapter.body = {...adapter.body as Map, 'groupId': 2};
      await expectLater(
        repository.members(_ref),
        throwsA(isA<ServerFailure>()),
      );
    },
  );
  test(
    'important query is independent of ordinary history and validates descending cursor',
    () async {
      const ref = ChatThreadRef(kind: ChatKind.group, id: 7);
      adapter.body = {
        'items': [groupMessage()],
        'nextBeforeMessageId': 90,
      };
      final page = await repository.important(ref, beforeMessageId: 100);
      expect(
        adapter.request!.path,
        '/api/v1/travel-groups/7/messages/important',
      );
      expect(adapter.request!.queryParameters, {
        'limit': 20,
        'beforeMessageId': 100,
      });
      expect(page.nextBeforeId, 90);
      adapter.body = {
        'items': [groupMessage()],
        'nextBeforeMessageId': 89,
      };
      await expectLater(
        repository.important(ref),
        throwsA(isA<ServerFailure>()),
      );
    },
  );
  test('access failures are safe application failures', () async {
    adapter.status = 404;
    adapter.body = {'title': 'Private server information'};
    await expectLater(
      repository.history(_ref),
      throwsA(isA<NotFoundFailure>()),
    );
  });

  test(
    'host management and leave use exact chat-groups endpoints and headers',
    () async {
      adapter.body = {..._conversation, 'groupName': 'Renamed Friends'};
      final renamed = await repository.renameChatGroup(
        groupId: 1,
        name: 'Renamed Friends',
      );
      expect(adapter.request!.method, 'PUT');
      expect(adapter.request!.path, '/api/v1/chat-groups/1/name');
      expect(adapter.request!.data, {'name': 'Renamed Friends'});
      expect(renamed.title, 'Renamed Friends');

      adapter.status = 204;
      await repository.kickChatGroupMember(groupId: 1, memberUserId: 8);
      expect(adapter.request!.method, 'DELETE');
      expect(adapter.request!.path, '/api/v1/chat-groups/1/members/8');

      adapter.status = 204;
      await repository.dissolveChatGroup(groupId: 1);
      expect(adapter.request!.method, 'POST');
      expect(adapter.request!.path, '/api/v1/chat-groups/1/dissolve');

      adapter.status = 200;
      adapter.body = {
        'groupId': 1,
        'membershipStatus': 'Left',
        'newHostUserId': 9,
        'leftAtUtc': '2026-11-28T11:00:00Z',
      };
      final receipt = await repository.leaveChatGroup(
        groupId: 1,
        idempotencyKey: _nonce,
        replacementHostUserId: 9,
      );
      expect(adapter.request!.method, 'POST');
      expect(adapter.request!.path, '/api/v1/chat-groups/1/leave');
      expect(adapter.request!.headers['Idempotency-Key'], _nonce);
      expect(adapter.request!.data, {'replacementHostUserId': 9});
      expect(receipt.newHostUserId, 9);
    },
  );
}

class _Adapter implements HttpClientAdapter {
  final responses = <(Object?, int)>[];
  final requests = <RequestOptions>[];
  Object? body;
  int status = 200;
  RequestOptions? request;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    requests.add(options);
    final reply = responses.isEmpty ? (body, status) : responses.removeAt(0);
    return ResponseBody.fromString(
      reply.$2 == 204 ? '' : jsonEncode(reply.$1),
      reply.$2,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Storage implements SecureStorageService {
  @override
  Future<String?> read(String key) async =>
      key == 'access_token' ? 'test-token' : null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
