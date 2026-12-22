import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/service_followup_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_terms.dart';

final class CommercialBookingApi implements CommercialBookingRepository {
  const CommercialBookingApi(this.client, this.storage);

  final DioClient client;
  final SecureStorageService storage;
  static const _requests = '/api/v1/traveler/service-booking-requests';

  @override
  Future<CommercialServiceCatalogPage> explore({
    required String category,
    String? search,
    int page = 1,
  }) async {
    try {
      final response = await client.dio.get<Map<String, dynamic>>(
        '/api/v1/commercial-services',
        queryParameters: {
          'category': category,
          'page': page,
          'pageSize': 20,
          if (search != null && search.trim().isNotEmpty)
            'search': search.trim(),
        },
      );
      final items =
          (response.data?['items'] as List<dynamic>? ?? const <dynamic>[])
              .cast<Map<String, dynamic>>();
      final services = items
          .map(
            (item) => (
              id: item['id'] as int,
              category: (item['category'] as String?) ?? category,
              name: item['name'] as String,
              providerName: (item['providerName'] as String?) ?? '',
              priceAmount: (item['priceAmount'] as num?) ?? 0,
              priceUnit: (item['priceUnit'] as String?) ?? 'PerItem',
              refundableDepositAmount: item['refundableDepositAmount'] as num?,
              fulfilmentLocationLabel:
                  item['fulfilmentLocationLabel'] as String?,
              poiId: item['poiId'] as int?,
              coverImageUrl: item['coverImageUrl'] as String?,
            ),
          )
          .toList(growable: false);
      return (
        items: services,
        totalPages: (response.data?['totalPages'] as int?) ?? page,
      );
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<CommercialServiceDetail> detail(int serviceId) async {
    try {
      final response = await client.dio.get<Map<String, dynamic>>(
        '/api/v1/commercial-services/$serviceId',
      );
      final data = response.data!;
      final rawAttributes = data['attributes'];
      final attributes = rawAttributes is Map
          ? rawAttributes.map((key, value) => MapEntry(key.toString(), value))
          : const <String, Object?>{};
      return (
        id: data['id'] as int,
        providerId: (data['providerId'] as int?) ?? 0,
        category: (data['category'] as String?) ?? '',
        name: (data['name'] as String?) ?? '',
        providerName: (data['providerName'] as String?) ?? '',
        providerContactEmail: data['providerContactEmail'] as String?,
        providerContactPhone: data['providerContactPhone'] as String?,
        description: data['description'] as String?,
        priceAmount: (data['priceAmount'] as num?) ?? 0,
        currencyCode: (data['currencyCode'] as String?) ?? 'VND',
        priceUnit: (data['priceUnit'] as String?) ?? 'PerItem',
        priceIncludesTax: (data['priceIncludesTax'] as bool?) ?? false,
        refundableDepositAmount: data['refundableDepositAmount'] as num?,
        capacity: data['capacity'] as int?,
        attributes: attributes,
        coverImageUrl: data['coverImageUrl'] as String?,
        poiId: data['poiId'] as int?,
        fulfilmentLocationLabel: data['fulfilmentLocationLabel'] as String?,
        pickupOrArrivalInstructions:
            data['pickupOrArrivalInstructions'] as String?,
        cancellationPolicySummary: data['cancellationPolicySummary'] as String?,
        lastUpdatedAtUtc: data['lastUpdatedAtUtc'] is String
            ? DateTime.tryParse(data['lastUpdatedAtUtc'] as String)
            : null,
        prepaid: data['paymentPolicy'] == 'Full',
        contactOnly: data['bookingMode'] == 'ContactOnly',
      );
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<List<TravelerServiceRequest>> requests({
    int? beforeId,
    int? itineraryId,
  }) async {
    try {
      final response = await client.dio.get<List<dynamic>>(
        _requests,
        queryParameters: {'beforeId': ?beforeId, 'itineraryId': ?itineraryId},
      );
      return response.data!
          .cast<Map<String, dynamic>>()
          .map(_parseRequest)
          .toList(growable: false);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<TravelerServiceRequest> requestById(int id) async {
    try {
      final response = await client.dio.get<Map<String, dynamic>>(
        '$_requests/$id',
      );
      final item = response.data;
      if (item == null || item['id'] != id || id <= 0) {
        throw const ServerFailure();
      }
      return _parseRequest(item);
    } on DioException catch (error) {
      if (const {403, 404}.contains(error.response?.statusCode)) {
        throw const PermissionFailure(
          'Đơn không tồn tại hoặc bạn không có quyền xem.',
        );
      }
      throw ErrorMapper.toFailure(error);
    } catch (error) {
      throw const ServerFailure('Không đọc được thông tin đơn dịch vụ.');
    }
  }

  static TravelerServiceRequest _parseRequest(Map<String, dynamic> item) {
    final policy = item['latePolicy'] as Map?;
    final security = switch (item['serviceCategory']) {
      'Vehicle' =>
        (item['refundableDepositAmount'] as num? ?? 0) *
            (item['quantity'] as int),
      'Hotel' => item['staySecurity'] as num? ?? 0,
      _ => 0,
    };
    return (
      id: item['id'] as int,
      requestCode: item['requestCode'] as String,
      followup: ServiceFollowupApi.parse(item),
      hasServiceUse: item['hasServiceUse'] == true,
      slip:
          const {
            'Confirmed',
            'AwaitingPayment',
            'Completed',
          }.contains(item['status'])
          ? (
              provider: item['providerName'] as String?,
              phone: item['providerContactPhone'] as String?,
              email: item['providerContactEmail'] as String?,
              location: item['fulfilmentLocationLabel'] as String?,
              address: item['locationAddress'] as String?,
              instructions: item['pickupOrArrivalInstructions'] as String?,
              policy: item['cancellationPolicySummary'] as String?,
              contact: item['contactName'] as String?,
              note: item['specialRequest'] as String?,
              guests: item['guests'] as int?,
              security: security,
              actualAmount: item['actualAmount'] as num?,
              lateFee: policy == null
                  ? null
                  : (
                      perHour: policy['perHour'] as num,
                      graceMinutes: policy['graceMinutes'] as int,
                      cap: policy['cap'] as num?,
                    ),
              termsSavedAt: item['termsSavedAtUtc'] is String
                  ? DateTime.parse(item['termsSavedAtUtc'] as String)
                  : null,
              cancellationRule:
                  ServiceCancellationRule.fromCode(item['cancellationRule']) ??
                  cancellationRuleFor(
                    prepaid: const {
                      'Full',
                      'Deposit',
                    }.contains(item['paymentPolicy']),
                  ),
            )
          : null,
      serviceName: item['serviceName'] as String,
      serviceCategory: (item['serviceCategory'] as String?) ?? '',
      status: item['status'] as String,
      startsAt: DateTime.parse(item['startsAt'] as String),
      endsAt: item['endsAt'] is String
          ? DateTime.parse(item['endsAt'] as String)
          : null,
      quantity: item['quantity'] as int,
      estimatedAmount: (item['estimatedAmount'] as num?) ?? 0,
      rejectionReason: item['rejectionReason'] as String?,
      responseDeadlineUtc: item['responseDeadlineUtc'] is String
          ? DateTime.parse(item['responseDeadlineUtc'] as String)
          : null,
      amountDueOnline: (item['amountDueOnline'] as num?) ?? 0,
      amountPaid: (item['amountPaid'] as num?) ?? 0,
      paymentDeadline: item['paymentDeadline'] is String
          ? DateTime.parse(item['paymentDeadline'] as String)
          : null,
      refundStatus: (item['refundStatus'] as String?) ?? 'None',
      refundAmount: (item['refundAmount'] as num?) ?? 0,
      refundReference: item['refundReference'] as String?,
      // A backend without `canCancel` only lets a pending request go.
      canCancel:
          (item['canCancel'] as bool?) ??
          item['status'] == 'PendingConfirmation',
      cancelRefundAmount: (item['cancelRefundAmount'] as num?) ?? 0,
      cancelledBy: item['cancelledBy'] as String?,
      cancellationReason: item['cancellationReason'] as String?,
    );
  }

  @override
  Future<num> cancel(int id, {required num expectedRefund}) async {
    try {
      final response = await client.dio.post<Map<String, dynamic>>(
        '$_requests/$id/cancel',
        queryParameters: {'expectedRefund': expectedRefund},
      );
      final receipt = response.data;
      if (receipt == null ||
          (receipt['id'] != null && receipt['id'] != id) ||
          receipt['refundAmount'] is! num) {
        throw const ServerFailure(
          'Chưa xác minh được khoản hoàn. Hãy kiểm tra lại đơn.',
        );
      }
      return receipt['refundAmount'] as num;
    } on DioException catch (error) {
      if (error.response?.statusCode == 409) {
        throw const ConflictFailure(
          'Đơn hoặc số tiền hoàn đã thay đổi. Hãy kiểm tra lại trước khi hủy.',
        );
      }
      throw _bookingFailure(error);
    }
  }

  @override
  Future<ServiceCheckout> createPayment(int id) async {
    final link = await _post('$_requests/$id/payments');
    final url = Uri.tryParse((link['checkoutUrl'] as String?) ?? '');
    // Only the fake gateway of a local backend ends in /checkout/mock over HTTP.
    final isMock =
        url != null && url.isScheme('http') && url.path == '/checkout/mock';
    if (url == null || url.host.isEmpty || !(isMock || url.isScheme('https'))) {
      throw const ServerFailure('Liên kết thanh toán không hợp lệ.');
    }
    return (url: url, isMock: isMock);
  }

  @override
  Future<ServicePaymentOutcome> syncPayment(int id) async =>
      _outcome(await _post('$_requests/$id/payments/sync'));

  @override
  Future<ServicePaymentOutcome> completeMockPayment(int id) async =>
      _outcome(await _post('$_requests/$id/payments/mock-complete'));

  static ServicePaymentOutcome _outcome(Map<String, dynamic> state) {
    // Money that arrived too late is owed back, never a confirmed booking.
    if (state['refundStatus'] == 'Pending') {
      return ServicePaymentOutcome.refundPending;
    }
    return switch (state['paymentStatus']) {
      'Paid' || 'DepositPaid' => ServicePaymentOutcome.paid,
      _ => ServicePaymentOutcome.unpaid,
    };
  }

  Future<Map<String, dynamic>> _post(String path) async {
    try {
      final response = await client.dio.post<Map<String, dynamic>>(path);
      return response.data ?? const <String, dynamic>{};
    } catch (error) {
      throw _bookingFailure(error);
    }
  }

  static Failure _bookingFailure(Object error) {
    final code = error is DioException
        ? ErrorMapper.extractErrorCode(error.response?.data)
        : null;
    return switch (code) {
      'ServiceBooking.ChannelNotReady' => const ConflictFailure(
        'Nhà cung cấp chưa sẵn sàng nhận thanh toán trực tuyến. Vui lòng liên hệ nhà cung cấp hoặc thử lại sau.',
      ),
      'ServiceBooking.AmountTooSmall' => const ConstraintFailure(
        'Số tiền thanh toán trực tuyến tối thiểu là 2.000 VND.',
      ),
      'ServiceBooking.DuplicateActiveRequest' => const ConflictFailure(
        'Bạn đã có một yêu cầu đang xử lý cho dịch vụ và khung giờ này.',
      ),
      'ServiceBooking.PaymentWindowClosed' => const ConflictFailure(
        'Đã quá hạn thanh toán cho yêu cầu này. Bạn có thể gửi yêu cầu mới.',
      ),
      'ServiceBooking.PaymentLinkInProgress' => const ConflictFailure(
        'Liên kết thanh toán đang được tạo. Vui lòng thử lại sau ít phút.',
      ),
      'ServiceBooking.PaymentGatewayUnavailable' => const ServerFailure(
        'Cổng thanh toán payOS chưa phản hồi. Vui lòng thử lại sau ít phút.',
      ),
      'ServiceProviderRequest.InvalidState' ||
      'ServiceProviderRequest.VersionConflict' => const ConflictFailure(
        'Trạng thái yêu cầu vừa thay đổi. Vui lòng kiểm tra lại.',
      ),
      _ => ErrorMapper.toFailure(error),
    };
  }

  @override
  Future<List<CommercialOption>> options(int poiId) async {
    try {
      final response = await client.dio.get<List<dynamic>>(
        '/api/v1/commercial-services/poi/$poiId/options',
      );
      return response.data!
          .cast<Map<String, dynamic>>()
          .map(
            (item) => (
              id: item['id'] as int,
              name: item['name'] as String,
              category: (item['category'] as String?) ?? '',
              priceAmount: item['priceAmount'] as num,
              attributes:
                  (item['attributes'] as Map?)?.cast<String, Object?>() ??
                  const <String, Object?>{},
              priceUnit: (item['priceUnit'] as String?) ?? 'PerItem',
              refundableDepositAmount: item['refundableDepositAmount'] as num?,
              fulfilmentLocationLabel:
                  item['fulfilmentLocationLabel'] as String?,
              pickupOrArrivalInstructions:
                  item['pickupOrArrivalInstructions'] as String?,
              cancellationPolicySummary:
                  item['cancellationPolicySummary'] as String?,
              prepaid: item['paymentPolicy'] == 'Full',
              contactOnly: item['bookingMode'] == 'ContactOnly',
            ),
          )
          .toList();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<List<CommercialSlot>> availability(int serviceId) async {
    try {
      final response = await client.dio.get<List<dynamic>>(
        '/api/v1/commercial-services/$serviceId/availability',
      );
      return response.data!
          .cast<Map<String, dynamic>>()
          .map(
            (item) => (
              startsAt: DateTime.parse(item['startsAt'] as String),
              remainingQuantity: item['remainingQuantity'] as int,
            ),
          )
          .where((slot) => slot.remainingQuantity > 0)
          .toList();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<CommercialBookingReceipt> submit(
    CommercialBookingRequest request,
    String key,
  ) async {
    final body = {
      'serviceId': request.serviceId,
      'startsAt': request.startsAt.toUtc().toIso8601String(),
      if (request.endsAt != null)
        'endsAt': request.endsAt!.toUtc().toIso8601String(),
      'quantity': request.quantity,
      'contactName': request.contactName,
      'contactPhone': request.contactPhone,
      'contactEmail': request.contactEmail.trim().toLowerCase(),
      'specialRequest': request.specialRequest,
      'expectedTerms': ?request.expectedTerms,
      'expectedPriceAmount': ?request.expectedPriceAmount,
      'expectedPriceUnit': ?request.expectedPriceUnit,
      'itineraryId': ?request.itineraryId,
    };
    String? storageKey;
    String? effectiveKey;
    try {
      (storageKey, effectiveKey) = await storage.withSessionLock(() async {
        final token = await storage.read(AppConstants.accessTokenKey);
        final subject = _tokenSubject(token);
        if (subject == null) {
          throw const AuthenticationFailure(
            'Vui lòng đăng nhập lại để gửi yêu cầu.',
          );
        }
        final digest = sha256.convert(utf8.encode(jsonEncode([subject, body])));
        final storageKey = 'uc31_pending_$digest';
        final previous = await storage.read(storageKey);
        if (previous == null) await storage.write(storageKey, key);
        return (storageKey, previous ?? key);
      });
      final response = await client.dio.post<Map<String, dynamic>>(
        _requests,
        data: body,
        options: Options(headers: {'Idempotency-Key': effectiveKey}),
      );
      final data = response.data!;
      final receipt = (
        id: data['id'] as int,
        requestCode: data['requestCode'] as String,
        status: data['status'] as String,
        estimatedAmount: data['estimatedAmount'] as num,
      );
      await _forget(storageKey!, effectiveKey!);
      return receipt;
    } catch (error) {
      if (error is Failure) rethrow;
      if (error is DioException) {
        final status = error.response?.statusCode;
        if ((status == 400 ||
                status == 404 ||
                status == 409 ||
                status == 422) &&
            storageKey != null &&
            effectiveKey != null) {
          await _forget(storageKey, effectiveKey);
        }
        final data = error.response?.data;
        final code = data is Map<String, dynamic> ? data['errorCode'] : null;
        if (status == 400 &&
            request.expectedTerms != null &&
            data is Map &&
            data['title'] ==
                'Điều kiện bảo đảm hoặc trả trễ đã thay đổi. Vui lòng tải lại.') {
          throw const ConflictFailure(
            'Cọc hoặc phí trả trễ đã thay đổi. Hãy kiểm tra điều kiện mới trước khi đặt.',
          );
        }
        if (code == 'ServiceBooking.PriceChanged') {
          throw const ConflictFailure(
            'Giá dịch vụ vừa thay đổi. Hãy tải lại để xem giá mới trước khi gửi.',
          );
        }
        if (code == 'ServiceBooking.TooSoon') {
          throw const ConflictFailure(
            'Vui lòng đặt trước giờ sử dụng ít nhất 1 giờ để đối tác kịp xác nhận.',
          );
        }
        if (code == 'MSG70' || code == 'MSG71') {
          throw const ConflictFailure(
            'Khung giờ hoặc số lượng đã thay đổi. Hãy làm mới lịch và chọn lại.',
          );
        }
        if (code == 'MSG75') {
          throw const ConflictFailure('Dịch vụ hiện không mở nhận yêu cầu.');
        }
        if (code == 'MSG76') {
          throw const ConflictFailure(
            'Ngày giờ đã qua. Hãy chọn một khung giờ khác.',
          );
        }
      }
      throw _bookingFailure(error);
    }
  }

  Future<void> _forget(String storageKey, String effectiveKey) async {
    try {
      await storage.withSessionLock(() async {
        if (await storage.read(storageKey) == effectiveKey) {
          await storage.delete(storageKey);
        }
      });
    } catch (_) {
      // The server has already replied. Retaining the key allows safe replay.
    }
  }

  String? _tokenSubject(String? token) {
    if (token == null) return null;
    try {
      final payload = token.split('.')[1];
      final claims =
          jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(payload))),
              )
              as Map<String, dynamic>;
      return claims['sub']?.toString();
    } catch (_) {
      return null;
    }
  }
}
