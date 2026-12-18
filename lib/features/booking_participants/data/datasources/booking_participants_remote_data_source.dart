import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/entities/booking_participants.dart';
import 'package:trip_mate_mobile/features/booking_participants/domain/repositories/booking_participants_repository.dart';

/// Dio implementation of [BookingParticipantsRepository]. Only reviewed error codes become
/// specific failures; raw server error text never reaches the user.
final class DioBookingParticipantsRepository
    implements BookingParticipantsRepository {
  DioBookingParticipantsRepository(DioClient client) : _dio = client.dio;
  final Dio _dio;

  static const _bookings = '/api/v1/bookings';

  @override
  Future<BookingParticipants> getParticipants(int bookingId) async {
    final Map<String, dynamic> raw;
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '$_bookings/$bookingId/participants',
      );
      raw = _unwrap(response.data);
    } on DioException catch (error) {
      throw _failure(error);
    } on Object {
      throw const BookingParticipantsFailure(
        BookingParticipantsFailureKind.system,
      );
    }
    try {
      return BookingParticipants(
        bookingId: _int(raw['bookingId']) ?? bookingId,
        canEdit: raw['canEdit'] == true,
        editBlockedReason: _text(raw['editBlockedReason']),
        editDeadlineUtc: DateTime.parse(raw['editDeadlineUtc'].toString()),
        participants: [
          for (final item in (raw['participants'] as List? ?? const []))
            if (item is Map<String, dynamic>) _participant(item),
        ],
      );
    } on Object {
      throw const BookingParticipantsFailure(
        BookingParticipantsFailureKind.system,
      );
    }
  }

  @override
  Future<BookingParticipant> updateParticipant(
    int bookingId,
    int participantId,
    BookingParticipantUpdate update,
  ) async {
    final Map<String, dynamic> raw;
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '$_bookings/$bookingId/participants/$participantId',
        data: {
          'fullName': update.fullName,
          'phoneNumber': update.phoneNumber,
          'email': update.email,
          'idDocumentType': update.idDocumentType,
          // Absent/null keeps the stored document number on the server.
          if (update.idDocumentNumber != null)
            'idDocumentNumber': update.idDocumentNumber,
          'nationality': update.nationality,
        },
      );
      raw = _unwrap(response.data);
    } on DioException catch (error) {
      throw _failure(error);
    } on Object {
      throw const BookingParticipantsFailure(
        BookingParticipantsFailureKind.system,
      );
    }
    try {
      return _participant(raw);
    } on Object {
      throw const BookingParticipantsFailure(
        BookingParticipantsFailureKind.system,
      );
    }
  }

  static BookingParticipant _participant(Map<String, dynamic> raw) {
    final id = _int(raw['participantId']);
    final name = _text(raw['fullName']);
    if (id == null || name == null) {
      throw const FormatException('Invalid participant.');
    }
    return BookingParticipant(
      participantId: id,
      fullName: name,
      participantType: _text(raw['participantType']) ?? 'Adult',
      isCancelled: raw['isCancelled'] == true,
      phoneNumber: _text(raw['phoneNumber']),
      email: _text(raw['email']),
      idDocumentType: _text(raw['idDocumentType']),
      idDocumentNumberMasked: _text(raw['idDocumentNumberMasked']),
      nationality: _text(raw['nationality']),
    );
  }

  static BookingParticipantsFailure _failure(DioException error) {
    final status = error.response?.statusCode;
    final code = _problem(error.response?.data)['errorCode'];
    if (status == 401) {
      return const BookingParticipantsFailure(
        BookingParticipantsFailureKind.signIn,
      );
    }
    return switch (code) {
      'booking_participant.not_found' => const BookingParticipantsFailure(
        BookingParticipantsFailureKind.notFound,
      ),
      'booking_participant.edit_closed' => const BookingParticipantsFailure(
        BookingParticipantsFailureKind.editClosed,
      ),
      'booking_participant.invalid_input' => const BookingParticipantsFailure(
        BookingParticipantsFailureKind.invalidInput,
      ),
      _ when status == 404 => const BookingParticipantsFailure(
        BookingParticipantsFailureKind.notFound,
      ),
      _ when status == 400 => const BookingParticipantsFailure(
        BookingParticipantsFailureKind.invalidInput,
      ),
      _ => const BookingParticipantsFailure(
        BookingParticipantsFailureKind.system,
      ),
    };
  }

  static Map<String, dynamic> _unwrap(Map<String, dynamic>? envelope) {
    final data = envelope?['data'];
    return data is Map<String, dynamic> ? data : (envelope ?? const {});
  }

  static Map<String, Object?> _problem(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is! String) return const {};
    try {
      final decoded = jsonDecode(data);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on Object {
      return const {};
    }
  }

  static int? _int(Object? value) => switch (value) {
    int value => value,
    num value => value.toInt(),
    String value => int.tryParse(value),
    _ => null,
  };

  static String? _text(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }
}
