import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/data/datasources/operator_post_trip_complaint_remote_data_source.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/operator_post_trip_complaint.dart';
import 'package:uuid/uuid.dart';

final class OperatorPostTripComplaintsState {
  const OperatorPostTripComplaintsState({
    this.items = const [],
    this.selectedDetail,
    this.statusFilter,
    this.loading = false,
    this.detailLoading = false,
    this.submitting = false,
    this.error,
    this.feedback,
  });

  final List<OperatorPostTripComplaintItem> items;
  final OperatorPostTripComplaintDetail? selectedDetail;
  final String? statusFilter;
  final bool loading;
  final bool detailLoading;
  final bool submitting;
  final String? error;
  final String? feedback;

  OperatorPostTripComplaintsState copyWith({
    List<OperatorPostTripComplaintItem>? items,
    OperatorPostTripComplaintDetail? selectedDetail,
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
  }) => OperatorPostTripComplaintsState(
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

final class OperatorPostTripComplaintsCubit
    extends Cubit<OperatorPostTripComplaintsState> {
  OperatorPostTripComplaintsCubit(
    this._remote, {
    String Function()? uuidGenerator,
  }) : _uuid = uuidGenerator ?? const Uuid().v4,
       super(const OperatorPostTripComplaintsState());

  final OperatorPostTripComplaintRemoteDataSource _remote;
  final String Function() _uuid;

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
      final items = await _remote.listComplaints(status: statusFilter);
      if (isClosed) return;
      emit(state.copyWith(loading: false, items: items));
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          error: error is Failure
              ? error.message
              : 'Không tải được danh sách khiếu nại sau chuyến đi.',
        ),
      );
    }
  }

  Future<OperatorPostTripComplaintDetail?> openDetail(int complaintId) async {
    if (isClosed) return null;
    emit(state.copyWith(detailLoading: true, clearError: true));
    try {
      final detail = await _remote.getDetail(complaintId);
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
              : 'Không tải được chi tiết khiếu nại.',
        ),
      );
      return null;
    }
  }

  Future<bool> respond({
    required int complaintId,
    required OperatorComplaintResponseAction action,
    num? proposedRefundAmount,
    String? proposalReason,
    String? rejectionReason,
  }) async {
    if (isClosed || state.submitting) return false;
    emit(
      state.copyWith(submitting: true, clearError: true, clearFeedback: true),
    );
    try {
      final result = await _remote.respond(
        complaintId: complaintId,
        idempotencyKey: _uuid(),
        action: action,
        proposedRefundAmount: proposedRefundAmount,
        proposalReason: proposalReason,
        rejectionReason: rejectionReason,
      );
      if (isClosed) return false;
      emit(
        state.copyWith(
          submitting: false,
          feedback:
              'Đã gửi phản hồi cho khiếu nại #${result.complaintId} (${result.status}).',
        ),
      );
      await load(statusFilter: state.statusFilter);
      return true;
    } catch (error) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          submitting: false,
          error: error is Failure
              ? error.message
              : 'Không thể gửi phản hồi khiếu nại.',
        ),
      );
      return false;
    }
  }
}
