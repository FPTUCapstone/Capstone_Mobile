import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';

final class StayApi implements StayRepository {
  const StayApi(this._client, this._storage);

  final DioClient _client;
  final SecureStorageService _storage;
  static const _stays = '/api/v1/stays';
  static const _inquiries = '/api/v1/traveler/stay-inquiries';

  @override
  Future<List<StayFacility>> catalog({String? query, int? beforeId}) {
    final term = query?.trim();
    return _get<List<dynamic>, List<StayFacility>>(
      _stays,
      (items) => items.cast<Map<String, dynamic>>().map(_facility).toList(),
      parameters: {
        if (term != null && term.isNotEmpty) 'query': term,
        'beforeId': ?beforeId,
      },
      anonymous: true,
    );
  }

  @override
  Future<StayFacility> facility(int poiId) =>
      _get<Map<String, dynamic>, StayFacility>(
        '$_stays/$poiId',
        _facility,
        anonymous: true,
      );

  @override
  Future<List<StayFacility>> suggestions(int itineraryId) =>
      _get<List<dynamic>, List<StayFacility>>(
        '/api/v1/traveler/itineraries/$itineraryId/stay-suggestions',
        (items) => items.cast<Map<String, dynamic>>().map(_facility).toList(),
      );

  @override
  Future<List<StayInquiry>> inquiries({int? itineraryId, int? beforeId}) =>
      _get<List<dynamic>, List<StayInquiry>>(
        _inquiries,
        (items) => items.cast<Map<String, dynamic>>().map(_inquiry).toList(),
        parameters: {'itineraryId': ?itineraryId, 'beforeId': ?beforeId},
      );

  @override
  Future<StayInquiry> inquiry(int id) =>
      _get<Map<String, dynamic>, StayInquiry>('$_inquiries/$id', _inquiry);

  @override
  Future<StayInquiry> submit(StayInquiryDraft draft, String key) async {
    final note = draft.note?.trim();
    final body = {
      'poiId': draft.poiId,
      'itineraryId': ?draft.itineraryId,
      'arrival': _dateOnly(draft.arrival),
      'departure': _dateOnly(draft.departure),
      'guests': draft.guests,
      'contactName': draft.contactName.trim(),
      'contact': draft.contact.trim(),
      if (note != null && note.isNotEmpty) 'note': note,
    };

    try {
      final attempt = await _storage.withSessionLock(() async {
        final token = await _storage.read(AppConstants.accessTokenKey);
        final subject = token == null ? null : _tokenSubject(token);
        if (token == null || subject == null) {
          throw const AuthenticationFailure();
        }
        final digest = sha256.convert(utf8.encode(jsonEncode([subject, body])));
        final storageKey = 'tm77_pending_$digest';
        final previousKey = await _storage.read(storageKey);
        if (previousKey == null) await _storage.write(storageKey, key);
        return (storageKey: storageKey, key: previousKey ?? key, token: token);
      });

      try {
        final response = await _client.dio.post<Map<String, dynamic>>(
          _inquiries,
          data: body,
          options: Options(
            headers: {
              'Authorization': 'Bearer ${attempt.token}',
              'Idempotency-Key': attempt.key,
            },
          ),
        );
        final inquiry = _inquiry(response.data!);
        await _forget(attempt.storageKey, attempt.key);
        return inquiry;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        if (status == 400 || status == 404 || status == 409) {
          await _forget(attempt.storageKey, attempt.key);
        }
        rethrow;
      }
    } catch (error) {
      throw _failure(error);
    }
  }

  @override
  Future<void> acceptOffer(int offerId, {String? terms}) async {
    try {
      await _client.dio.post<void>(
        '/api/v1/traveler/service-offers/$offerId/accept',
        queryParameters: {'terms': ?terms},
      );
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<TResult> _get<TData extends Object, TResult>(
    String path,
    TResult Function(TData) parse, {
    Map<String, dynamic>? parameters,
    bool anonymous = false,
  }) async {
    try {
      final response = await _client.dio.get<TData>(
        path,
        queryParameters: parameters,
        options: anonymous ? Options(extra: {'skipAuth': true}) : null,
      );
      return parse(response.data!);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> _forget(String storageKey, String key) async {
    try {
      await _storage.withSessionLock(() async {
        if (await _storage.read(storageKey) == key) {
          await _storage.delete(storageKey);
        }
      });
    } catch (_) {
      // A storage failure must not turn an acknowledged submission into a retry.
    }
  }

  static StayFacility _facility(Map<String, dynamic> data) => StayFacility(
    poiId: data['poiId'] as int,
    name: data['name'] as String,
    address: data['address'] as String?,
    latitude: _readCoordinate(data['latitude']),
    longitude: _readCoordinate(data['longitude']),
    description: data['description'] as String?,
    acceptingRequests: data['acceptingRequests'] as bool,
    imageUrl: data['imageUrl'] as String?,
  );

  static double? _readCoordinate(Object? data) =>
      data is num ? data.toDouble() : null;

  static StayInquiry _inquiry(Map<String, dynamic> data) => StayInquiry(
    id: data['id'] as int,
    poiId: data['poiId'] as int,
    facilityName: data['facilityName'] as String,
    itineraryId: data['itineraryId'] as int?,
    arrival: DateTime.parse(data['arrival'] as String),
    departure: DateTime.parse(data['departure'] as String),
    guests: data['guests'] as int,
    status: switch (data['status']) {
      'Sent' => StayInquiryStatus.sent,
      'Replied' => StayInquiryStatus.replied,
      'Declined' => StayInquiryStatus.declined,
      _ => throw const FormatException('Unknown stay inquiry status.'),
    },
    contactName: data['contactName'] as String?,
    contact: data['contact'] as String?,
    note: data['note'] as String?,
    reply: data['reply'] as String?,
    offer: switch (data['offer']) {
      final Map<String, dynamic> offer => _offer(offer),
      _ => null,
    },
    facilityAddress: data['facilityAddress'] as String?,
    facilityLatitude: _readCoordinate(data['facilityLatitude']),
    facilityLongitude: _readCoordinate(data['facilityLongitude']),
  );

  static StayOffer _offer(Map<String, dynamic> data) => StayOffer(
    bookingId: data['serviceBookingId'] as int?,
    terms: _terms(data['returnTerms'] as Map?),
    id: data['id'] as int,
    serviceName: data['serviceName'] as String,
    quantity: data['quantity'] as int,
    totalPrice: data['totalPrice'] as num,
    amountDueOnline: data['amountDueOnline'] as num,
    status: switch (data['status']) {
      'Open' => StayOfferStatus.open,
      'Accepted' => StayOfferStatus.accepted,
      'Expired' => StayOfferStatus.expired,
      'Withdrawn' => StayOfferStatus.withdrawn,
      _ => throw const FormatException('Unknown stay offer status.'),
    },
    expiresAt: DateTime.parse(data['expiresAtUtc'] as String),
    note: data['note'] as String?,
    fulfilmentLocationLabel: data['fulfilmentLocationLabel'] as String?,
    pickupOrArrivalInstructions: data['pickupOrArrivalInstructions'] as String?,
  );

  static StayReturnTerms? _terms(Map? terms) {
    if (terms == null) return null;
    final policy = terms['policy'] as Map?;
    return (
      code: terms['code'] as String,
      securityPerRoom: terms['securityPerUnit'] as num,
      perHour: policy == null ? 0 : policy['perHour'] as num,
      graceMinutes: policy == null ? 0 : policy['graceMinutes'] as int,
      cap: policy?['cap'] as num?,
    );
  }

  static String _dateOnly(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static String? _tokenSubject(String token) {
    try {
      final payload = token.split('.')[1];
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(payload))),
      );
      return claims is Map ? claims['sub']?.toString() : null;
    } on FormatException {
      return null;
    } on RangeError {
      return null;
    }
  }

  static Exception _failure(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      final title = data is Map ? data['title'] : null;
      final code = ErrorMapper.extractErrorCode(data);
      switch (code) {
        case 'ServiceOffer.NotOpen':
          return const ConflictFailure('Cơ sở đã rút hoặc thay báo giá này.');
        case 'ServiceOffer.Expired':
          return const ConflictFailure('Báo giá đã hết hạn.');
        case 'ServiceBooking.ChannelNotReady':
          return const ConflictFailure(
            'Cơ sở chưa sẵn sàng nhận thanh toán trực tuyến. Vui lòng liên hệ cơ sở.',
          );
        case 'ServiceBooking.AmountTooSmall':
          return const ConstraintFailure(
            'Số tiền thanh toán trực tuyến tối thiểu là 2.000 VND.',
          );
        case 'MSG75':
          return const ConflictFailure('Phòng này không còn mở để đặt.');
      }
      switch (error.response?.statusCode) {
        case 400:
          if (code == 'Stay.InvalidContact') {
            return const ValidationFailure(
              'Nhập email hoặc số điện thoại hợp lệ.',
            );
          }
          return ValidationFailure(switch (title) {
            'Ngày nhận phòng phải từ hôm nay.' =>
              'Ngày nhận phòng phải từ hôm nay.',
            'Từ khóa quá dài.' => 'Từ khóa quá dài.',
            _ => 'Vui lòng kiểm tra thông tin lưu trú rồi thử lại.',
          });
        case 409:
          if (title ==
              'Điều kiện bảo đảm hoặc trả trễ đã thay đổi. Vui lòng kiểm tra lại báo giá.') {
            return const ConflictFailure(
              'Cọc hoặc phí trả trễ đã thay đổi. Kiểm tra báo giá mới trước khi chấp nhận.',
            );
          }
          if (code == 'Stay.FacilityClosed' ||
              title == 'Cơ sở hiện chưa nhận yêu cầu.') {
            return const StayFacilityClosed();
          }
          return const ConflictFailure(
            'Yêu cầu lưu trú bị trùng. Vui lòng kiểm tra yêu cầu đã gửi.',
          );
      }
    }
    return ErrorMapper.toFailure(error);
  }
}
