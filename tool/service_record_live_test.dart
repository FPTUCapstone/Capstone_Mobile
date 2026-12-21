import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_changes_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_operations_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_changes.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_operations.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_operations_cubit.dart';

// Opt-in against NextServiceHostTests on loopback. UAT_RECORD_ID must identify
// a fresh confirmed PayAtVenue vehicle booking moved to arrival, with a
// 500,000 VND deposit. NEXT_UAT_PASSWORD belongs to that disposable host.
void main() {
  test(
    'traveler and provider settle a real vehicle record with a disputed refund',
    () => checkVehicleSettlement(
      int.parse(Platform.environment['UAT_RECORD_ID']!),
      Platform.environment['NEXT_UAT_PASSWORD']!,
    ),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

Future<void> checkVehicleSettlement(
  int id,
  String password, {
  Future<void> Function(ServiceOperationsCubit, String, String)? onScreen,
}) async {
  Future<Dio> login(String email, String path) async {
    final client = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5317/api/v1'));
    addTearDown(() => client.close(force: true));
    client.interceptors.add(
      InterceptorsWrapper(
        onError: (error, handler) {
          printOnFailure(
            '${error.requestOptions.path} HTTP ${error.response?.statusCode}',
          );
          handler.next(error);
        },
      ),
    );
    if (path.startsWith('/auth/web/')) {
      client.options.headers['Origin'] = 'http://127.0.0.1:3317';
    }
    final res = await client.post(
      path,
      data: {'email': email, 'password': password},
    );
    final token = res.data['data']['accessToken'] as String;
    client.options.headers['Authorization'] = 'Bearer $token';
    client.options.baseUrl = 'http://127.0.0.1:5317';
    return client;
  }

  final travelerClient = await login(
    'vehicle-traveler-request@example.test',
    '/auth/login',
  );
  final traveler = ServiceOperationsApi(travelerClient);
  final cubit = ServiceOperationsCubit(ServiceOperations(traveler), id);
  addTearDown(cubit.close);
  final provider = await login(
    'vehicle-provider-request@example.test',
    '/auth/web/login',
  );
  final staff = await login(
    'staff-refunds@example.test',
    '/auth/web/admin/login',
  );
  Future<void> act(
    Dio client,
    String role,
    String action,
    num amount,
    String note,
  ) async {
    final path = '/api/v1/$role/service-ops/$id';
    final row = ((await client.get(path)).data as List).single;
    expect(row['actions'], contains(action));
    await client.post(
      path,
      data: {
        'action': action,
        'note': note,
        'version': row['version'],
        'amount': amount,
      },
    );
    await cubit.load();
  }

  ServiceRecord record() {
    expect(cubit.state.record, isNotNull, reason: cubit.state.message);
    return cubit.state.record!;
  }

  Future<void> submit(String action, [String note = '']) async {
    expect(record().actions, contains(action));
    if (onScreen == null) {
      await cubit.submit(record().version, action, note);
    } else {
      await onScreen(cubit, action, note);
    }
    expect(cubit.state.message, isNull);
  }

  await cubit.load();
  final start = record();
  expect(start.stage, 'Ready');
  expect(start.security, 500000);
  await act(
    provider,
    'provider',
    'start',
    start.balance + start.security,
    'Đã giao đủ xe và giấy tờ',
  );
  final receipt = record();
  expect(receipt.stage, 'Receipt');
  expect(receipt.collected, 200000);
  expect(receipt.entries.last.action, 'start');
  expect(receipt.entries.last.amount, 700000);
  expect(receipt.collected + receipt.security, receipt.entries.last.amount);
  await submit('receive');
  expect(record().stage, 'Active');
  await expectLater(
    traveler.apply(id, receipt.version, 'receive', ''),
    throwsA(isA<ConflictFailure>()),
  );
  final changes = ServiceChanges(ServiceChangesApi(travelerClient));
  final active = await changes.read(id);
  expect(active.mode, 'extend');
  final extendedEnd = active.current.end!.add(const Duration(hours: 1));
  final pending = await changes.propose(active, (
    start: active.current.start,
    end: extendedEnd,
    serviceId: active.current.serviceId,
    quantity: active.current.quantity,
    guests: null,
    note: 'Xin trả muộn thêm một giờ',
  ));
  final path = '/api/v1/provider/service-ops/$id/changes';
  final other = (await provider.get(path)).data;
  await provider.post(
    '$path/${pending.changes.last.id}',
    data: {'version': other['version'], 'decision': 'accept'},
  );
  expect((await changes.read(id)).current.end, extendedEnd);
  await cubit.load();
  expect(record().endsAt, extendedEnd);
  await act(
    provider,
    'provider',
    'finish',
    50000,
    'Vết xước đã đối chiếu khi trả xe',
  );
  expect(record().deduction, 50000);
  await submit('agree');
  expect(record().stage, 'Repay');
  final refund = start.security - 50000;
  await act(provider, 'provider', 'repay', refund, 'UAT lần chuyển 1');
  expect(record().refundable, refund);
  await submit('dispute', 'Tôi chưa thấy khoản hoàn trong tài khoản');
  expect(record().issue, 'Refund');
  expect(record().actions, isEmpty);
  await act(
    staff,
    'admin',
    'retry',
    0,
    'Kiểm tra xác nhận giao dịch hoàn chưa thành công',
  );
  expect(record().stage, 'Repay');
  await act(provider, 'provider', 'repay', refund, 'UAT lần chuyển 2');
  await submit('received');
  await cubit.load();
  expect(record().stage, 'Closed');
  expect(record().entries.where((e) => e.action == 'received'), hasLength(1));
  final finalRow =
      ((await provider.get('/api/v1/provider/service-ops/$id')).data as List)
          .single;
  expect(finalRow['status'], 'Completed');
  expect(finalRow['version'], record().version);
}
