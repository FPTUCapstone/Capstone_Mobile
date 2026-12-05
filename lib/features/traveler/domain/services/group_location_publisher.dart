import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';

abstract interface class GroupLocationPublisher {
  Future<void> restoreActiveGroups();
  Future<bool> ensurePermission({bool request = false});
  Future<DeviceGroupLocation> currentPosition();
  Future<void> start(int groupId);
  Future<void> stop(int groupId);
  Future<void> startConversation(ChatThreadRef conversation);
  Future<void> stopConversation(ChatThreadRef conversation);
  Future<void> suspend();
  Future<void> pauseForPermission();
  Future<void> resume();
  Future<void> stopAll();
  Future<bool> openSettings();
}
