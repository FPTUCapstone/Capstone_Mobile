import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/push/chat_push_hint.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/mapbox_static_map.dart';

void main() {
  const validUuid = '123e4567-e89b-12d3-a456-426614174000';

  group('locationShareId', () {
    test('matches exact marker only', () {
      expect(locationShareId('tripmate:location-share:$validUuid'), validUuid);
      expect(
        locationShareId('Hello tripmate:location-share:$validUuid'),
        isNull,
      );
      expect(
        locationShareId('tripmate:location-share:$validUuid extra'),
        isNull,
      );
      expect(locationShareId('tripmate:location-share:not-a-uuid'), isNull);
    });
  });

  group('formatChatMessagePreview', () {
    test('translates itinerary and location share markers', () {
      expect(
        formatChatMessagePreview('tripmate:itinerary-share:$validUuid'),
        'Đã chia sẻ lịch trình',
      );
      expect(
        formatChatMessagePreview('tripmate:location-share:$validUuid'),
        'Đã chia sẻ vị trí trực tiếp',
      );
      expect(
        formatChatMessagePreview('Hẹn nhau ở cầu Rồng'),
        'Hẹn nhau ở cầu Rồng',
      );
      expect(formatChatMessagePreview(null), 'Chưa có tin nhắn');
    });
  });

  group('buildMapboxStaticMapUrl', () {
    test('builds valid static image URI for pk token', () {
      final uri = buildMapboxStaticMapUrl(
        latitude: 16.0544,
        longitude: 108.2022,
        accessToken: 'pk.test_token_123',
      );
      expect(uri, isNotNull);
      expect(uri!.host, 'api.mapbox.com');
      expect(uri.path, contains('108.202200,16.054400'));
      expect(uri.queryParameters['access_token'], 'pk.test_token_123');
    });

    test('returns null for missing or secret token or invalid coords', () {
      expect(
        buildMapboxStaticMapUrl(
          latitude: 16.0544,
          longitude: 108.2022,
          accessToken: null,
        ),
        isNull,
      );
      expect(
        buildMapboxStaticMapUrl(
          latitude: 16.0544,
          longitude: 108.2022,
          accessToken: 'sk.secret',
        ),
        isNull,
      );
      expect(
        buildMapboxStaticMapUrl(
          latitude: 95,
          longitude: 108.2022,
          accessToken: 'pk.valid',
        ),
        isNull,
      );
    });
  });

  group('ChatPushHint', () {
    test('parses valid direct and group chat payloads', () {
      final direct = ChatPushHint.tryParse({
        'type': 'chat_message',
        'conversationKind': 'direct',
        'conversationId': '15',
        'messageId': '99',
        'senderName': 'Linh',
        'conversationTitle': '',
        'preview': 'Tới chưa bạn?',
      }, opened: true);
      expect(direct, isNotNull);
      expect(
        direct!.thread,
        const ChatThreadRef(kind: ChatKind.direct, id: 15),
      );
      expect(direct.notificationTitle, 'Linh');
      expect(direct.notificationBody, 'Tới chưa bạn?');

      final group = ChatPushHint.tryParse({
        'type': 'chat_message',
        'conversationKind': 'travel_group',
        'conversationId': '8',
        'messageId': '100',
        'senderName': 'Linh',
        'conversationTitle': 'Đà Nẵng Team',
        'preview': 'Đã chia sẻ vị trí trực tiếp',
      }, opened: false);
      expect(group, isNotNull);
      expect(group!.thread, const ChatThreadRef(kind: ChatKind.group, id: 8));
      expect(group.notificationTitle, 'Đà Nẵng Team');
      expect(group.notificationBody, 'Linh: Đã chia sẻ vị trí trực tiếp');
    });

    test('ignores non-chat payloads', () {
      expect(
        ChatPushHint.tryParse({'type': 'TripAlert'}, opened: false),
        isNull,
      );
    });
  });
}
