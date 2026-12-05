import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';

abstract interface class LocationShareRepository {
  Future<LocationShareReceipt> share({
    required ChatThreadRef conversation,
    required double latitude,
    required double longitude,
    required String clientRequestId,
  });

  Future<LocationShareSnapshot> snapshot(String shareId);

  Future<List<ChatThreadRef>> getActiveSessions();

  Future<ConversationLocationSetting> getSetting(ChatThreadRef conversation);

  Future<ConversationLocationSetting> updateSetting(
    ChatThreadRef conversation,
    bool enabled,
  );

  Future<List<ConversationLocation>> getLocations(ChatThreadRef conversation);

  Future<void> publish(
    ChatThreadRef conversation,
    DeviceGroupLocation location,
    String sessionVersion,
  );

  Future<void> clear(ChatThreadRef conversation);
}
