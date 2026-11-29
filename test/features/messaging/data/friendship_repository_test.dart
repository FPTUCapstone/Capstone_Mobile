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
import 'package:trip_mate_mobile/features/messaging/data/repositories/friendship_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/friendship.dart';

void main() {
  late FriendshipRepositoryImpl repository;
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
    repository = FriendshipRepositoryImpl(MessagingRemoteDataSource(client));
  });
  test(
    'GET maps the backend array without inventing friendship state',
    () async {
      adapter.body = [
        {
          'userId': 8,
          'displayName': 'An',
          'avatarUrl': null,
          'status': 'Pending',
          'requestedByUserId': 7,
        },
        {
          'userId': 9,
          'displayName': 'Anh',
          'avatarUrl': 'https://example.test/avatar',
          'status': 'Accepted',
          'requestedByUserId': 9,
        },
      ];
      final rows = await repository.list();
      expect(adapter.request!.method, 'GET');
      expect(adapter.request!.uri.path, '/api/v1/friendships');
      expect(adapter.request!.headers['Authorization'], 'Bearer test-token');
      expect(rows.map((r) => r.status), [
        FriendshipStatus.pending,
        FriendshipStatus.accepted,
      ]);
      expect(rows.first.requestedByUserId, 7);
      expect(() => rows.clear(), throwsUnsupportedError);
    },
  );
  test('all actions PUT the exact lowercase body and require 204', () async {
    adapter.status = 204;
    for (final action in FriendshipAction.values) {
      await repository.update(8, action);
      expect(adapter.request!.method, 'PUT');
      expect(adapter.request!.uri.path, '/api/v1/friendships/8');
      expect(adapter.request!.data, {'action': action.name});
    }
    expect(adapter.calls, 5);
    adapter.status = 200;
    await expectLater(
      repository.update(8, FriendshipAction.request),
      throwsA(isA<ServerFailure>()),
    );
    expect(adapter.calls, 6);
  });
  test('invalid arrays/status/duplicates reject safely', () async {
    for (final body in [
      {'items': []},
      [
        {
          'userId': 8,
          'displayName': 'An',
          'status': 'Unknown',
          'requestedByUserId': 7,
        },
      ],
      List.filled(2, {
        'userId': 8,
        'displayName': 'An',
        'status': 'Pending',
        'requestedByUserId': 7,
      }),
    ]) {
      adapter.body = body;
      await expectLater(repository.list(), throwsA(isA<ServerFailure>()));
    }
  });
  test(
    'backend failures are safe and mutations are never auto-retried',
    () async {
      final failures = <int, Type>{
        400: ValidationFailure,
        401: AuthenticationFailure,
        403: PermissionFailure,
        404: NotFoundFailure,
        409: ConflictFailure,
        429: RateLimitFailure,
        500: ServerFailure,
      };
      for (final entry in failures.entries) {
        adapter.status = entry.key;
        adapter.body = {'title': 'Secret SQL user@example.test'};
        try {
          await repository.update(8, FriendshipAction.request);
          fail('must reject');
        } on Failure catch (failure) {
          expect(failure.runtimeType, entry.value);
          expect(failure.message, isNot(contains('Secret')));
        }
      }
      expect(adapter.calls, failures.length);
    },
  );
}

class _Adapter implements HttpClientAdapter {
  Object? body;
  int status = 200, calls = 0;
  RequestOptions? request;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    request = options;
    return ResponseBody.fromString(
      status == 204 ? '' : jsonEncode(body),
      status,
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
  Future<void> delete(String key) async {}

  @override
  Future<void> deleteAll() async {}

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<String?> read(String key) async =>
      key == 'access_token' ? 'test-token' : null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
