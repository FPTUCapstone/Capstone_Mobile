import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/data/datasources/messaging_remote_data_source.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';

final class LocationShareRepositoryImpl implements LocationShareRepository {
  const LocationShareRepositoryImpl(this._remote);

  final MessagingRemoteDataSource _remote;
  static const _path = '/api/v1/messaging/location-shares';

  String _threadPath(ChatThreadRef conversation) =>
      '$_path/${conversationKindApiName(conversation.kind)}/${conversation.id}';

  Future<T> _safe<T>(Future<T> Function() work) async {
    try {
      return await work();
    } catch (error) {
      if (error is Failure) rethrow;
      if (error is DioException) {
        switch (error.response?.statusCode) {
          case 401:
            throw const AuthenticationFailure('Vui lòng đăng nhập lại.');
          case 403:
            throw const PermissionFailure(
              'Bạn không có quyền chia sẻ hoặc xem vị trí trong cuộc trò chuyện này.',
            );
          case 404:
            throw const NotFoundFailure('Chia sẻ vị trí không còn khả dụng.');
          case 409:
            throw const ConflictFailure(
              'Phiên chia sẻ vị trí đã thay đổi. Vui lòng thử lại.',
            );
        }
      }
      if (error is FormatException || error is TypeError) {
        throw const ServerFailure(
          'Không thể đọc dữ liệu chia sẻ vị trí. Vui lòng thử lại.',
        );
      }
      throw ErrorMapper.toFailure(error);
    }
  }

  static String _string(Object? value) {
    if (value is! String) throw const FormatException('Expected text.');
    return value;
  }

  static String _id(Object? value) {
    final id = _string(value);
    if (locationShareId('tripmate:location-share:$id') == null) {
      throw const FormatException('Expected UUID.');
    }
    return id;
  }

  static DateTime _date(Object? value) {
    final text = _string(value);
    return DateTime.parse(text).toUtc();
  }

  static double _coordinate(Object? value, double limit) {
    if (value is! num || !value.isFinite || value.abs() > limit) {
      throw const FormatException('Invalid coordinate.');
    }
    return value.toDouble();
  }

  static ConversationLocationSetting _setting(
    Map<String, dynamic> data,
    ChatThreadRef conversation,
  ) {
    final kind = parseConversationKindApiName(
      data['conversationKind'] as String?,
    );
    if (kind != conversation.kind ||
        data['conversationId'] != conversation.id ||
        data['enabled'] is! bool) {
      throw const FormatException('Invalid conversation location setting.');
    }
    final rawTime = data['updatedAtUtc'];
    final rawVersion = data['sessionVersion'];
    final enabled = data['enabled'] as bool;
    if (enabled && (rawVersion is! String || rawVersion.isEmpty)) {
      throw const FormatException('Missing location sharing session version.');
    }
    final updatedAtUtc = rawTime is String
        ? DateTime.tryParse(rawTime)?.toUtc()
        : null;
    if (rawTime != null && updatedAtUtc == null) {
      throw const FormatException('Invalid setting timestamp.');
    }
    return ConversationLocationSetting(
      conversation: conversation,
      enabled: enabled,
      updatedAtUtc: updatedAtUtc,
      sessionVersion: rawVersion is String ? rawVersion : null,
    );
  }

  @override
  Future<LocationShareReceipt> share({
    required ChatThreadRef conversation,
    required double latitude,
    required double longitude,
    required String clientRequestId,
  }) => _safe(() async {
    final data = chatObject(
      await _remote.post(
        _path,
        body: {
          'conversationKind': conversationKindApiName(conversation.kind),
          'conversationId': conversation.id,
          'latitude': latitude,
          'longitude': longitude,
          'clientRequestId': clientRequestId,
        },
      ),
    );
    return LocationShareReceipt(
      shareId: _id(data['shareId']),
      messageId: chatInt(data['messageId'], min: 1),
      sessionVersion: data['sessionVersion'] is String
          ? data['sessionVersion'] as String
          : null,
    );
  });

  @override
  Future<LocationShareSnapshot> snapshot(String shareId) => _safe(() async {
    final data = chatObject(await _remote.get('$_path/${_id(shareId)}'));
    final returnedId = _id(data['shareId']);
    if (returnedId.toLowerCase() != shareId.toLowerCase()) {
      throw const FormatException('Location share identity mismatch.');
    }
    final kind = parseConversationKindApiName(
      data['conversationKind'] as String?,
    );
    if (kind == null) {
      throw const FormatException('Invalid conversation kind.');
    }
    return LocationShareSnapshot(
      shareId: returnedId,
      conversation: ChatThreadRef(
        kind: kind,
        id: chatInt(data['conversationId'], min: 1),
      ),
      senderUserId: chatInt(data['senderUserId'], min: 1),
      senderName: _string(data['senderName']),
      latitude: _coordinate(data['latitude'], 90),
      longitude: _coordinate(data['longitude'], 180),
      sharedAtUtc: _date(data['sharedAtUtc']),
      isActive: data['isActive'] == true,
    );
  });

  @override
  Future<List<ChatThreadRef>> getActiveSessions() => _safe(() async {
    final data = chatObject(await _remote.get('$_path/active'));
    final rows = chatArray(data['sessions']);
    final result = <ChatThreadRef>[];
    for (final raw in rows) {
      final row = chatObject(raw);
      final kind = parseConversationKindApiName(
        row['conversationKind'] as String?,
      );
      if (kind == null) continue;
      result.add(
        ChatThreadRef(kind: kind, id: chatInt(row['conversationId'], min: 1)),
      );
    }
    return List.unmodifiable(result);
  });

  @override
  Future<ConversationLocationSetting> getSetting(ChatThreadRef conversation) =>
      _safe(() async {
        final data = chatObject(
          await _remote.get('${_threadPath(conversation)}/setting'),
        );
        return _setting(data, conversation);
      });

  @override
  Future<ConversationLocationSetting> updateSetting(
    ChatThreadRef conversation,
    bool enabled,
  ) => _safe(() async {
    final data = chatObject(
      await _remote.putMessage(
        '${_threadPath(conversation)}/setting',
        body: {'enabled': enabled},
      ),
    );
    return _setting(data, conversation);
  });

  @override
  Future<List<ConversationLocation>> getLocations(ChatThreadRef conversation) =>
      _safe(() async {
        final data = chatObject(
          await _remote.get('${_threadPath(conversation)}/locations'),
        );
        final rows = chatArray(data['locations']);
        return rows
            .map((raw) {
              final row = chatObject(raw);
              return ConversationLocation(
                userId: chatInt(row['userId'], min: 1),
                displayName: _string(row['displayName']),
                latitude: _coordinate(row['latitude'], 90),
                longitude: _coordinate(row['longitude'], 180),
                recordedAtUtc: _date(row['recordedAtUtc']),
              );
            })
            .toList(growable: false);
      });

  @override
  Future<void> publish(
    ChatThreadRef conversation,
    DeviceGroupLocation location,
    String sessionVersion,
  ) => _safe(() async {
    await _remote.putMessage(
      '${_threadPath(conversation)}/location',
      body: {
        'latitude': location.latitude,
        'longitude': location.longitude,
        'sessionVersion': sessionVersion,
      },
    );
  });

  @override
  Future<void> clear(ChatThreadRef conversation) => _safe(() async {
    await _remote.delete('${_threadPath(conversation)}/location');
  });
}
