import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_operations_api.dart';

void main() {
  final row = {
    'id': 7,
    'category': 'Vehicle',
    'version': 'v1',
    'name': 'Xe',
    'state': {
      'stage': 'Receipt',
      'security': 400000,
      'collected': 200000,
      'entries': [],
    },
    'actions': ['receive', 'collect', 'newAction'],
  };
  late Dio dio;
  late ServiceOperationsApi api;
  Object response = [row];
  RequestOptions? request;
  int status = 200;
  setUp(() {
    status = 200;
    response = [row];
    dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          request = r;
          if (status >= 400) {
            h.reject(
              DioException.badResponse(
                statusCode: status,
                requestOptions: r,
                response: Response(requestOptions: r, statusCode: status),
              ),
            );
            return;
          }
          h.resolve(
            Response(requestOptions: r, data: response, statusCode: 200),
          );
        },
      ),
    );
    api = ServiceOperationsApi(dio);
  });
  tearDown(() => dio.close());
  test(
    'restaurant applies net prepayment once and separates outstanding refunds',
    () async {
      final bill = {
        ...row,
        'category': 'Restaurant',
        'amountPaid': 300000,
        'refundAmount': 50000,
        'refundSettled': 20000,
        'state': {
          'stage': 'Bill',
          'restaurant': true,
          'security': 0,
          'bill': 200000,
          'entries': [],
        },
        'actions': ['agree', 'dispute', 'receive', 'request'],
      };
      response = [bill];
      final record = (await api.read(7))!;
      expect(record.actions, {'agree', 'dispute'});
      expect(record.estimatedDue, 0);
      expect(record.excessPrepaid, 50000);
      expect(record.pendingRefund, 30000);
      for (final key in ['refundAmount', 'amountPaid']) {
        response = [
          {...bill}..remove(key),
        ];
        await expectLater(api.read(7), throwsA(isA<Failure>()));
      }
    },
  );
  test(
    'stay guest count, grace and security are read from the booking snapshot',
    () async {
      response = [
        {
          ...row,
          'category': 'Hotel',
          'state': {
            'stage': 'Active',
            'security': 300000,
            'guests': 3,
            'entries': [],
            'latePolicy': {'graceMinutes': 15, 'perHour': 50000, 'cap': 150000},
          },
          'actions': ['request', 'withdraw'],
        },
      ];
      final record = (await api.read(7))!;
      expect(record.actions, isEmpty);
      expect(record.guests, 3);
      expect(record.security, 300000);
      expect(record.policy?.graceMinutes, 15);
      expect(record.policy?.cap, 150000);
    },
  );
  test(
    'restricts to traveler actions on correct vehicle, echoes version',
    () async {
      final record = await api.read(7);
      expect(record?.actions, {'receive'});
      expect(request?.path, '/api/v1/traveler/service-ops/7');
      await api.apply(7, 'v1', 'receive', '');
      expect(request?.method, 'POST');
      expect(request?.data, {
        'action': 'receive',
        'version': 'v1',
        'note': '',
        'amount': 0,
      });
    },
  );
  test('empty record, malformed response and cross-booking response', () async {
    response = [
      {...row, 'state': null},
    ];
    expect(await api.read(7), isNull);
    response = [row];
    await expectLater(api.read(8), throwsA(isA<Failure>()));
    response = [
      {...row, 'version': ''},
    ];
    await expectLater(api.read(7), throwsA(isA<Failure>()));
  });
  test('missing settlement numbers must not be presented as zero', () async {
    for (final stage in ['Refund', 'Condition', 'Payment']) {
      response = [
        {
          ...row,
          'state': {'stage': stage, 'security': 500000, 'entries': []},
        },
      ];
      await expectLater(api.read(7), throwsA(isA<Failure>()));
    }
  });
  test(
    'shows deduction and late fee from the server without recalculating the bill',
    () async {
      response = [
        {
          ...row,
          'actions': ['agree', 'dispute'],
          'state': {
            'stage': 'Condition',
            'security': 500000,
            'deduction': 90000,
            'bill': 90000,
            'added': 0,
            'lateFee': 40000,
            'entries': [],
            'lines': [
              {'name': 'Phí trả trễ', 'quantity': 1, 'total': 40000},
            ],
          },
        },
      ];
      final result = await api.read(7);
      expect(result?.refundable, 410000);
      expect(result?.lines.single.total, 40000);
    },
  );
  test('missing or inaccessible record reveals no owner', () async {
    for (final code in [403, 404]) {
      status = code;
      await expectLater(
        api.read(7),
        throwsA(
          isA<Failure>().having(
            (e) => e.message,
            'message',
            contains('không có quyền xem'),
          ),
        ),
      );
    }
  });
  test('stale version fails explicitly', () async {
    status = 409;
    await expectLater(
      api.apply(7, 'v1', 'receive', ''),
      throwsA(isA<ConflictFailure>()),
    );
  });
}
