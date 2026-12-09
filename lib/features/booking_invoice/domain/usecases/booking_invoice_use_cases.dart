import 'dart:typed_data';

import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/repositories/booking_invoice_repository.dart';

final class GetBookingInvoiceUseCase {
  const GetBookingInvoiceUseCase(this._repository);

  final BookingInvoiceRepository _repository;

  Future<BookingInvoice> call(int bookingId) =>
      _repository.getBookingInvoice(bookingId);
}

final class DownloadBookingInvoicePdfUseCase {
  const DownloadBookingInvoicePdfUseCase(this._repository);

  final BookingInvoiceRepository _repository;

  Future<Uint8List> call(int bookingId) =>
      _repository.downloadBookingInvoicePdf(bookingId);
}

final class ResendBookingInvoiceEmailUseCase {
  const ResendBookingInvoiceEmailUseCase(this._repository);

  final BookingInvoiceRepository _repository;

  Future<ResendInvoiceEmailResult> call(int bookingId) =>
      _repository.resendBookingInvoiceEmail(bookingId);
}
