import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/notification_destinations.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/commercial_booking_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_changes_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_followup_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_operations_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_changes.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_operations.dart';
import 'package:trip_mate_mobile/features/notifications/data/repositories/in_app_notification_repository_impl.dart';
import 'package:trip_mate_mobile/features/stays/data/stay_api.dart';
import 'package:uuid/uuid.dart';

// Uses only the disposable NextServiceHostTests fixture on loopback.
class _Store implements SecureStorageService {
  final data = <String, String>{};
  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }

  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    data.clear();
  }
}

Future<void> fixture(String command) async {
  final dir = Platform.environment['TRIPMATE_NEXT_FIXTURE']!;
  final key = const Uuid().v4();
  final request = File('$dir/request.tmp');
  await request.writeAsString('$command,$key');
  await request.rename('$dir/request');
  for (var i = 0; i < 100; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final ack = File('$dir/ack');
    if (await ack.exists() && await ack.readAsString() == key) return;
  }
  fail('Fixture did not acknowledge $command');
}

void main() {
  for (final category in ['Hotel', 'Restaurant']) {
    test('$category from reservation to closure', () async {
      const base = 'http://127.0.0.1:5317';
      final dir = Platform.environment['TRIPMATE_NEXT_FIXTURE']!;
      final rows =
          jsonDecode(await File('$dir/fixture.json').readAsString()) as List;
      final row = rows.singleWhere((r) => r['category'] == category);
      final service = row['service'];
      final day = DateTime.parse(
        row['day'] as String,
      ).add(const Duration(days: 4));
      String date(DateTime d) => d.toIso8601String().substring(0, 10);
      final provider = Dio(BaseOptions(baseUrl: base));
      addTearDown(() => provider.close(force: true));
      Future<String> token(String role, String path) async {
        final result = await provider.post(
          '/api/v1/auth/$path',
          data: {
            'email': '${category.toLowerCase()}-$role-request@example.test',
            'password': Platform.environment['NEXT_UAT_PASSWORD']!,
          },
        );
        return result.data['data']['accessToken'] as String;
      }

      final storage = _Store();
      await storage.write(
        AppConstants.accessTokenKey,
        await token('traveler', 'login'),
      );
      provider.options.headers['Authorization'] =
          'Bearer ${await token('provider', 'web/login')}';
      final client = DioClient(
        config: AppConfig(
          environment: Environment.development,
          apiBaseUrl: Uri.parse(base),
        ),
        secureStorage: storage,
      );
      addTearDown(() => client.dio.close(force: true));
      final mobile = client.dio;
      final api = CommercialBookingApi(client, storage);
      final operations = ServiceOperations(ServiceOperationsApi(mobile));
      final stays = StayApi(client, storage);
      Options key() => Options(headers: {'Idempotency-Key': const Uuid().v4()});
      await fixture('PayAtVenue,$service,${date(day)}');
      late int id;
      if (category == 'Hotel') {
        await fixture('terms,$service,enable');
        final inquiry =
            (await mobile.post(
                  '/api/v1/traveler/stay-inquiries',
                  options: key(),
                  data: {
                    'poiId': row['poi'],
                    'arrival': date(day),
                    'departure': date(day.add(const Duration(days: 2))),
                    'guests': 2,
                    'contactName': 'Mai UAT',
                    'contact': '0905123456',
                  },
                )).data['id']
                as int;
        await provider.post(
          '/api/v1/provider/stay-inquiries/$inquiry/offers',
          data: {'serviceId': service, 'quantity': 1, 'totalPrice': 800000},
        );
        final offer = (await stays.inquiry(inquiry)).offer!;
        expect(offer.terms!.securityPerRoom, 300000);
        await expectLater(
          stays.acceptOffer(offer.id, terms: '0-0-0-0'),
          throwsA(isA<ConflictFailure>()),
        );
        await stays.acceptOffer(offer.id, terms: offer.terms!.code);
        id = (await stays.inquiry(inquiry)).offer!.bookingId!;
        final changes = ServiceChanges(ServiceChangesApi(mobile));
        await fixture('addroom,$service,490000');
        final roomId = int.parse(await File('$dir/reply').readAsString());
        final view = await changes.read(id);
        expect(view.current.guests, 2);
        final room = view.options.singleWhere((o) => o.id == roomId);
        expect(room.price, 490000);
        final stale = await mobile.post(
          '/api/v1/traveler/service-ops/$id/changes',
          options: Options(validateStatus: (code) => code == 409),
          data: {
            'version': view.version,
            'serviceId': roomId,
            'startsAt': view.current.start.toUtc().toIso8601String(),
            'endsAt': view.current.end!.toUtc().toIso8601String(),
            'quantity': 1,
            'guests': 2,
            'expectedTerms': ?room.terms?.code,
            'expectedPriceAmount': 450000,
            'expectedPriceUnit': room.unit,
            'note': 'Đổi phòng theo đơn giá cũ',
          },
        );
        expect(stale.statusCode, 409);
        final unchanged = await changes.read(id);
        expect(unchanged.changes, isEmpty);
        expect(unchanged.current.serviceId, service);
        expect(unchanged.version, view.version);
        final pending = await changes.propose(view, (
          start: view.current.start,
          end: view.current.end,
          serviceId: view.current.serviceId,
          quantity: 1,
          guests: 1,
          note: 'Thay đổi số khách',
        ));
        final path = '/api/v1/provider/service-ops/$id/changes';
        final other = (await provider.get(path)).data;
        await provider.post(
          '$path/${pending.changes.single.id}',
          data: {'version': other['version'], 'decision': 'accept'},
        );
        final updated = await api.requestById(id);
        expect(updated.slip!.guests, 1);
        expect(updated.estimatedAmount, 800000);
        expect(updated.slip!.security, 300000);
      } else {
        id =
            (await mobile.post(
                  '/api/v1/traveler/service-booking-requests',
                  options: key(),
                  data: {
                    'serviceId': service,
                    'startsAt': '${date(day)}T05:00:00Z',
                    'endsAt': '${date(day)}T07:00:00Z',
                    'quantity': 2,
                    'contactName': 'Mai UAT',
                    'contactPhone': '0905123456',
                    'contactEmail': 'mai@example.test',
                  },
                )).data['id']
                as int;
        final path = '/api/v1/provider/service-booking-requests/$id';
        final detail = (await provider.get(path)).data;
        await provider.post(
          '$path/decision',
          options: key(),
          data: {'decision': 'Confirmed', 'rowVersion': detail['rowVersion']},
        );
      }
      await fixture('arrival,$id,');
      Future<ServiceRecord> act(String action, num amount) async {
        final path = '/api/v1/provider/service-ops/$id';
        final data = ((await provider.get(path)).data as List).single;
        expect(data['actions'], contains(action));
        await provider.post(
          path,
          data: {
            'action': action,
            'version': data['version'],
            'amount': amount,
            'note': 'Đã kiểm tra cùng khách tại quầy',
          },
        );
        return (await operations.read(id))!;
      }

      if (category == 'Hotel') {
        final receipt = await act('start', 1100000);
        expect(receipt.guests, 1);
        await operations.submit(receipt, 'receive', '');
        await fixture('minuteslate,$id,85');
        final condition = await act('finish', 0);
        expect(condition.lateFee, 100000);
        expect(condition.refundable, 200000);
        await operations.submit(condition, 'agree', '');
        final repaid = await act('repay', 200000);
        await operations.submit(repaid, 'received', '');
      } else {
        expect((await act('seat', 0)).stage, 'Seated');
        final bill = await act('bill', 400000);
        expect(bill.estimatedDue, 400000);
        expect(bill.security, 0);
        await operations.submit(bill, 'agree', '');
        await act('collect', 400000);
      }
      expect((await operations.read(id))!.stage, 'Closed');
      expect((await api.requestById(id)).status, 'Completed');
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
  test(
    'reschedule, provider approval, suggested replacement and guarded cancellation',
    () async {
      final id = int.parse(Platform.environment['UAT_RECORD_ID']!);
      final suggested = int.parse(Platform.environment['UAT_SUGGESTION_ID']!);
      const base = 'http://127.0.0.1:5317';
      final provider = Dio(BaseOptions(baseUrl: base));
      addTearDown(() => provider.close(force: true));
      Future<String> login(String role, String path) async {
        final r = await provider.post(
          '/api/v1/auth/$path',
          data: {
            'email': 'vehicle-$role-request@example.test',
            'password': Platform.environment['NEXT_UAT_PASSWORD']!,
          },
        );
        return r.data['data']['accessToken'] as String;
      }

      final storage = _Store();
      await storage.write(
        AppConstants.accessTokenKey,
        await login('traveler', 'login'),
      );
      provider.options.headers['Authorization'] =
          'Bearer ${await login('provider', 'web/login')}';
      final client = DioClient(
        config: AppConfig(
          environment: Environment.development,
          apiBaseUrl: Uri.parse(base),
        ),
        secureStorage: storage,
      );
      addTearDown(() => client.dio.close(force: true));
      final api = CommercialBookingApi(client, storage);
      final changes = ServiceChanges(ServiceChangesApi(client.dio));
      final original = await api.requestById(id);
      expect(original.hasServiceUse, isTrue);
      expect(original.slip?.security, 500000);
      final v = await changes.read(id);
      expect(v.mode, 'any');
      final draft = (
        start: v.current.start.add(const Duration(days: 1)),
        end: v.current.end!.add(const Duration(days: 1)),
        serviceId: v.current.serviceId,
        quantity: v.current.quantity,
        guests: null as int?,
        note: 'Đổi lịch nhận xe',
      );
      final pending = await changes.propose(v, draft);
      expect(pending.changes.single.actions, {'withdraw'});
      expect((await api.requestById(id)).startsAt, original.startsAt);
      final path = '/api/v1/provider/service-ops/$id/changes';
      final changeId = pending.changes.single.id;
      if (Platform.environment['UAT_PROVIDER_WEB'] == '1') {
        final dir = Platform.environment['TRIPMATE_NEXT_FIXTURE']!;
        await File('$dir/proposal.tmp').writeAsString('$id,$changeId');
        await File('$dir/proposal.tmp').rename('$dir/proposal');
        for (var i = 0; i < 240 && !await File('$dir/approved').exists(); i++) {
          if (await File('$dir/web-failed').exists()) {
            fail('Web approval failed');
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        expect(await File('$dir/approved').readAsString(), '$id,$changeId');
      } else {
        final other = (await provider.get(path)).data;
        await provider.post(
          '$path/$changeId',
          data: {'version': other['version'], 'decision': 'accept'},
        );
      }
      await expectLater(
        changes.decide(pending, changeId, 'withdraw', ''),
        throwsA(isA<ConflictFailure>()),
      );
      expect((await api.requestById(id)).startsAt, draft.start);
      expect((await changes.read(id)).changes.single.status, 'Accepted');
      final followup = ServiceFollowup(ServiceFollowupApi(client.dio));
      final offer = (await api.requestById(suggested)).followup!;
      final next = await followup.submit(offer, FollowupAction.accept);
      expect(next, isNot(suggested));
      final accepted = await api.requestById(next!);
      expect(accepted.startsAt, offer.slot!.proposed);
      expect(accepted.status, 'Confirmed');
      await expectLater(
        api.cancel(next, expectedRefund: 1),
        throwsA(isA<ConflictFailure>()),
      );
      expect((await api.requestById(next)).status, 'Confirmed');
      expect(
        await api.cancel(next, expectedRefund: accepted.cancelRefundAmount),
        0,
      );
      expect((await api.requestById(next)).status, 'Cancelled');
      // A separate prepaid booking. No external payment is opened.
      final future = original.startsAt.add(const Duration(days: 6));
      final service = v.current.serviceId;
      await fixture(
        'Full,$service,${future.toIso8601String().substring(0, 10)}',
      );
      Options key() => Options(headers: {'Idempotency-Key': const Uuid().v4()});
      final paidId =
          (await client.dio.post(
                '/api/v1/traveler/service-booking-requests',
                options: key(),
                data: {
                  'serviceId': service,
                  'startsAt': future.toIso8601String(),
                  'endsAt': future
                      .add(const Duration(hours: 5))
                      .toIso8601String(),
                  'quantity': 1,
                  'contactName': 'Mai UAT',
                  'contactPhone': '0905123456',
                  'contactEmail': 'mai@example.test',
                },
              )).data['id']
              as int;
      final providerPath = '/api/v1/provider/service-booking-requests/$paidId';
      Future<dynamic> detail() async => (await provider.get(providerPath)).data;
      await provider.post(
        '$providerPath/decision',
        options: key(),
        data: {
          'decision': 'Confirmed',
          'rowVersion': (await detail())['rowVersion'],
        },
      );
      expect((await api.requestById(paidId)).status, 'AwaitingPayment');
      await api.createPayment(paidId);
      await fixture('callback,$paidId,intime');
      final paid = await api.requestById(paidId);
      expect(paid.status, 'Confirmed');
      expect(paid.cancelRefundAmount, 200000);
      expect(
        await api.cancel(paidId, expectedRefund: paid.cancelRefundAmount),
        200000,
      );
      await provider.post(
        '$providerPath/refund-confirmation',
        options: key(),
        data: {
          'reference': 'UAT-REFUND-0001',
          'rowVersion': (await detail())['rowVersion'],
        },
      );
      final inbox = await InAppNotificationRepositoryImpl(
        dioClient: client,
      ).getInbox();
      final notification = inbox.items.firstWhere(
        (n) =>
            n.relatedEntityType == 'ServiceBooking' &&
            n.relatedEntityId == paidId,
      );
      expect(
        travelerNotificationDestination(notification),
        AppRoutes.serviceRequest(paidId),
      );
      final transfer = (await api.requestById(paidId)).followup!;
      expect(transfer.refund!.reported, 200000);
      await followup.submit(transfer, FollowupAction.received);
      final finalBooking = await api.requestById(paidId);
      expect(finalBooking.refundStatus, 'Completed');
      expect((await detail())['refundStatus'], 'Completed');
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
