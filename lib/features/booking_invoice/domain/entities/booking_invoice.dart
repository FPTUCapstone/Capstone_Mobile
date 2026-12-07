import 'package:equatable/equatable.dart';

final class InvoiceSeller extends Equatable {
  const InvoiceSeller({
    required this.companyName,
    required this.platformName,
    this.taxCode,
    this.businessLicenseNo,
    this.contactAddress,
    this.contactPhone,
    this.contactEmail,
  });

  final String companyName;
  final String? taxCode;
  final String? businessLicenseNo;
  final String? contactAddress;
  final String? contactPhone;
  final String? contactEmail;
  final String platformName;

  @override
  List<Object?> get props => [
    companyName,
    taxCode,
    businessLicenseNo,
    contactAddress,
    contactPhone,
    contactEmail,
    platformName,
  ];
}

final class InvoiceBuyer extends Equatable {
  const InvoiceBuyer({required this.fullName, this.email, this.phoneNumber});

  final String fullName;
  final String? email;
  final String? phoneNumber;

  @override
  List<Object?> get props => [fullName, email, phoneNumber];
}

final class InvoiceTourSummary extends Equatable {
  const InvoiceTourSummary({
    required this.tourId,
    required this.title,
    required this.destinationSummary,
    required this.durationDays,
    required this.departureStartAtUtc,
    required this.departureEndAtUtc,
    required this.participantCount,
    this.meetingPoint,
    this.ticketCode,
  });

  final int tourId;
  final String title;
  final String destinationSummary;
  final int durationDays;
  final DateTime departureStartAtUtc;
  final DateTime departureEndAtUtc;
  final String? meetingPoint;
  final String? ticketCode;
  final int participantCount;

  @override
  List<Object?> get props => [
    tourId,
    title,
    destinationSummary,
    durationDays,
    departureStartAtUtc,
    departureEndAtUtc,
    meetingPoint,
    ticketCode,
    participantCount,
  ];
}

final class InvoiceLineItem extends Equatable {
  const InvoiceLineItem({
    required this.description,
    required this.participantType,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String description;
  final String participantType;
  final int quantity;
  final num unitPrice;
  final num lineTotal;

  @override
  List<Object?> get props => [
    description,
    participantType,
    quantity,
    unitPrice,
    lineTotal,
  ];
}

final class InvoicePaymentItem extends Equatable {
  const InvoicePaymentItem({
    required this.paymentId,
    required this.receiptNumber,
    required this.orderCode,
    required this.gateway,
    required this.amount,
    required this.currency,
    required this.paidAtUtc,
    required this.paymentStage,
    this.gatewayTransactionRef,
  });

  final int paymentId;
  final String receiptNumber;
  final int orderCode;
  final String gateway;
  final String? gatewayTransactionRef;
  final num amount;
  final String currency;
  final DateTime paidAtUtc;
  final String paymentStage;

  @override
  List<Object?> get props => [
    paymentId,
    receiptNumber,
    orderCode,
    gateway,
    gatewayTransactionRef,
    amount,
    currency,
    paidAtUtc,
    paymentStage,
  ];
}

final class BookingInvoice extends Equatable {
  const BookingInvoice({
    required this.invoiceNumber,
    required this.bookingId,
    required this.bookingCode,
    required this.bookingStatus,
    required this.paymentStatus,
    required this.invoiceStatus,
    required this.issuedAtUtc,
    required this.bookedAtUtc,
    required this.currency,
    required this.subtotalAmount,
    required this.discountAmount,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.refundedAmount,
    required this.seller,
    required this.buyer,
    required this.tour,
    required this.lineItems,
    required this.transactions,
    this.voucherCode,
    this.voucherName,
  });

  final String invoiceNumber;
  final int bookingId;
  final String bookingCode;
  final String bookingStatus;
  final String paymentStatus;
  final String invoiceStatus;
  final DateTime issuedAtUtc;
  final DateTime bookedAtUtc;
  final String currency;
  final num subtotalAmount;
  final num discountAmount;
  final String? voucherCode;
  final String? voucherName;
  final num totalAmount;
  final num paidAmount;
  final num remainingAmount;
  final num refundedAmount;
  final InvoiceSeller seller;
  final InvoiceBuyer buyer;
  final InvoiceTourSummary tour;
  final List<InvoiceLineItem> lineItems;
  final List<InvoicePaymentItem> transactions;

  bool get isFullyPaid => invoiceStatus == 'Paid';

  @override
  List<Object?> get props => [
    invoiceNumber,
    bookingId,
    bookingCode,
    bookingStatus,
    paymentStatus,
    invoiceStatus,
    issuedAtUtc,
    bookedAtUtc,
    currency,
    subtotalAmount,
    discountAmount,
    voucherCode,
    voucherName,
    totalAmount,
    paidAmount,
    remainingAmount,
    refundedAmount,
    seller,
    buyer,
    tour,
    lineItems,
    transactions,
  ];
}

final class ResendInvoiceEmailResult extends Equatable {
  const ResendInvoiceEmailResult({
    required this.invoiceNumber,
    required this.recipientEmail,
    required this.sentAtUtc,
    required this.deliveryStatus,
  });

  final String invoiceNumber;
  final String recipientEmail;
  final DateTime sentAtUtc;
  final String deliveryStatus;

  @override
  List<Object?> get props => [
    invoiceNumber,
    recipientEmail,
    sentAtUtc,
    deliveryStatus,
  ];
}

final class BookingInvoiceException implements Exception {
  const BookingInvoiceException(this.message, {this.errorCode});

  final String message;
  final String? errorCode;

  @override
  String toString() => message;
}
