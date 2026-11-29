import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/data/datasources/messaging_remote_data_source.dart';
import 'package:trip_mate_mobile/features/messaging/data/models/chat_dto.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';

final class ItineraryShareRepositoryImpl implements ItineraryShareRepository {
  const ItineraryShareRepositoryImpl(this._remote);
  final MessagingRemoteDataSource _remote;
  static const _path = '/api/v1/messaging/itinerary-shares';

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
              'Bạn không có quyền chia sẻ hoặc xem lịch trình này.',
            );
          case 404:
            throw const NotFoundFailure(
              'Lịch trình chia sẻ không còn khả dụng.',
            );
          case 409:
            throw const ConflictFailure(
              'Lịch trình hoặc cuộc trò chuyện đã thay đổi. Vui lòng thử lại.',
            );
        }
      }
      if (error is FormatException || error is TypeError) {
        throw const ServerFailure(
          'Không thể đọc lịch trình chia sẻ. Vui lòng thử lại.',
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
    if (itineraryShareId('tripmate:itinerary-share:$id') == null) {
      throw const FormatException('Expected UUID.');
    }
    return id;
  }

  static DateTime _date(Object? value) {
    final text = _string(value);
    if (!RegExp(r'(?:Z|[+-][0-9]{2}:[0-9]{2})$').hasMatch(text)) {
      throw const FormatException('Expected timestamp with timezone.');
    }
    return DateTime.parse(text).toUtc();
  }

  static double? _coordinate(Object? value, double limit) {
    if (value == null) return null;
    if (value is! num || !value.isFinite || value.abs() > limit) {
      throw const FormatException('Invalid coordinate.');
    }
    return value.toDouble();
  }

  @override
  Future<ItineraryShareReceipt> share({
    required int itineraryId,
    required ChatThreadRef conversation,
    required String clientRequestId,
  }) => _safe(() async {
    final data = chatObject(
      await _remote.post(
        _path,
        body: {
          'itineraryId': itineraryId,
          'conversationKind': switch (conversation.kind) {
            ChatKind.group => 'travel_group',
            ChatKind.chatGroup => 'chat_group',
            ChatKind.direct => 'direct',
          },
          'conversationId': conversation.id,
          'clientRequestId': clientRequestId,
        },
      ),
    );
    return ItineraryShareReceipt(
      shareId: _id(data['shareId']),
      messageId: chatInt(data['messageId'], min: 1),
    );
  });

  @override
  Future<ItineraryShareSnapshot> snapshot(String shareId) => _safe(() async {
    final data = chatObject(await _remote.get('$_path/${_id(shareId)}'));
    final returnedId = _id(data['shareId']);
    if (returnedId.toLowerCase() != shareId.toLowerCase()) {
      throw const FormatException('Snapshot identity mismatch.');
    }
    final items = chatArray(data['items']).map((raw) {
      final row = chatObject(raw);
      return ItineraryShareItem(
        sequenceNo: chatInt(row['sequenceNo']),
        name: _string(row['name']),
        arrivalUtc: row['arrivalUtc'] == null ? null : _date(row['arrivalUtc']),
        departureUtc: row['departureUtc'] == null
            ? null
            : _date(row['departureUtc']),
        stayDurationMinutes: chatInt(row['stayDurationMinutes']),
        latitude: _coordinate(row['latitude'], 90),
        longitude: _coordinate(row['longitude'], 180),
        address: row['address'] == null ? null : _string(row['address']),
      );
    }).toList()..sort((a, b) => a.sequenceNo.compareTo(b.sequenceNo));
    return ItineraryShareSnapshot(
      shareId: returnedId,
      title: _string(data['title']),
      sharedAtUtc: _date(data['sharedAtUtc']),
      itineraryVersion: chatInt(data['itineraryVersion'], min: 1),
      items: items,
    );
  });
}
