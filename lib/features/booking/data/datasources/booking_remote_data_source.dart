import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/booking/data/models/booking_contact_model.dart';
import 'package:trip_mate_mobile/features/booking/data/models/booking_parsers.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_contact.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_quote.dart';

abstract interface class BookingRemoteDataSource {
  Future<BookingContact> getBookingContact();

  Future<BookingQuote> quote({
    required String tourScheduleId,
    required ParticipantCounts participantCounts,
    String? voucherCode,
    BookingPaymentPlan paymentPlan = BookingPaymentPlan.full,
  });

  Future<Uint8List> getContractPdf(String id, {String? versionId});

  Future<TourBooking> createBooking({
    required String tourScheduleId,
    required List<BookingParticipant> participants,
    required String idempotencyKey,
    String? contractAcceptanceToken,
    String? voucherCode,
    BookingPaymentPlan paymentPlan = BookingPaymentPlan.full,
  });
}

final class DioBookingRemoteDataSource implements BookingRemoteDataSource {
  DioBookingRemoteDataSource(DioClient client) : _dio = client.dio;
  final Dio _dio;

  static const _bookingsPath = '/api/v1/traveler/tour-bookings';

  @override
  Future<BookingContact> getBookingContact() async {
    final response = await _dio.get<Object?>('/api/v1/traveler/profile');
    return BookingContactModel.fromJson(response.data).toDomain();
  }

  @override
  Future<BookingQuote> quote({
    required String tourScheduleId,
    required ParticipantCounts participantCounts,
    String? voucherCode,
    BookingPaymentPlan paymentPlan = BookingPaymentPlan.full,
  }) async {
    final response = await _dio.post<Object?>(
      '$_bookingsPath/quote',
      data: {
        'tourScheduleId': tourScheduleId,
        'participantCounts': participantCounts.toJson(),
        'voucherCode': ?voucherCode,
        if (paymentPlan == BookingPaymentPlan.deposit)
          'paymentPlan': paymentPlan.wireValue,
      },
    );
    return parseBookingQuote(response.data);
  }

  @override
  Future<Uint8List> getContractPdf(String id, {String? versionId}) async {
    final encodedId = Uri.encodeComponent(id);
    final path = versionId == null
        ? '/api/v1/traveler/bookings/$encodedId/contract/pdf'
        : '$_bookingsPath/schedules/$encodedId/contract/${Uri.encodeComponent(versionId)}/pdf';
    final response = await _dio.get<Uint8List>(
      path,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('Empty PDF.');
    }
    return bytes;
  }

  @override
  Future<TourBooking> createBooking({
    required String tourScheduleId,
    required List<BookingParticipant> participants,
    required String idempotencyKey,
    String? contractAcceptanceToken,
    String? voucherCode,
    BookingPaymentPlan paymentPlan = BookingPaymentPlan.full,
  }) async {
    final response = await _dio.post<Object?>(
      _bookingsPath,
      data: {
        'tourScheduleId': tourScheduleId,
        'participants': [for (final p in participants) p.toJson()],
        'contractAcceptanceToken': ?contractAcceptanceToken,
        'voucherCode': ?voucherCode,
        if (paymentPlan == BookingPaymentPlan.deposit)
          'paymentPlan': paymentPlan.wireValue,
      },
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return parseTourBooking(response.data);
  }
}
