import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/booking_invoice/data/models/booking_invoice_json.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/repositories/booking_invoice_repository.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/usecases/booking_invoice_use_cases.dart';
import 'package:trip_mate_mobile/features/booking_invoice/presentation/cubit/booking_invoice_cubit.dart';
import 'package:trip_mate_mobile/features/booking_invoice/presentation/cubit/booking_invoice_state.dart';

void main() {
  final sampleJson = <String, dynamic>{
    'invoiceNumber': 'INV-BK-20261207-00001',
    'bookingId': 42,
    'bookingCode': 'BK-20261207-00001',
    'bookingStatus': 'Confirmed',
    'paymentStatus': 'Paid',
    'invoiceStatus': 'Paid',
    'issuedAtUtc': '2026-12-07T08:00:00Z',
    'bookedAtUtc': '2026-12-07T07:45:00Z',
    'currency': 'VND',
    'subtotalAmount': 3500000,
    'discountAmount': 500000,
    'voucherCode': 'WINTER500',
    'voucherName': 'Ưu đãi mùa đông',
    'totalAmount': 3000000,
    'paidAmount': 3000000,
    'remainingAmount': 0,
    'refundedAmount': 0,
    'seller': {
      'companyName': 'Công ty Du lịch Biển Xanh',
      'taxCode': '0401234567',
      'platformName': 'TripMate',
    },
    'buyer': {
      'fullName': 'Nguyễn Văn An',
      'email': 'an.nguyen@test.local',
      'phoneNumber': '0901234567',
    },
    'tour': {
      'tourId': 10,
      'title': 'Tour Đà Nẵng - Hội An 3N2Đ',
      'destinationSummary': 'Đà Nẵng, Hội An',
      'durationDays': 3,
      'departureStartAtUtc': '2026-12-20T01:00:00Z',
      'departureEndAtUtc': '2026-12-22T10:00:00Z',
      'meetingPoint': 'Sân bay Đà Nẵng',
      'ticketCode': 'TK-000042',
      'participantCount': 2,
    },
    'lineItems': [
      {
        'description': 'Vé người lớn',
        'participantType': 'Adult',
        'quantity': 1,
        'unitPrice': 2000000,
        'lineTotal': 2000000,
      },
    ],
    'transactions': [
      {
        'paymentId': 77,
        'receiptNumber': 'RCP-900001',
        'orderCode': 900001,
        'gateway': 'PayOS',
        'gatewayTransactionRef': 'FT263410001',
        'amount': 3000000,
        'currency': 'VND',
        'paidAtUtc': '2026-12-07T08:00:00Z',
        'paymentStage': 'Full',
      },
    ],
  };

  test('parseBookingInvoice parses canonical backend payload', () {
    final invoice = parseBookingInvoice(sampleJson);
    expect(invoice.invoiceNumber, 'INV-BK-20261207-00001');
    expect(invoice.totalAmount, 3000000);
    expect(invoice.voucherCode, 'WINTER500');
    expect(invoice.seller.companyName, 'Công ty Du lịch Biển Xanh');
    expect(invoice.transactions.single.receiptNumber, 'RCP-900001');
  });

  test('BookingInvoiceCubit loads, downloads PDF, and resends email', () async {
    final repo = _FakeBookingInvoiceRepository(
      invoice: parseBookingInvoice(sampleJson),
    );
    final cubit = BookingInvoiceCubit(
      getBookingInvoice: GetBookingInvoiceUseCase(repo),
      downloadBookingInvoicePdf: DownloadBookingInvoicePdfUseCase(repo),
      resendBookingInvoiceEmail: ResendBookingInvoiceEmailUseCase(repo),
    );

    await cubit.load(42);
    expect(cubit.state.status, BookingInvoiceStatus.ready);
    expect(cubit.state.invoice?.invoiceNumber, 'INV-BK-20261207-00001');

    final pdf = await cubit.downloadPdf(42);
    expect(pdf, isNotNull);
    expect(pdf!.length, greaterThan(4));

    await cubit.resendEmail(42);
    expect(cubit.state.feedbackIsError, isFalse);
    expect(cubit.state.feedbackMessage, contains('an.nguyen@test.local'));

    await cubit.close();
  });

  test('BookingInvoiceCubit ignores results after being closed', () async {
    final pending = Completer<void>();
    final repo = _FakeBookingInvoiceRepository(
      invoice: parseBookingInvoice(sampleJson),
      waitForResponse: pending.future,
      resendError: const BookingInvoiceException('Email could not be sent.'),
    );
    final cubit = BookingInvoiceCubit(
      getBookingInvoice: GetBookingInvoiceUseCase(repo),
      downloadBookingInvoicePdf: DownloadBookingInvoicePdfUseCase(repo),
      resendBookingInvoiceEmail: ResendBookingInvoiceEmailUseCase(repo),
    );

    final load = cubit.load(42);
    final pdf = cubit.downloadPdf(42);
    final resend = cubit.resendEmail(42);
    final completion = Future.wait<Object?>([load, pdf, resend]);
    await cubit.close();
    pending.complete();

    final results = await completion;
    expect(results[1], isNull);
  });

  test('BookingInvoiceCubit surfaces resend cooldown failure', () async {
    final repo = _FakeBookingInvoiceRepository(
      invoice: parseBookingInvoice(sampleJson),
      resendError: const BookingInvoiceException(
        'Vui lòng đợi 45 giây trước khi gửi lại email hoá đơn.',
        errorCode: 'invoice.email_cooldown',
      ),
    );
    final cubit = BookingInvoiceCubit(
      getBookingInvoice: GetBookingInvoiceUseCase(repo),
      downloadBookingInvoicePdf: DownloadBookingInvoicePdfUseCase(repo),
      resendBookingInvoiceEmail: ResendBookingInvoiceEmailUseCase(repo),
    );

    await cubit.load(42);
    await cubit.resendEmail(42);
    expect(cubit.state.feedbackIsError, isTrue);
    expect(cubit.state.feedbackMessage, contains('45 giây'));

    await cubit.close();
  });
}

final class _FakeBookingInvoiceRepository implements BookingInvoiceRepository {
  _FakeBookingInvoiceRepository({
    required this.invoice,
    this.resendError,
    this.waitForResponse,
  });

  final BookingInvoice invoice;
  final BookingInvoiceException? resendError;
  final Future<void>? waitForResponse;

  @override
  Future<BookingInvoice> getBookingInvoice(int bookingId) async {
    await waitForResponse;
    return invoice;
  }

  @override
  Future<Uint8List> downloadBookingInvoicePdf(int bookingId) async {
    await waitForResponse;
    return Uint8List.fromList('%PDF-1.7\n'.codeUnits);
  }

  @override
  Future<ResendInvoiceEmailResult> resendBookingInvoiceEmail(
    int bookingId,
  ) async {
    await waitForResponse;
    if (resendError != null) throw resendError!;
    return ResendInvoiceEmailResult(
      invoiceNumber: invoice.invoiceNumber,
      recipientEmail: invoice.buyer.email ?? '',
      sentAtUtc: DateTime.utc(2026, 12, 7, 8, 5),
      deliveryStatus: 'Delivered',
    );
  }
}
