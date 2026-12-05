import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/data/datasources/partial_refund_proposal_remote_data_source.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/domain/entities/partial_refund_proposal.dart';

void main() {
  late DioClient client;
  late DioPartialRefundProposalRemoteDataSource dataSource;

  setUp(() {
    client = DioClient(
      config: AppConfig(
        environment: Environment.development,
        apiBaseUrl: Uri.parse('https://api.test.invalid'),
      ),
      secureStorage: _EmptySecureStorage(),
    );
    dataSource = DioPartialRefundProposalRemoteDataSource(client);
  });

  test('reads a legacy proposal payload with safe defaults', () async {
    final adapter = _Adapter(
      jsonEncode({
        'complaintId': 501,
        'bookingId': 301,
        'bookingCode': 'BK-UC75',
        'proposedAmount': 500000.0,
        'responseDeadlineUtc': '2026-11-09T03:00:00+00:00',
        'status': 'AwaitingTravelerResponse',
        'canRespond': true,
      }),
    );
    client.dio.httpClientAdapter = adapter;

    final proposal = await dataSource.getProposal(501);

    expect(adapter.requests.single.method, 'GET');
    expect(
      adapter.requests.single.path,
      '/api/v1/traveler/complaints/501/partial-refund-proposal',
    );
    expect(
      proposal,
      PartialRefundProposal(
        complaintId: 501,
        bookingId: 301,
        bookingCode: 'BK-UC75',
        proposedAmount: 500000,
        responseDeadlineUtc: DateTime.utc(2026, 11, 9, 3),
        status: PartialRefundProposalStatus.awaitingTravelerResponse,
        canRespond: true,
      ),
    );
  });

  test('reads full BE round/negotiation proposal metadata', () async {
    client.dio.httpClientAdapter = _Adapter(
      jsonEncode({
        'complaintId': 501,
        'bookingId': 301,
        'bookingCode': 'BK-UC75',
        'proposedAmount': 500000.0,
        'responseDeadlineUtc': '2026-11-09T03:00:00+00:00',
        'status': 'AwaitingTravelerResponse',
        'canRespond': true,
        'proposalReason': 'Partial service disruption on day 2',
        'round': 1,
        'canCounterOffer': true,
        'canDeclineFinally': false,
        'refundableAmount': 1200000.0,
      }),
    );

    final proposal = await dataSource.getProposal(501);

    expect(proposal.proposalReason, 'Partial service disruption on day 2');
    expect(proposal.round, 1);
    expect(proposal.canCounterOffer, isTrue);
    expect(proposal.canDeclineFinally, isFalse);
    expect(proposal.refundableAmount, 1200000);
  });

  for (final status in PartialRefundProposalStatus.values) {
    test('parses Backend status ${status.wireValue}', () async {
      client.dio.httpClientAdapter = _Adapter(
        jsonEncode({
          'complaintId': 501,
          'bookingId': 301,
          'bookingCode': 'BK-UC75',
          'proposedAmount': 500000,
          'responseDeadlineUtc': '2026-11-09T03:00:00Z',
          'status': status.wireValue,
          'canRespond': false,
        }),
      );

      final proposal = await dataSource.getProposal(501);
      expect(proposal.status, status);
    });
  }

  test('sends Accept without optional reason/requestedAmount', () async {
    final adapter = _Adapter(
      jsonEncode({
        'complaintId': 501,
        'status': 'Approved',
        'approvedAmount': 500000,
        'respondedAtUtc': '2026-11-07T03:00:00Z',
      }),
    );
    client.dio.httpClientAdapter = adapter;

    final result = await dataSource.respond(501, PartialRefundDecision.accept);

    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(
      request.path,
      '/api/v1/traveler/complaints/501/partial-refund-proposal/response',
    );
    expect(request.data, {'decision': 'Accept'});
    expect(result.status, PartialRefundProposalStatus.approved);
    expect(result.approvedAmount, 500000);
    expect(result.counterOfferAmount, isNull);
  });

  test('sends CounterOffer with reason and requestedAmount', () async {
    final adapter = _Adapter(
      jsonEncode({
        'complaintId': 501,
        'status': 'AwaitingOperatorReconsideration',
        'approvedAmount': null,
        'respondedAtUtc': '2026-11-07T03:00:00Z',
        'counterOfferAmount': 750000,
      }),
    );
    client.dio.httpClientAdapter = adapter;

    final result = await dataSource.respond(
      501,
      PartialRefundDecision.counterOffer,
      reason: '  Need higher compensation  ',
      requestedAmount: 750000,
    );

    expect(adapter.requests.single.data, {
      'decision': 'CounterOffer',
      'reason': 'Need higher compensation',
      'requestedAmount': 750000,
    });
    expect(
      result.status,
      PartialRefundProposalStatus.awaitingOperatorReconsideration,
    );
    expect(result.approvedAmount, isNull);
    expect(result.counterOfferAmount, 750000);
  });

  test(
    'sends final Decline with reason and parses AwaitingStaffReview',
    () async {
      final adapter = _Adapter(
        jsonEncode({
          'complaintId': 501,
          'status': 'AwaitingStaffReview',
          'approvedAmount': null,
          'respondedAtUtc': '2026-11-07T03:00:00Z',
        }),
      );
      client.dio.httpClientAdapter = adapter;

      final result = await dataSource.respond(
        501,
        PartialRefundDecision.decline,
        reason: 'Still unfair',
      );

      expect(adapter.requests.single.data, {
        'decision': 'Decline',
        'reason': 'Still unfair',
      });
      expect(result.status, PartialRefundProposalStatus.awaitingStaffReview);
    },
  );

  test('rejects an invalid complaint id without calling the API', () async {
    final adapter = _Adapter('{}');
    client.dio.httpClientAdapter = adapter;

    await expectLater(
      dataSource.getProposal(0),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      dataSource.respond(-1, PartialRefundDecision.accept),
      throwsA(isA<FormatException>()),
    );
    expect(adapter.requests, isEmpty);
  });

  test('rejects an unknown status instead of guessing one', () async {
    client.dio.httpClientAdapter = _Adapter(
      jsonEncode({
        'complaintId': 501,
        'bookingId': 301,
        'bookingCode': 'BK-UC75',
        'proposedAmount': 500000,
        'responseDeadlineUtc': '2026-11-09T03:00:00Z',
        'status': 'CounterOffered',
        'canRespond': true,
      }),
    );

    await expectLater(
      dataSource.getProposal(501),
      throwsA(isA<FormatException>()),
    );
  });
}

final class _Adapter implements HttpClientAdapter {
  _Adapter(this._body);

  final String _body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      _body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _EmptySecureStorage implements SecureStorageService {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<void> deleteAll() async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}
