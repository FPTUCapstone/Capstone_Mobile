import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_changes_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_changes.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_changes_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_changes_page.dart';

void main() {
  final start = DateTime.utc(2099, 2, 4, 7);
  final end = DateTime.utc(2099, 2, 6, 5);
  const terms = {
    'code': 'T1',
    'securityPerUnit': 100000,
    'policy': {'perHour': 50000, 'graceMinutes': 15, 'cap': 150000},
  };
  late Map<String, dynamic> row;
  late ServiceChangesCubit cubit;
  final requests = <RequestOptions>[];
  var conflict = false;
  setUp(() {
    requests.clear();
    conflict = false;
    row = {
      'id': 7,
      'category': 'Hotel',
      'version': 'v1',
      'serviceId': 4,
      'quantity': 2,
      'guests': 3,
      'startsAt': start.toIso8601String(),
      'endsAt': end.toIso8601String(),
      'serviceName': 'Phòng đôi',
      'totalPrice': 1000000,
      'netPrepaid': 100000,
      'mode': 'any',
      'options': [
        {
          'id': 4,
          'name': 'Phòng đôi',
          'priceAmount': 250000,
          'priceUnit': 'PerNight',
          'terms': terms,
        },
      ],
      'changes': [],
    };
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          requests.add(r);
          if (r.method == 'POST' && conflict) {
            row['version'] = 'v2';
            h.reject(
              DioException.badResponse(
                statusCode: 409,
                requestOptions: r,
                response: Response(requestOptions: r, statusCode: 409),
              ),
            );
            return;
          }
          h.resolve(Response(requestOptions: r, statusCode: 200, data: row));
        },
      ),
    );
    cubit = ServiceChangesCubit(ServiceChanges(ServiceChangesApi(dio)), 7);
  });
  tearDown(() => cubit.close());
  ChangeDraft draft({int? guests = 4, int quantity = 2, DateTime? until}) => (
    start: start,
    end: until ?? end,
    quantity: quantity,
    serviceId: 4,
    guests: guests,
    note: '  Test  ',
  );
  void pending() {
    row['mode'] = null;
    row['changes'] = [
      {
        'actions': ['accept', 'reject', 'withdraw'],
        'change': {
          'id': 2,
          'by': 'provider',
          'status': 'Pending',
          'expiresAt': start.toIso8601String(),
          'start': start.toIso8601String(),
          'end': end.toIso8601String(),
          'oldStart': start.toIso8601String(),
          'oldEnd': end.toIso8601String(),
          'oldQuantity': 2,
          'quantity': 2,
          'oldGuests': 3,
          'guests': 4,
          'oldServiceId': 4,
          'serviceId': 4,
          'serviceName': 'Phòng đôi',
          'amount': 1200000,
          'oldAmount': 1000000,
          'terms': terms,
        },
      },
    ];
  }

  test(
    'changing rooms sends the displayed rate and reloads a new price without resubmitting',
    () async {
      final alternate = <String, Object>{
        'id': 5,
        'name': 'Phòng gia đình',
        'priceAmount': 450000,
        'priceUnit': 'PerNight',
        'terms': terms,
      };
      (row['options'] as List).add(alternate);
      await cubit.load();
      final shown = cubit.state.view!;
      alternate['priceAmount'] = 490000;
      conflict = true;
      await cubit.propose(shown, (
        start: start,
        end: end,
        quantity: 2,
        serviceId: 5,
        guests: 3,
        note: 'Đổi phòng',
      ));
      expect(requests.map((r) => r.method), ['GET', 'POST', 'GET']);
      final sent = requests[1].data as Map;
      expect(sent['expectedPriceAmount'], 450000);
      expect(sent['expectedPriceUnit'], 'PerNight');
      expect(sent['expectedTerms'], 'T1');
      expect(sent.containsKey('amount'), isFalse);
      expect(cubit.state.view!.options.last.price, 490000);
      expect(cubit.state.view!.current.serviceId, 4);
      expect(cubit.state.message, contains('giá'));
    },
  );
  test(
    'hotel guests can change without changing rooms or overriding price',
    () async {
      await cubit.load();
      final view = cubit.state.view!;
      await cubit.propose(view, draft(guests: 51));
      expect(requests, hasLength(1));
      await cubit.propose(view, draft());
      expect(requests.last.path, '/api/v1/traveler/service-ops/7/changes');
      expect(requests.last.data, {
        'startsAt': start.toIso8601String(),
        'endsAt': end.toIso8601String(),
        'serviceId': 4,
        'quantity': 2,
        'guests': 4,
        'note': 'Test',
        'version': 'v1',
        'expectedTerms': 'T1',
      });
    },
  );
  test(
    'vehicle extension locks all fields except end and rejects shortening',
    () async {
      row.addAll({'category': 'Vehicle', 'mode': 'extend', 'guests': null});
      await cubit.load();
      final view = cubit.state.view!;
      final until = end.add(const Duration(hours: 2));
      await cubit.propose(view, draft(guests: null, quantity: 1, until: until));
      await cubit.propose(
        view,
        draft(guests: null, until: end.subtract(const Duration(hours: 1))),
      );
      expect(requests, hasLength(1));
      await cubit.propose(view, draft(guests: null, until: until));
      expect(requests.last.data['endsAt'], until.toIso8601String());
      expect(requests.last.data['guests'], isNull);
    },
  );
  test('restaurant without an end can move the start and party size', () async {
    row.addAll({'category': 'Restaurant', 'guests': null, 'endsAt': null});
    await cubit.load();
    await cubit.propose(cubit.state.view!, (
      start: start.add(const Duration(hours: 2)),
      end: null,
      quantity: 5,
      serviceId: 4,
      guests: null,
      note: '',
    ));
    expect(requests.last.data['quantity'], 5);
    expect(requests.last.data['endsAt'], isNull);
  });
  test('conflict reloads, refuses stale dialogs and double taps', () async {
    pending();
    conflict = true;
    await cubit.load();
    final view = cubit.state.view!;
    await cubit.decide(view, 2, 'withdraw', '');
    await Future.wait([
      cubit.decide(view, 2, 'accept', ''),
      cubit.decide(view, 2, 'accept', ''),
    ]);
    await cubit.decide(view, 2, 'reject', '');
    expect(requests.map((e) => e.method), ['GET', 'POST', 'GET']);
    expect(requests[1].path, '/api/v1/traveler/service-ops/7/changes/2');
    expect(requests[1].data['version'], 'v1');
    expect(cubit.state.view!.version, 'v2');
    expect(cubit.state.message, isNotNull);
  });
  test('wrong booking or missing price blocks settlement', () async {
    pending();
    row['id'] = 87;
    await cubit.load();
    expect(cubit.state.view, isNull);
    row['id'] = 7;
    row['changes'][0]['change'].remove('amount');
    await cubit.load();
    expect(cubit.state.view, isNull);
  });
  test('traveler may only withdraw their own pending proposal', () async {
    pending();
    final change = row['changes'][0]['change'];
    change['by'] = 'traveler';
    await cubit.load();
    final view = cubit.state.view!;
    expect(view.changes.single.actions, {'withdraw'});
    await cubit.decide(view, 2, 'withdraw', '  Đổi kế hoạch  ');
    expect(requests.last.data['reason'], 'Đổi kế hoạch');
    change['status'] = 'Expired';
    await cubit.load();
    expect(cubit.state.view!.changes.single.actions, isEmpty);
  });
  testWidgets('shows the selected room rate with its billing unit', (
    tester,
  ) async {
    (row['options'] as List).add({
      'id': 5,
      'name': 'Phòng gia đình',
      'priceAmount': 450000,
      'priceUnit': 'PerNight',
      'terms': terms,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceChangesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đề xuất thay đổi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phòng đôi · Đã đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Phòng gia đình ·').last);
    await tester.pumpAndSettle();
    expect(find.text('Đơn giá mới: 450.000 ₫/đêm'), findsOneWidget);
  });

  testWidgets('hotel proposal keeps room count when changing guests', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceChangesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đề xuất thay đổi'));
    await tester.pumpAndSettle();
    final guests = find.byType(TextFormField).last;
    await tester.enterText(guests, '51');
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Gửi đề xuất');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.enterText(guests, '5');
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(requests.last.data['guests'], 5);
    expect(requests.last.data['quantity'], 2);
  });
  for (final extension in [true, false]) {
    testWidgets(
      'separates extension charges from an unchanged on-site balance ($extension)',
      (tester) async {
        pending();
        final c = row['changes'][0]['change'];
        c['status'] = 'Accepted';
        c['extension'] = extension;
        c['oldAmount'] = extension ? 1000000 : 1200000;
        c['due'] = extension ? 200000 : 1200000;
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider.value(
              value: cubit,
              child: const ServiceChangesPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final label = extension
            ? 'Phí gia hạn tại chỗ: 200.000 ₫.'
            : 'Còn phải trả tại chỗ khi áp dụng: 1.200.000 ₫.';
        await tester.scrollUntilVisible(find.text(label), 160, maxScrolls: 6);
        expect(find.text(label), findsOneWidget);
        expect(find.textContaining('Thanh toán thêm'), findsNothing);
      },
    );
  }
  testWidgets('provider offer shows terms before explicit confirmation', (
    tester,
  ) async {
    pending();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceChangesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final action = find.text('Đồng ý thay đổi');
    await tester.scrollUntilVisible(action, 160);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.textContaining('200.000 ₫'), findsWidgets);
    expect(find.textContaining('15 phút'), findsWidgets);
    expect(requests, hasLength(1));
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(requests.last.data['decision'], 'accept');
  });
}
