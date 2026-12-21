import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_followup_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_followup_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_followup_panel.dart';

void main() {
  const suggested = {
    'id': 7,
    'status': 'Rejected',
    'estimatedAmount': 200000,
    'suggestedAmount': 240000,
    'startsAt': '2099-04-10T10:00:00Z',
    'endsAt': '2099-04-10T12:00:00Z',
    'suggestedStartAtUtc': '2099-04-11T10:00:00Z',
    'suggestionValidUntilUtc': '2099-04-11T08:00:00Z',
  };
  const pending = {
    'id': 7,
    'refundStatus': 'Pending',
    'refundAmount': 400000,
    'refundSettled': 200000,
    'refundReported': 150000,
    'refundVersion': 'abc',
    'refundReference': 'TX7',
  };
  late Dio dio;
  late ServiceFollowup service;
  late List<RequestOptions> requests;
  Object result = true;
  setUp(() {
    requests = [];
    result = true;
    dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, h) {
            requests.add(r);
            if (result == 409) {
              h.reject(
                DioException.badResponse(
                  statusCode: 409,
                  requestOptions: r,
                  response: Response(requestOptions: r, statusCode: 409),
                ),
              );
            } else {
              h.resolve(
                Response(requestOptions: r, data: result, statusCode: 200),
              );
            }
          },
        ),
      );
    service = ServiceFollowup(ServiceFollowupApi(dio));
  });
  tearDown(() => dio.close());
  ServiceFollowupCubit create(Map<String, dynamic> json, {int id = 7}) {
    final c = ServiceFollowupCubit(
      service,
      id,
      ServiceFollowupApi.parse(json)!,
    );
    addTearDown(c.close);
    return c;
  }

  test(
    'accept sends the quoted amount once, opens new booking, retains retry key',
    () async {
      result = {'id': 8};
      final c = create(suggested);
      await Future.wait([
        c.submit(FollowupAction.accept),
        c.submit(FollowupAction.accept),
      ]);
      expect(c.state.newBookingId, 8);
      expect(
        requests.single.path,
        '/api/v1/traveler/service-booking-requests/7/suggestion/accept',
      );
      expect(requests.single.queryParameters['expectedAmount'], 240000);
      final key = requests.single.headers['Idempotency-Key'];
      expect(key, isNotEmpty);
      await create(suggested).submit(FollowupAction.accept);
      expect(requests.last.headers['Idempotency-Key'], key);
    },
  );
  test('decline never redirects or sends expectedAmount', () async {
    result = {'id': 7};
    final c = create(suggested);
    await c.submit(FollowupAction.decline);
    expect(c.state.newBookingId, isNull);
    expect(requests.single.path, endsWith('/suggestion/decline'));
    expect(requests.single.queryParameters, isEmpty);
  });
  test(
    'refuses mismatched booking, expired proposal and missing amount',
    () async {
      await create(suggested, id: 8).submit(FollowupAction.accept);
      await create({
        ...suggested,
        'suggestionValidUntilUtc': '2020-01-01T00:00:00Z',
      }).submit(FollowupAction.accept);
      await create({
        ...suggested,
        'suggestedAmount': null,
      }).submit(FollowupAction.accept);
      expect(requests, isEmpty);
    },
  );
  test('stale refund cannot be sent twice and requires reload', () async {
    result = 409;
    final c = create(pending);
    await c.submit(FollowupAction.dispute);
    await c.submit(FollowupAction.received);
    expect(c.state.failure, isA<ConflictFailure>());
    expect(requests.single.path, endsWith('/7/refund-review'));
    expect(requests.single.data, {'decision': 'dispute', 'version': 'abc'});
  });
  test(
    'disputed, completed, unversioned or inconsistent payments block unsafe actions',
    () async {
      await create({
        ...pending,
        'refundDisputedAt': '2026-01-01T00:00:00Z',
      }).submit(FollowupAction.dispute);
      for (final override in <Map<String, dynamic>>[
        {'refundStatus': 'Completed'},
        {'refundVersion': null},
        {'refundReported': 0},
        {'refundReported': 200001},
      ]) {
        await create({...pending, ...override}).submit(FollowupAction.received);
      }
      expect(requests, isEmpty);
    },
  );
  testWidgets(
    'accept compares old and new price and opens only the returned booking',
    (tester) async {
      int? opened;
      result = {'id': 10};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BlocProvider.value(
                value: create(suggested),
                child: ServiceFollowupPanel(
                  onChanged: (id) {
                    opened = id;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('+40.000 ₫'), findsOneWidget);
      await tester.tap(find.text('Đồng ý và tạo đơn mới'));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(opened, 10);
    },
  );
  testWidgets(
    'refund receipt confirmation is only for the reported partial payment',
    (tester) async {
      var refreshed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BlocProvider.value(
                value: create(pending),
                child: ServiceFollowupPanel(
                  onChanged: (id) {
                    refreshed = true;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('TX7'), findsOneWidget);
      expect(find.textContaining('200.000 ₫'), findsWidgets);
      await tester.tap(find.text('Đã nhận 150.000 ₫'));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(requests.single.data, {'decision': 'received', 'version': 'abc'});
      expect(refreshed, isTrue);
    },
  );
}
