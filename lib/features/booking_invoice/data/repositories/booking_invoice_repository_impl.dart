import 'dart:typed_data';

import 'package:trip_mate_mobile/features/booking_invoice/data/datasources/booking_invoice_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/repositories/booking_invoice_repository.dart';

final class BookingInvoiceRepositoryImpl implements BookingInvoiceRepository {
  const BookingInvoiceRepositoryImpl(this._remote);

  final BookingInvoiceRemoteDataSource _remote;

  @override
  Future<BookingInvoice> getBookingInvoice(int bookingId) =>
      _remote.getBookingInvoice(bookingId);

  @override
  Future<Uint8List> downloadBookingInvoicePdf(int bookingId) =>
      _remote.downloadBookingInvoicePdf(bookingId);

  @override
  Future<ResendInvoiceEmailResult> resendBookingInvoiceEmail(int bookingId) =>
      _remote.resendBookingInvoiceEmail(bookingId);
}
