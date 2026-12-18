import 'package:equatable/equatable.dart';

/// One traveller on a tour booking (`GET /api/v1/bookings/{id}/participants`).
final class BookingParticipant extends Equatable {
  const BookingParticipant({
    required this.participantId,
    required this.fullName,
    required this.participantType,
    required this.isCancelled,
    this.phoneNumber,
    this.email,
    this.idDocumentType,
    this.idDocumentNumberMasked,
    this.nationality,
  });

  final int participantId;
  final String fullName;

  /// `Adult`, `Child` or `Infant`.
  final String participantType;
  final bool isCancelled;
  final String? phoneNumber;
  final String? email;

  /// `CCCD`, `Passport` or `Other`.
  final String? idDocumentType;

  /// Only the last digits are ever returned (BR-33).
  final String? idDocumentNumberMasked;
  final String? nationality;

  BookingParticipant copyWith({
    String? fullName,
    String? phoneNumber,
    String? email,
    String? idDocumentType,
    String? idDocumentNumberMasked,
    String? nationality,
  }) => BookingParticipant(
    participantId: participantId,
    fullName: fullName ?? this.fullName,
    participantType: participantType,
    isCancelled: isCancelled,
    phoneNumber: phoneNumber ?? this.phoneNumber,
    email: email ?? this.email,
    idDocumentType: idDocumentType ?? this.idDocumentType,
    idDocumentNumberMasked:
        idDocumentNumberMasked ?? this.idDocumentNumberMasked,
    nationality: nationality ?? this.nationality,
  );

  @override
  List<Object?> get props => [
    participantId,
    fullName,
    participantType,
    isCancelled,
    phoneNumber,
    email,
    idDocumentType,
    idDocumentNumberMasked,
    nationality,
  ];
}

/// The participant list of one booking and whether it may still be corrected.
final class BookingParticipants extends Equatable {
  const BookingParticipants({
    required this.bookingId,
    required this.canEdit,
    required this.editDeadlineUtc,
    required this.participants,
    this.editBlockedReason,
  });

  final int bookingId;
  final bool canEdit;

  /// Server-written explanation when [canEdit] is false.
  final String? editBlockedReason;
  final DateTime editDeadlineUtc;
  final List<BookingParticipant> participants;

  BookingParticipants withParticipant(BookingParticipant updated) =>
      BookingParticipants(
        bookingId: bookingId,
        canEdit: canEdit,
        editBlockedReason: editBlockedReason,
        editDeadlineUtc: editDeadlineUtc,
        participants: [
          for (final participant in participants)
            participant.participantId == updated.participantId
                ? updated
                : participant,
        ],
      );

  @override
  List<Object?> get props => [
    bookingId,
    canEdit,
    editBlockedReason,
    editDeadlineUtc,
    participants,
  ];
}

/// Corrected details. A null [idDocumentNumber] keeps the stored document number.
final class BookingParticipantUpdate extends Equatable {
  const BookingParticipantUpdate({
    required this.fullName,
    this.phoneNumber,
    this.email,
    this.idDocumentType,
    this.idDocumentNumber,
    this.nationality,
  });

  final String fullName;
  final String? phoneNumber;
  final String? email;
  final String? idDocumentType;
  final String? idDocumentNumber;
  final String? nationality;

  @override
  List<Object?> get props => [
    fullName,
    phoneNumber,
    email,
    idDocumentType,
    idDocumentNumber,
    nationality,
  ];
}

enum BookingParticipantsFailureKind {
  signIn,
  notFound,
  editClosed,
  invalidInput,
  system,
}

final class BookingParticipantsFailure extends Equatable implements Exception {
  const BookingParticipantsFailure(this.kind);

  final BookingParticipantsFailureKind kind;

  @override
  List<Object?> get props => [kind];
}
