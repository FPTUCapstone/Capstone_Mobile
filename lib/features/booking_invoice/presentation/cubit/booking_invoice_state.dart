import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';

enum BookingInvoiceStatus { loading, ready, failure }

final class BookingInvoiceState extends Equatable {
  const BookingInvoiceState({
    this.status = BookingInvoiceStatus.loading,
    this.invoice,
    this.errorMessage,
    this.downloadingPdf = false,
    this.sendingEmail = false,
    this.feedbackMessage,
    this.feedbackIsError = false,
  });

  final BookingInvoiceStatus status;
  final BookingInvoice? invoice;
  final String? errorMessage;
  final bool downloadingPdf;
  final bool sendingEmail;
  final String? feedbackMessage;
  final bool feedbackIsError;

  BookingInvoiceState copyWith({
    BookingInvoiceStatus? status,
    BookingInvoice? invoice,
    String? errorMessage,
    bool clearError = false,
    bool? downloadingPdf,
    bool? sendingEmail,
    String? feedbackMessage,
    bool clearFeedback = false,
    bool? feedbackIsError,
  }) {
    return BookingInvoiceState(
      status: status ?? this.status,
      invoice: invoice ?? this.invoice,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      downloadingPdf: downloadingPdf ?? this.downloadingPdf,
      sendingEmail: sendingEmail ?? this.sendingEmail,
      feedbackMessage: clearFeedback
          ? null
          : (feedbackMessage ?? this.feedbackMessage),
      feedbackIsError: feedbackIsError ?? this.feedbackIsError,
    );
  }

  @override
  List<Object?> get props => [
    status,
    invoice,
    errorMessage,
    downloadingPdf,
    sendingEmail,
    feedbackMessage,
    feedbackIsError,
  ];
}
