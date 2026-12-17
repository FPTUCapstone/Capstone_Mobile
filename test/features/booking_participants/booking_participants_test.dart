import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/booking_participants/data/datasources/booking_participants_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/entities/booking_participants.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/repositories/booking_participants_repository.dart';
import 'package:trip_mate_mobile/features/booking_participants/presentation/cubit/booking_participants_cubit.dart';

final class _Storage implements SecureStorageService {
  @override
  Future<String?> read(String key) async => 'token';
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
  @override
  Future<void> deleteAll() async {}
}

final class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final String body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DioBookingParticipantsRepository _repository(_Adapter adapter) {
  final client = DioClient(
    config: AppConfig(
      environment: Environment.development,
      apiBaseUrl: Uri.parse('http://10.0.2.2:5000'),
    ),
    secureStorage: _Storage(),
  );
  client.dio.interceptors.clear();
  client.dio.httpClientAdapter = adapter;
  return DioBookingParticipantsRepository(client);
}

const _listBody = {
  'data': {
    'bookingId': 4,
    'bookingCode': 'BK-1',
    'bookingStatus': 'Confirmed',
    'canEdit': true,
    'editBlockedReason': null,
    'editDeadlineUtc': '2026-12-28T00:30:00Z',
    'participants': [
      {
        'participantId': 9,
        'fullName': 'Nguyen Van Nam',
        'participantType': 'Adult',
        'phoneNumber': '0900000099',
        'idDocumentType': 'CCCD',
        'idDocumentNumberMasked': '••••0123',
        'isCancelled': false,
      },
      {
        'participantId': 10,
        'fullName': 'Huy',
        'participantType': 'Child',
        'isCancelled': true,
      },
    ],
  },
};

final class _FakeRepository implements BookingParticipantsRepository {
  _FakeRepository({this.updateFailure});

  final BookingParticipantsFailure? updateFailure;
  final List<BookingParticipantUpdate> updates = [];

  @override
  Future<BookingParticipants> getParticipants(int bookingId) async =>
      BookingParticipants(
        bookingId: bookingId,
        canEdit: true,
        editDeadlineUtc: DateTime.utc(2026, 12, 28),
        participants: const [
          BookingParticipant(
            participantId: 9,
            fullName: 'Nguyen Van Nam',
            participantType: 'Adult',
            isCancelled: false,
          ),
        ],
      );

  @override
  Future<BookingParticipant> updateParticipant(
    int bookingId,
    int participantId,
    BookingParticipantUpdate update,
  ) async {
    updates.add(update);
    final failure = updateFailure;
    if (failure != null) throw failure;
    return BookingParticipant(
      participantId: participantId,
      fullName: update.fullName,
      participantType: 'Adult',
      isCancelled: false,
      idDocumentType: update.idDocumentType,
    );
  }
}

void main() {
  test(
    'reads the participant list with cancelled travellers flagged',
    () async {
      final adapter = _Adapter(200, jsonEncode(_listBody));

      final data = await _repository(adapter).getParticipants(4);

      expect(adapter.requests.single.path, '/api/v1/bookings/4/participants');
      expect(data.canEdit, isTrue);
      expect(data.participants, hasLength(2));
      expect(data.participants.first.idDocumentNumberMasked, '••••0123');
      expect(data.participants.last.isCancelled, isTrue);
    },
  );

  test(
    'omits the document number when the traveller keeps the stored one',
    () async {
      final adapter = _Adapter(
        200,
        jsonEncode({
          'data': {
            'participantId': 9,
            'fullName': 'Nguyễn Văn Nam',
            'participantType': 'Adult',
            'isCancelled': false,
          },
        }),
      );

      await _repository(adapter).updateParticipant(
        4,
        9,
        const BookingParticipantUpdate(fullName: 'Nguyễn Văn Nam'),
      );

      final body = adapter.requests.single.data as Map<String, dynamic>;
      expect(adapter.requests.single.method, 'PUT');
      expect(body.containsKey('idDocumentNumber'), isFalse);
      expect(body['fullName'], 'Nguyễn Văn Nam');
    },
  );

  test('maps the 24-hour cutoff to editClosed', () async {
    final adapter = _Adapter(
      409,
      jsonEncode({
        'title': 'server text',
        'errorCode': 'booking_participant.edit_closed',
      }),
    );

    await expectLater(
      _repository(
        adapter,
      ).updateParticipant(4, 9, const BookingParticipantUpdate(fullName: 'X')),
      throwsA(
        const BookingParticipantsFailure(
          BookingParticipantsFailureKind.editClosed,
        ),
      ),
    );
  });

  test('cubit saves a correction and masks the new document number', () async {
    final repository = _FakeRepository();
    final cubit = BookingParticipantsCubit(
      bookingId: 4,
      repository: repository,
    );
    await cubit.load();

    final saved = await cubit.save(
      9,
      const BookingParticipantUpdate(
        fullName: 'Nguyễn Văn Nam',
        idDocumentType: 'CCCD',
        idDocumentNumber: '079201000123',
      ),
    );

    expect(saved, isTrue);
    expect(cubit.state.savedParticipantId, 9);
    final participant = cubit.state.data!.participants.single;
    expect(participant.fullName, 'Nguyễn Văn Nam');
    expect(participant.idDocumentNumberMasked, '••••••••0123');
  });

  test('cubit keeps the list and reports a refused correction', () async {
    final repository = _FakeRepository(
      updateFailure: const BookingParticipantsFailure(
        BookingParticipantsFailureKind.editClosed,
      ),
    );
    final cubit = BookingParticipantsCubit(
      bookingId: 4,
      repository: repository,
    );
    await cubit.load();

    final saved = await cubit.save(
      9,
      const BookingParticipantUpdate(fullName: 'X'),
    );

    expect(saved, isFalse);
    expect(cubit.state.failure, BookingParticipantsFailureKind.editClosed);
    expect(cubit.state.data!.participants.single.fullName, 'Nguyen Van Nam');
  });
}
