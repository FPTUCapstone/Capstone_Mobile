import 'dart:typed_data';

import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';

abstract interface class BookingInvoiceRepository {
  Future<BookingInvoice> getBookingInvoice(int bookingId);

  Future<Uint8List> downloadBookingInvoicePdf(int bookingId);

  Future<ResendInvoiceEmailResult> resendBookingInvoiceEmail(int bookingId);
}
