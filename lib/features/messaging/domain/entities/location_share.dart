import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';

/// Only an entire normal text message with this marker is a live location card.
String? locationShareId(String content) {
  final match = RegExp(
    r'^tripmate:location-share:([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})$',
  ).firstMatch(content);
  return match != null && match.end == content.length ? match.group(1) : null;
}

/// Converts internal share markers into human-readable Vietnamese previews
/// used consistently for thread subtitles, thread search, and message search.
String formatChatMessagePreview(
  String? rawContent, {
  String fallback = 'Chưa có tin nhắn',
}) {
  if (rawContent == null || rawContent.isEmpty) return fallback;
  if (RegExp(
    r'^tripmate:chat-image:[a-fA-F0-9-]{36}(,[a-fA-F0-9-]{36}){0,4}$',
  ).hasMatch(rawContent)) {
    return 'Đã gửi ảnh';
  }
  if (itineraryShareId(rawContent) != null) return 'Đã chia sẻ lịch trình';
  if (locationShareId(rawContent) != null) return 'Đã chia sẻ vị trí trực tiếp';
  return rawContent;
}

String conversationKindApiName(ChatKind kind) => switch (kind) {
  ChatKind.group => 'travel_group',
  ChatKind.chatGroup => 'chat_group',
  ChatKind.direct => 'direct',
};

ChatKind? parseConversationKindApiName(String? value) => switch (value) {
  'travel_group' => ChatKind.group,
  'chat_group' => ChatKind.chatGroup,
  'direct' => ChatKind.direct,
  _ => null,
};

final class LocationShareReceipt extends Equatable {
  const LocationShareReceipt({
    required this.shareId,
    required this.messageId,
    this.sessionVersion,
  });

  final String shareId;
  final int messageId;
  final String? sessionVersion;

  @override
  List<Object?> get props => [shareId, messageId, sessionVersion];
}

final class LocationShareSnapshot extends Equatable {
  const LocationShareSnapshot({
    required this.shareId,
    required this.conversation,
    required this.senderUserId,
    required this.senderName,
    required this.latitude,
    required this.longitude,
    required this.sharedAtUtc,
    required this.isActive,
  });

  final String shareId;
  final ChatThreadRef conversation;
  final int senderUserId;
  final String senderName;
  final double latitude;
  final double longitude;
  final DateTime sharedAtUtc;
  final bool isActive;

  @override
  List<Object?> get props => [
    shareId,
    conversation,
    senderUserId,
    senderName,
    latitude,
    longitude,
    sharedAtUtc,
    isActive,
  ];
}

final class ConversationLocationSetting extends Equatable {
  const ConversationLocationSetting({
    required this.conversation,
    required this.enabled,
    this.updatedAtUtc,
    this.sessionVersion,
  });

  final ChatThreadRef conversation;
  final bool enabled;
  final DateTime? updatedAtUtc;
  final String? sessionVersion;

  @override
  List<Object?> get props => [
    conversation,
    enabled,
    updatedAtUtc,
    sessionVersion,
  ];
}

final class ConversationLocation extends Equatable {
  const ConversationLocation({
    required this.userId,
    required this.displayName,
    required this.latitude,
    required this.longitude,
    required this.recordedAtUtc,
  });

  final int userId;
  final String displayName;
  final double latitude;
  final double longitude;
  final DateTime recordedAtUtc;

  @override
  List<Object?> get props => [
    userId,
    displayName,
    latitude,
    longitude,
    recordedAtUtc,
  ];
}
