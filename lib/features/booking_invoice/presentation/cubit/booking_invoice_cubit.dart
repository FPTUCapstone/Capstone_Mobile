import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/entities/booking_invoice.dart';
import 'package:trip_mate_mobile/features/booking_invoice/domain/usecases/booking_invoice_use_cases.dart';
import 'package:trip_mate_mobile/features/booking_invoice/presentation/cubit/booking_invoice_state.dart';

final class BookingInvoiceCubit extends Cubit<BookingInvoiceState> {
  BookingInvoiceCubit({
    required GetBookingInvoiceUseCase getBookingInvoice,
    required DownloadBookingInvoicePdfUseCase downloadBookingInvoicePdf,
    required ResendBookingInvoiceEmailUseCase resendBookingInvoiceEmail,
  }) : _getBookingInvoice = getBookingInvoice,
       _downloadBookingInvoicePdf = downloadBookingInvoicePdf,
       _resendBookingInvoiceEmail = resendBookingInvoiceEmail,
       super(const BookingInvoiceState());

  final GetBookingInvoiceUseCase _getBookingInvoice;
  final DownloadBookingInvoicePdfUseCase _downloadBookingInvoicePdf;
  final ResendBookingInvoiceEmailUseCase _resendBookingInvoiceEmail;

  Future<void> load(int bookingId) async {
    emit(
      state.copyWith(
        status: BookingInvoiceStatus.loading,
        clearError: true,
        clearFeedback: true,
      ),
    );
    try {
      final invoice = await _getBookingInvoice(bookingId);

      if (isClosed) return;
      emit(
        state.copyWith(
          status: BookingInvoiceStatus.ready,
          invoice: invoice,
          clearError: true,
        ),
      );
    } on BookingInvoiceException catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: BookingInvoiceStatus.failure,
          errorMessage: e.message,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: BookingInvoiceStatus.failure,
          errorMessage: 'Không thể tải báo cáo hoá đơn. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<Uint8List?> downloadPdf(int bookingId) async {
    if (state.downloadingPdf) return null;
    emit(state.copyWith(downloadingPdf: true, clearFeedback: true));
    try {
      final bytes = await _downloadBookingInvoicePdf(bookingId);

      if (isClosed) return null;
      emit(state.copyWith(downloadingPdf: false));
      return bytes;
    } on BookingInvoiceException catch (e) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          downloadingPdf: false,
          feedbackMessage: e.message,
          feedbackIsError: true,
        ),
      );
      return null;
    } catch (_) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          downloadingPdf: false,
          feedbackMessage: 'Không thể tải tệp PDF hoá đơn. Vui lòng thử lại.',
          feedbackIsError: true,
        ),
      );
      return null;
    }
  }

  Future<void> resendEmail(int bookingId) async {
    if (state.sendingEmail) return;
    emit(state.copyWith(sendingEmail: true, clearFeedback: true));
    try {
      final result = await _resendBookingInvoiceEmail(bookingId);

      if (isClosed) return;
      emit(
        state.copyWith(
          sendingEmail: false,
          feedbackMessage:
              'Đã gửi hoá đơn ${result.invoiceNumber} (kèm PDF) đến ${result.recipientEmail}.',
          feedbackIsError: false,
        ),
      );
    } on BookingInvoiceException catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          sendingEmail: false,
          feedbackMessage: e.message,
          feedbackIsError: true,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          sendingEmail: false,
          feedbackMessage: 'Không thể gửi email hoá đơn lúc này.',
          feedbackIsError: true,
        ),
      );
    }
  }
}
