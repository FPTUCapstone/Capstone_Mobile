import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_operations.dart';

typedef OperationsState = ({ServiceRecord? record, bool busy, String? message});

final class ServiceOperationsCubit extends Cubit<OperationsState> {
  ServiceOperationsCubit(this._operations, this.id)
    : super((record: null, busy: false, message: null));
  final ServiceOperations _operations;
  final int id;

  Future<void> load() async {
    if (state.busy || isClosed) return;
    emit((record: state.record, busy: true, message: null));
    await _refresh();
  }

  Future<void> _refresh([String? warning]) async {
    try {
      final record = await _operations.read(id);
      if (!isClosed) emit((record: record, busy: false, message: warning));
    } catch (error) {
      if (!isClosed) {
        emit((
          record: null,
          busy: false,
          message:
              warning ??
              (error is Failure ? error.message : 'Không tải được biên bản.'),
        ));
      }
    }
  }

  Future<void> submit(String version, String action, String note) async {
    final record = state.record;
    if (isClosed ||
        state.busy ||
        record == null ||
        record.version != version ||
        !record.allows(action)) {
      return;
    }
    if (note.trim().length > 600 ||
        (needsExplanation(action) && note.trim().length < 5)) {
      return;
    }
    emit((record: record, busy: true, message: null));
    try {
      final next = await _operations.submit(record, action, note);
      if (!isClosed) emit((record: next, busy: false, message: null));
    } catch (error) {
      if (!isClosed) {
        await _refresh(
          error is ConflictFailure
              ? error.message
              : 'Chưa xác minh được kết quả. Kiểm tra lịch sử trước khi thử lại.',
        );
      }
    }
  }
}
