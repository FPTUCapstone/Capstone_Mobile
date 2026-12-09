import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';

BookingInvoice parseBookingInvoice(Map<String, dynamic> json) {
  final sellerMap = _asMap(json['seller']);
  final buyerMap = _asMap(json['buyer']);
  final tourMap = _asMap(json['tour']);
  final lineItemsRaw = json['lineItems'] as List<dynamic>? ?? const [];
  final transactionsRaw = json['transactions'] as List<dynamic>? ?? const [];

  return BookingInvoice(
    invoiceNumber: json['invoiceNumber']?.toString() ?? '',
    bookingId: _asInt(json['bookingId']),
    bookingCode: json['bookingCode']?.toString() ?? '',
    bookingStatus: json['bookingStatus']?.toString() ?? '',
    paymentStatus: json['paymentStatus']?.toString() ?? '',
    invoiceStatus: json['invoiceStatus']?.toString() ?? 'Paid',
    issuedAtUtc: _asDateTime(json['issuedAtUtc']),
    bookedAtUtc: _asDateTime(json['bookedAtUtc']),
    currency: json['currency']?.toString() ?? 'VND',
    subtotalAmount: _asNum(json['subtotalAmount']),
    discountAmount: _asNum(json['discountAmount']),
    voucherCode: _asOptionalString(json['voucherCode']),
    voucherName: _asOptionalString(json['voucherName']),
    totalAmount: _asNum(json['totalAmount']),
    paidAmount: _asNum(json['paidAmount']),
    remainingAmount: _asNum(json['remainingAmount']),
    refundedAmount: _asNum(json['refundedAmount']),
    seller: InvoiceSeller(
      companyName: sellerMap['companyName']?.toString() ?? 'TripMate',
      taxCode: _asOptionalString(sellerMap['taxCode']),
      businessLicenseNo: _asOptionalString(sellerMap['businessLicenseNo']),
      contactAddress: _asOptionalString(sellerMap['contactAddress']),
      contactPhone: _asOptionalString(sellerMap['contactPhone']),
      contactEmail: _asOptionalString(sellerMap['contactEmail']),
      platformName: sellerMap['platformName']?.toString() ?? 'TripMate',
    ),
    buyer: InvoiceBuyer(
      fullName: buyerMap['fullName']?.toString() ?? 'Khách hàng TripMate',
      email: _asOptionalString(buyerMap['email']),
      phoneNumber: _asOptionalString(buyerMap['phoneNumber']),
    ),
    tour: InvoiceTourSummary(
      tourId: _asInt(tourMap['tourId']),
      title: tourMap['title']?.toString() ?? '',
      destinationSummary: tourMap['destinationSummary']?.toString() ?? '',
      durationDays: _asInt(tourMap['durationDays'], fallback: 1),
      departureStartAtUtc: _asDateTime(tourMap['departureStartAtUtc']),
      departureEndAtUtc: _asDateTime(tourMap['departureEndAtUtc']),
      meetingPoint: _asOptionalString(tourMap['meetingPoint']),
      ticketCode: _asOptionalString(tourMap['ticketCode']),
      participantCount: _asInt(tourMap['participantCount'], fallback: 1),
    ),
    lineItems: lineItemsRaw
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => InvoiceLineItem(
            description: item['description']?.toString() ?? '',
            participantType: item['participantType']?.toString() ?? 'Standard',
            quantity: _asInt(item['quantity'], fallback: 1),
            unitPrice: _asNum(item['unitPrice']),
            lineTotal: _asNum(item['lineTotal']),
          ),
        )
        .toList(),
    transactions: transactionsRaw
        .whereType<Map<String, dynamic>>()
        .map(
          (tx) => InvoicePaymentItem(
            paymentId: _asInt(tx['paymentId']),
            receiptNumber: tx['receiptNumber']?.toString() ?? '',
            orderCode: _asInt(tx['orderCode']),
            gateway: tx['gateway']?.toString() ?? 'PayOS',
            gatewayTransactionRef: _asOptionalString(
              tx['gatewayTransactionRef'],
            ),
            amount: _asNum(tx['amount']),
            currency: tx['currency']?.toString() ?? 'VND',
            paidAtUtc: _asDateTime(tx['paidAtUtc']),
            paymentStage: tx['paymentStage']?.toString() ?? 'Full',
          ),
        )
        .toList(),
  );
}

ResendInvoiceEmailResult parseResendInvoiceEmailResult(
  Map<String, dynamic> json,
) {
  return ResendInvoiceEmailResult(
    invoiceNumber: json['invoiceNumber']?.toString() ?? '',
    recipientEmail: json['recipientEmail']?.toString() ?? '',
    sentAtUtc: _asDateTime(json['sentAtUtc']),
    deliveryStatus: json['deliveryStatus']?.toString() ?? 'Delivered',
  );
}

Map<String, dynamic> _asMap(dynamic value) =>
    value is Map<String, dynamic> ? value : const <String, dynamic>{};

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

num _asNum(dynamic value) {
  if (value is num) return value;
  return num.tryParse(value?.toString() ?? '') ?? 0;
}

String? _asOptionalString(dynamic value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

DateTime _asDateTime(dynamic value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}
