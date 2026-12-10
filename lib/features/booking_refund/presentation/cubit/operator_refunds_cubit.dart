import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/booking_refund/data/datasources/operator_refund_remote_data_source.dart';
import 'package:trip_mate_mobile/features/booking_refund/domain/entities/operator_refund.dart';

final class OperatorRefundsState {
  const OperatorRefundsState({
    this.items = const [],
    this.selectedDetail,
    this.statusFilter,
    this.loading = false,
    this.detailLoading = false,
    this.submitting = false,
    this.error,
    this.feedback,
  });

  final List<OperatorRefundListItem> items;
  final OperatorRefundDetail? selectedDetail;
  final String? statusFilter;
  final bool loading;
  final bool detailLoading;
  final bool submitting;
  final String? error;
  final String? feedback;

  OperatorRefundsState copyWith({
    List<OperatorRefundListItem>? items,
    OperatorRefundDetail? selectedDetail,
    bool clearSelectedDetail = false,
    String? statusFilter,
    bool clearStatusFilter = false,
    bool? loading,
    bool? detailLoading,
    bool? submitting,
    String? error,
    bool clearError = false,
    String? feedback,
    bool clearFeedback = false,
  }) => OperatorRefundsState(
    items: items ?? this.items,
    selectedDetail: clearSelectedDetail
        ? null
        : selectedDetail ?? this.selectedDetail,
    statusFilter: clearStatusFilter ? null : statusFilter ?? this.statusFilter,
    loading: loading ?? this.loading,
    detailLoading: detailLoading ?? this.detailLoading,
    submitting: submitting ?? this.submitting,
    error: clearError ? null : error ?? this.error,
    feedback: clearFeedback ? null : feedback ?? this.feedback,
  );
}

final class OperatorRefundsCubit extends Cubit<OperatorRefundsState> {
  OperatorRefundsCubit(this._remote) : super(const OperatorRefundsState());

  final OperatorRefundRemoteDataSource _remote;

  Future<void> load({String? statusFilter}) async {
    if (isClosed) return;
    emit(
      state.copyWith(
        loading: true,
        statusFilter: statusFilter,
        clearStatusFilter: statusFilter == null,
        clearError: true,
      ),
    );
    try {
      final items = await _remote.listRefunds(status: statusFilter);
      if (isClosed) return;
      emit(state.copyWith(loading: false, items: items));
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          error: error is Failure
              ? error.message
              : 'Không tải được danh sách yêu cầu hoàn tiền.',
        ),
      );
    }
  }

  Future<OperatorRefundDetail?> openDetail(int refundId) async {
    if (isClosed) return null;
    emit(state.copyWith(detailLoading: true, clearError: true));
    try {
      final detail = await _remote.getRefundDetail(refundId);
      if (isClosed) return null;
      emit(state.copyWith(detailLoading: false, selectedDetail: detail));
      return detail;
    } catch (error) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          detailLoading: false,
          error: error is Failure
              ? error.message
              : 'Không tải được chi tiết yêu cầu hoàn tiền.',
        ),
      );
      return null;
    }
  }

  Future<bool> confirmRefund(int refundId) async {
    if (isClosed || state.submitting) return false;
    emit(
      state.copyWith(submitting: true, clearError: true, clearFeedback: true),
    );
    try {
      final result = await _remote.confirmRefund(refundId);
      if (isClosed) return false;
      emit(
        state.copyWith(
          submitting: false,
          feedback:
              'Đã xác nhận hoàn tiền #${result.refundId} (${result.status}).',
        ),
      );
      await load(statusFilter: state.statusFilter);
      if (state.selectedDetail?.refundId == refundId) {
        await openDetail(refundId);
      }
      return true;
    } catch (error) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          submitting: false,
          error: error is Failure
              ? error.message
              : 'Không thể xác nhận hoàn tiền.',
        ),
      );
      return false;
    }
  }

  Future<bool> reportReturn(int refundId, String returnReference) async {
    final trimmed = returnReference.trim();
    if (trimmed.isEmpty) {
      emit(state.copyWith(error: 'Vui lòng nhập mã giao dịch chuyển hoàn.'));
      return false;
    }
    if (isClosed || state.submitting) return false;
    emit(
      state.copyWith(submitting: true, clearError: true, clearFeedback: true),
    );
    try {
      final result = await _remote.reportReturn(
        refundId,
        returnReference: trimmed,
      );
      if (isClosed) return false;
      emit(
        state.copyWith(
          submitting: false,
          feedback:
              'Đã ghi nhận mã chuyển hoàn ${result.returnReference} (${result.status}).',
        ),
      );
      await load(statusFilter: state.statusFilter);
      if (state.selectedDetail?.refundId == refundId) {
        await openDetail(refundId);
      }
      return true;
    } catch (error) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          submitting: false,
          error: error is Failure
              ? error.message
              : 'Không thể báo cáo chuyển hoàn.',
        ),
      );
      return false;
    }
  }
}
