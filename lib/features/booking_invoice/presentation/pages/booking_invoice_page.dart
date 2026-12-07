import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/app_typography.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';
import 'package:trip_mate_mobile/features/booking_invoice/presentation/cubit/booking_invoice_cubit.dart';
import 'package:trip_mate_mobile/features/booking_invoice/presentation/cubit/booking_invoice_state.dart';
import 'package:trip_mate_mobile/shared/widgets/app_coastal_app_bar.dart';
import 'package:trip_mate_mobile/shared/widgets/app_section_card.dart';

String _formatMoney(num amount, String currency) {
  final rounded = amount.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < rounded.length; i++) {
    if (i > 0 && (rounded.length - i) % 3 == 0) buffer.write('.');
    buffer.write(rounded[i]);
  }
  final normalized = currency.trim().toUpperCase();
  if (normalized == 'VND') {
    buffer.write('₫');
  } else if (normalized.isNotEmpty) {
    buffer.write(' $normalized');
  }
  return buffer.toString();
}

String _formatVietnamDateTime(DateTime utc) {
  final vn = utc.toUtc().add(const Duration(hours: 7));
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${pad(vn.day)}/${pad(vn.month)}/${vn.year} ${pad(vn.hour)}:${pad(vn.minute)}';
}

String _invoiceStatusLabel(String status) => switch (status) {
  'Paid' => 'Đã thanh toán đủ',
  'DepositPaid' => 'Đã đặt cọc giữ chỗ',
  'PartiallyRefunded' => 'Hoàn tiền một phần',
  'Refunded' => 'Đã hoàn tiền',
  _ => status,
};

String _paymentStageLabel(String stage) => switch (stage) {
  'Full' => 'Thanh toán toàn bộ',
  'Deposit' => 'Đặt cọc giữ chỗ',
  'Balance' => 'Tất toán số dư',
  _ => stage,
};

final class BookingInvoicePage extends StatefulWidget {
  const BookingInvoicePage({required this.bookingId, super.key});

  final int bookingId;

  @override
  State<BookingInvoicePage> createState() => _BookingInvoicePageState();
}

final class _BookingInvoicePageState extends State<BookingInvoicePage> {
  @override
  void initState() {
    super.initState();
    context.read<BookingInvoiceCubit>().load(widget.bookingId);
  }

  Future<void> _downloadAndSharePdf(BookingInvoice invoice) async {
    final cubit = context.read<BookingInvoiceCubit>();
    final bytes = await cubit.downloadPdf(widget.bookingId);
    if (bytes == null || !mounted) return;
    await _sharePdf(bytes, invoice);
  }

  Future<void> _sharePdf(Uint8List bytes, BookingInvoice invoice) async {
    final box = context.findRenderObject() as RenderBox?;
    final safeCode = invoice.invoiceNumber.replaceAll(
      RegExp(r'[^A-Za-z0-9\-_]'),
      '',
    );
    final fileName =
        'TripMate-Invoice-${safeCode.isEmpty ? invoice.bookingId : safeCode}.pdf';
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName),
          ],
          fileNameOverrides: [fileName],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Chưa thể lưu hoặc chia sẻ tệp PDF. Vui lòng thử lại.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Scaffold(
      appBar: const AppCoastalAppBar(title: 'Hoá đơn thanh toán'),
      body: BlocConsumer<BookingInvoiceCubit, BookingInvoiceState>(
        listenWhen: (prev, next) =>
            prev.feedbackMessage != next.feedbackMessage &&
            next.feedbackMessage != null,
        listener: (context, state) {
          final msg = state.feedbackMessage;
          if (msg == null) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: state.feedbackIsError ? c.error : c.brandTeal,
            ),
          );
        },
        builder: (context, state) {
          if (state.status == BookingInvoiceStatus.loading) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: AppSpacing.md),
                  Text('Đang tải báo cáo hoá đơn…'),
                ],
              ),
            );
          }

          if (state.status == BookingInvoiceStatus.failure ||
              state.invoice == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 56,
                      color: c.textMuted,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      state.errorMessage ?? 'Không thể hiển thị hoá đơn.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: c.textSecondary),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton.icon(
                      onPressed: () => context.read<BookingInvoiceCubit>().load(
                        widget.bookingId,
                      ),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Thử tải lại'),
                    ),
                  ],
                ),
              ),
            );
          }

          final invoice = state.invoice!;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _InvoiceHeaderBanner(invoice: invoice),
                  const SizedBox(height: AppSpacing.md),
                  _InvoiceActionsBar(
                    invoice: invoice,
                    downloadingPdf: state.downloadingPdf,
                    sendingEmail: state.sendingEmail,
                    onDownloadPdf: () => _downloadAndSharePdf(invoice),
                    onResendEmail: () => context
                        .read<BookingInvoiceCubit>()
                        .resendEmail(widget.bookingId),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _PartyInfoCard(invoice: invoice),
                  const SizedBox(height: AppSpacing.md),
                  _TourSummaryCard(invoice: invoice),
                  const SizedBox(height: AppSpacing.md),
                  _PricingSummaryCard(invoice: invoice),
                  if (invoice.transactions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    _TransactionsCard(invoice: invoice),
                  ],
                  if (invoice.isFullyPaid) ...[
                    const SizedBox(height: AppSpacing.lg),
                    OutlinedButton.icon(
                      onPressed: () => context.push(
                        AppRoutes.bookingETicket(invoice.bookingId),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.brandTeal,
                        side: BorderSide(color: c.borderStrong),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.qr_code_2, size: 18),
                      label: const Text(
                        'Xem vé điện tử QR',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

final class _InvoiceHeaderBanner extends StatelessWidget {
  const _InvoiceHeaderBanner({required this.invoice});

  final BookingInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c.brandTeal, c.brandTeal.withValues(alpha: 0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                invoice.seller.platformName.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: Color(0xFFA7F3D0),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _invoiceStatusLabel(invoice.invoiceStatus),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'HOÁ ĐƠN THANH TOÁN TOUR',
            style: TextStyle(
              fontFamily: AppTypography.displayFont,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Số hoá đơn: ${invoice.invoiceNumber}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Mã đặt tour: ${invoice.bookingCode} • Xuất lúc ${_formatVietnamDateTime(invoice.issuedAtUtc)}',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

final class _InvoiceActionsBar extends StatelessWidget {
  const _InvoiceActionsBar({
    required this.invoice,
    required this.downloadingPdf,
    required this.sendingEmail,
    required this.onDownloadPdf,
    required this.onResendEmail,
  });

  final BookingInvoice invoice;
  final bool downloadingPdf;
  final bool sendingEmail;
  final VoidCallback onDownloadPdf;
  final VoidCallback onResendEmail;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    final hasEmail = invoice.buyer.email?.trim().isNotEmpty == true;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: downloadingPdf ? null : onDownloadPdf,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
            icon: downloadingPdf
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: Text(
              downloadingPdf ? 'Đang tạo PDF…' : 'Lưu / Chia sẻ PDF',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: sendingEmail || !hasEmail ? null : onResendEmail,
            style: OutlinedButton.styleFrom(
              foregroundColor: c.brandTeal,
              side: BorderSide(color: c.borderStrong),
              minimumSize: const Size.fromHeight(46),
            ),
            icon: sendingEmail
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.brandTeal,
                    ),
                  )
                : const Icon(Icons.mail_outline, size: 18),
            label: Text(
              sendingEmail ? 'Đang gửi…' : 'Gửi lại email',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }
}

final class _PartyInfoCard extends StatelessWidget {
  const _PartyInfoCard({required this.invoice});

  final BookingInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ĐƠN VỊ CUNG CẤP DỊCH VỤ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: c.brandTeal,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            invoice.seller.companyName,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          if (invoice.seller.taxCode != null)
            _MetaLine('MST: ${invoice.seller.taxCode}'),
          if (invoice.seller.contactAddress != null)
            _MetaLine(invoice.seller.contactAddress!),
          if (invoice.seller.contactPhone != null)
            _MetaLine('ĐT: ${invoice.seller.contactPhone}'),
          Divider(height: 22, color: c.borderSubtle),
          Text(
            'KHÁCH HÀNG',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: c.brandTeal,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            invoice.buyer.fullName,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          if (invoice.buyer.email != null)
            _MetaLine('Email: ${invoice.buyer.email}'),
          if (invoice.buyer.phoneNumber != null)
            _MetaLine('ĐT: ${invoice.buyer.phoneNumber}'),
          if (invoice.tour.ticketCode != null)
            _MetaLine('Mã vé điện tử: ${invoice.tour.ticketCode}'),
        ],
      ),
    );
  }
}

final class _TourSummaryCard extends StatelessWidget {
  const _TourSummaryCard({required this.invoice});

  final BookingInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CHI TIẾT GÓI TOUR',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: c.brandTeal,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            invoice.tour.title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          AppKeyValueRow(
            label: 'Khởi hành:',
            value: _formatVietnamDateTime(invoice.tour.departureStartAtUtc),
          ),
          const SizedBox(height: 4),
          AppKeyValueRow(
            label: 'Kết thúc:',
            value: _formatVietnamDateTime(invoice.tour.departureEndAtUtc),
          ),
          const SizedBox(height: 4),
          AppKeyValueRow(
            label: 'Số khách:',
            value: '${invoice.tour.participantCount} khách',
          ),
          if (invoice.tour.meetingPoint != null) ...[
            const SizedBox(height: 4),
            AppKeyValueRow(
              label: 'Điểm tập trung:',
              value: invoice.tour.meetingPoint!,
            ),
          ],
        ],
      ),
    );
  }
}

final class _PricingSummaryCard extends StatelessWidget {
  const _PricingSummaryCard({required this.invoice});

  final BookingInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CHI TIẾT THANH TOÁN',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: c.brandTeal,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 10),
          for (final item in invoice.lineItems) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.description,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      Text(
                        '${item.quantity} × ${_formatMoney(item.unitPrice, invoice.currency)}',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                Text(
                  _formatMoney(item.lineTotal, invoice.currency),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Divider(height: 18, color: c.borderSubtle),
          AppKeyValueRow(
            label: 'Tạm tính:',
            value: _formatMoney(invoice.subtotalAmount, invoice.currency),
          ),
          if (invoice.discountAmount > 0) ...[
            const SizedBox(height: 4),
            AppKeyValueRow(
              label: invoice.voucherCode != null
                  ? 'Giảm giá (${invoice.voucherCode}):'
                  : 'Giảm giá:',
              value:
                  '-${_formatMoney(invoice.discountAmount, invoice.currency)}',
            ),
          ],
          const SizedBox(height: 4),
          AppKeyValueRow(
            label: 'Tổng giá trị đơn:',
            value: _formatMoney(invoice.totalAmount, invoice.currency),
          ),
          const SizedBox(height: 6),
          AppKeyValueRow(
            label: 'Đã thanh toán:',
            value: _formatMoney(invoice.paidAmount, invoice.currency),
            isPrice: true,
            isProminent: true,
          ),
          if (invoice.remainingAmount > 0) ...[
            const SizedBox(height: 4),
            AppKeyValueRow(
              label: 'Số dư còn lại:',
              value: _formatMoney(invoice.remainingAmount, invoice.currency),
            ),
          ],
          if (invoice.refundedAmount > 0) ...[
            const SizedBox(height: 4),
            AppKeyValueRow(
              label: 'Đã hoàn tiền:',
              value: _formatMoney(invoice.refundedAmount, invoice.currency),
            ),
          ],
        ],
      ),
    );
  }
}

final class _TransactionsCard extends StatelessWidget {
  const _TransactionsCard({required this.invoice});

  final BookingInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final c = context.tmColors;
    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LỊCH SỬ GIAO DỊCH',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: c.brandTeal,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < invoice.transactions.length; i++) ...[
            if (i > 0) Divider(height: 16, color: c.borderSubtle),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${invoice.transactions[i].receiptNumber} • ${invoice.transactions[i].gateway}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_paymentStageLabel(invoice.transactions[i].paymentStage)} • ${_formatVietnamDateTime(invoice.transactions[i].paidAtUtc)}',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                      if (invoice.transactions[i].gatewayTransactionRef != null)
                        Text(
                          'Ref: ${invoice.transactions[i].gatewayTransactionRef}',
                          style: TextStyle(fontSize: 11, color: c.textMuted),
                        ),
                    ],
                  ),
                ),
                Text(
                  _formatMoney(
                    invoice.transactions[i].amount,
                    invoice.transactions[i].currency,
                  ),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: c.brandTeal,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

final class _MetaLine extends StatelessWidget {
  const _MetaLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, color: context.tmColors.textSecondary),
      ),
    );
  }
}
