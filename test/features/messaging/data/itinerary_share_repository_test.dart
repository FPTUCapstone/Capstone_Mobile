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
import 'package:trip_mate_mobile/features/messaging/data/repositories/itinerary_share_repository_impl.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';

const _id = '12345678-1234-4234-8234-123456789abc';
const _path = '/api/v1/messaging/itinerary-shares';

void main() {
  late ItineraryShareRepositoryImpl repository;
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
    repository = ItineraryShareRepositoryImpl(
      MessagingRemoteDataSource(client),
    );
  });

  test(
    'share posts exact conversation discriminators and request UUID',
    () async {
      adapter.body = {'shareId': _id, 'messageId': 19};
      adapter.status = 200;
      for (final entry in {
        ChatKind.group: 'travel_group',
        ChatKind.chatGroup: 'chat_group',
        ChatKind.direct: 'direct',
      }.entries) {
        final receipt = await repository.share(
          itineraryId: 42,
          conversation: ChatThreadRef(kind: entry.key, id: 7),
          clientRequestId: _id,
        );
        expect(receipt.messageId, 19);
        expect(adapter.request!.path, _path);
        expect(adapter.request!.method, 'POST');
        expect(adapter.request!.data, {
          'itineraryId': 42,
          'conversationKind': entry.value,
          'conversationId': 7,
          'clientRequestId': _id,
        });
      }
    },
  );

  test(
    'snapshot uses share ID and preserves nullable location fields',
    () async {
      adapter.body = {
        'shareId': _id,
        'title': 'Shared trip',
        'sharedAtUtc': '2026-11-28T01:00:00+00:00',
        'itineraryVersion': 3,
        'items': [
          {
            'sequenceNo': 1,
            'name': 'Museum',
            'arrivalUtc': '2026-11-29T01:00:00Z',
            'departureUtc': '2026-11-29T02:00:00Z',
            'stayDurationMinutes': 60,
            'latitude': null,
            'longitude': null,
            'address': null,
          },
        ],
      };
      final snapshot = await repository.snapshot(_id);
      expect(adapter.request!.path, '$_path/$_id');
      expect(adapter.request!.method, 'GET');
      expect(snapshot.itineraryVersion, 3);
      expect(snapshot.items.single.latitude, isNull);
      expect(snapshot.items.single.arrivalUtc?.isUtc, isTrue);
      final item = ((adapter.body as Map)['items'] as List).single as Map;
      item['arrivalUtc'] = null;
      item['departureUtc'] = null;
      final withoutTimes = await repository.snapshot(_id);
      expect(withoutTimes.items.single.arrivalUtc, isNull);
      expect(withoutTimes.items.single.departureUtc, isNull);
      (adapter.body as Map)['shareId'] = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      await expectLater(
        repository.snapshot(_id),
        throwsA(isA<ServerFailure>()),
      );
    },
  );

  test('snapshot access denial becomes a safe permission failure', () async {
    adapter.status = 403;
    adapter.body = {'detail': 'private backend exception'};
    await expectLater(
      repository.snapshot(_id),
      throwsA(isA<PermissionFailure>()),
    );
  });
}

class _Adapter implements HttpClientAdapter {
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
    return ResponseBody.fromString(
      jsonEncode(body),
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
  Future<String?> read(String key) async =>
      key == 'access_token' ? 'test-token' : null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
