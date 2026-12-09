import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/booking_invoice/data/models/booking_invoice_json.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';

abstract interface class BookingInvoiceRemoteDataSource {
  Future<BookingInvoice> getBookingInvoice(int bookingId);

  Future<Uint8List> downloadBookingInvoicePdf(int bookingId);

  Future<ResendInvoiceEmailResult> resendBookingInvoiceEmail(int bookingId);
}

final class DioBookingInvoiceRemoteDataSource
    implements BookingInvoiceRemoteDataSource {
  DioBookingInvoiceRemoteDataSource(DioClient client) : _dio = client.dio;

  final Dio _dio;

  @override
  Future<BookingInvoice> getBookingInvoice(int bookingId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/traveler/bookings/$bookingId/invoice',
      );
      final data = _unwrapMap(response.data);
      return parseBookingInvoice(data);
    } on DioException catch (e) {
      throw _mapDioError(e, 'Không thể tải báo cáo hoá đơn.');
    }
  }

  @override
  Future<Uint8List> downloadBookingInvoicePdf(int bookingId) async {
    try {
      final response = await _dio.get<List<int>>(
        '/api/v1/traveler/bookings/$bookingId/invoice/pdf',
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {'Accept': 'application/pdf'},
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const BookingInvoiceException('Tệp PDF hoá đơn trống.');
      }
      return Uint8List.fromList(bytes);
    } on DioException catch (e) {
      throw _mapDioError(e, 'Không thể tải tệp PDF hoá đơn.');
    }
  }

  @override
  Future<ResendInvoiceEmailResult> resendBookingInvoiceEmail(
    int bookingId,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/traveler/bookings/$bookingId/invoice/email',
      );
      final data = _unwrapMap(response.data);
      return parseResendInvoiceEmailResult(data);
    } on DioException catch (e) {
      throw _mapDioError(e, 'Không thể gửi email hoá đơn lúc này.');
    }
  }

  static Map<String, dynamic> _unwrapMap(Map<String, dynamic>? body) {
    if (body == null) return const <String, dynamic>{};
    final nested = body['data'];
    return nested is Map<String, dynamic> ? nested : body;
  }

  static BookingInvoiceException _mapDioError(DioException e, String fallback) {
    final payload = e.response?.data;
    String? errorCode;
    int? retryAfter;
    if (payload is Map<String, dynamic>) {
      errorCode = payload['errorCode']?.toString();
      final rawRetry = payload['retryAfterSeconds'];
      if (rawRetry is num) retryAfter = rawRetry.toInt();
    }

    final message = switch (errorCode) {
      'invoice.not_found' => 'Không tìm thấy đơn đặt tour hoặc hoá đơn.',
      'invoice.not_available' =>
        'Hoá đơn chỉ khả dụng sau khi đơn đặt tour có giao dịch thanh toán thành công.',
      'invoice.recipient_email_missing' =>
        'Tài khoản của bạn chưa có địa chỉ email để nhận hoá đơn.',
      'invoice.email_cooldown' =>
        retryAfter != null
            ? 'Vui lòng đợi $retryAfter giây trước khi gửi lại email hoá đơn.'
            : 'Bạn vừa gửi email hoá đơn. Vui lòng thử lại sau ít phút.',
      'invoice.email_delivery_failed' =>
        'Không thể gửi email hoá đơn lúc này. Vui lòng thử lại sau hoặc tải tệp PDF.',
      'invoice.unauthorized' => 'Vui lòng đăng nhập lại để xem hoá đơn.',
      'invoice.forbidden' => 'Bạn không có quyền truy cập hoá đơn này.',
      _ => switch (e.response?.statusCode) {
        401 => 'Vui lòng đăng nhập lại để tiếp tục.',
        403 => 'Bạn không có quyền truy cập hoá đơn này.',
        404 => 'Không tìm thấy hoá đơn tương ứng.',
        _ => fallback,
      },
    };

    return BookingInvoiceException(message, errorCode: errorCode);
  }
}
