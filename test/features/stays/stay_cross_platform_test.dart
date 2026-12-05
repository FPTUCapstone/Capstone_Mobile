import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/router/notification_destinations.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/notifications/data/repositories/in_app_notification_repository_impl.dart';
import 'package:trip_mate_mobile/features/stays/data/stay_api.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_cubits.dart';

void main() {
  final input = Platform.environment['TM77_MOBILE_FIXTURE'];
  test(
    'reads and writes cross-platform stay requests through the live API',
    () async {
      final fixture = jsonDecode(input!) as Map<String, dynamic>;
      final origin = Uri.parse(fixture['origin'] as String);
      expect(origin.host, '127.0.0.1');
      final storage = _Storage(fixture['token'] as String);
      final client = DioClient(
        config: AppConfig(
          environment: Environment.production,
          apiBaseUrl: origin,
        ),
        secureStorage: storage,
      );
      addTearDown(() => client.dio.close(force: true));
      final api = StayApi(client, storage);
      final itineraryId = fixture['itineraryId'] as int;
      final webId = fixture['webId'] as int;
      if (fixture['phase'] == 'submit') {
        final poiId = fixture['poiId'] as int;
        expect((await api.facility(poiId)).acceptingRequests, isTrue);
        final web = (await api.inquiries(
          itineraryId: itineraryId,
        )).singleWhere((request) => request.id == webId);
        expect(web.status, StayInquiryStatus.sent);
        expect(web.note, 'TM77-FROM-WEB');
        final cubit = StayDetailCubit(api, poiId);
        addTearDown(cubit.close);
        await cubit.load();
        await cubit.submit(
          StayInquiryDraft(
            poiId: poiId,
            itineraryId: itineraryId,
            arrival: DateTime.parse(fixture['arrival'] as String),
            departure: DateTime.parse(fixture['departure'] as String),
            guests: 3,
            contactName: 'TM77 Mobile',
            contact: 'mobile@example.test',
            note: 'TM77-FROM-MOBILE',
          ),
        );
        final receipt = cubit.state.receipt;
        expect(receipt, isNotNull, reason: cubit.state.submitError);
        expect(receipt!.status, StayInquiryStatus.sent);
        // Printed only to the local test runner for ID comparison on Web.
        // ignore: avoid_print
        print('TM77_MOBILE_ID=${receipt.id}');
      } else {
        final mobileId = fixture['mobileId'] as int;
        final saved = await api.inquiries(itineraryId: itineraryId);
        expect(
          saved.singleWhere((item) => item.id == webId).status,
          StayInquiryStatus.replied,
        );
        expect(
          (await api.inquiry(mobileId)).status,
          StayInquiryStatus.declined,
        );
        final inbox = InAppNotificationRepositoryImpl(dioClient: client);
        final items = (await inbox.getInbox()).items;
        for (final id in [webId, mobileId]) {
          final entry = items.singleWhere(
            (item) =>
                item.relatedEntityType == 'StayInquiry' &&
                item.relatedEntityId == id,
          );
          expect(entry.type, 'StayInquiryResponded');
          expect(
            travelerNotificationDestination(entry),
            AppRoutes.stayInquiry(id),
          );
          await inbox.markRead(entry.id);
        }
      }
    },
    skip: input == null
        ? 'Run the Backend cross-platform acceptance test to supply a local fixture.'
        : false,
  );
}

final class _Storage implements SecureStorageService {
  _Storage(String token) : _values = {AppConstants.accessTokenKey: token};

  final Map<String, String> _values;

  @override
  Future<String?> read(String key) async => _values[key];
  @override
  Future<void> write(String key, String value) async => _values[key] = value;
  @override
  Future<void> delete(String key) async => _values.remove(key);
  @override
  Future<void> deleteAll() async => _values.clear();
}
