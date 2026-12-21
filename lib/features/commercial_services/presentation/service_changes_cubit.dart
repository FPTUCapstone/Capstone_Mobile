import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_changes.dart';

typedef ChangesState = ({ChangeView? view, bool busy, String? message});

final class ServiceChangesCubit extends Cubit<ChangesState> {
  ServiceChangesCubit(this._service, this.id)
    : super((view: null, busy: false, message: null));
  final ServiceChanges _service;
  final int id;
  Future<void> load() async {
    if (isClosed || state.busy) return;
    emit((view: state.view, busy: true, message: null));
    await _refresh();
  }

  Future<void> _refresh([String? warning]) async {
    try {
      final view = await _service.read(id);
      if (!isClosed) emit((view: view, busy: false, message: warning));
    } catch (e) {
      if (!isClosed) {
        emit((
          view: null,
          busy: false,
          message: e is Failure
              ? e.message
              : 'Không tải được thay đổi. Vui lòng thử lại.',
        ));
      }
    }
  }

  Future<void> propose(ChangeView view, ChangeDraft draft) => _write(
    view,
    () => _service.propose(view, draft),
    'Đã gửi đề xuất. Đơn hiện tại được giữ nguyên cho đến khi đối tác đồng ý.',
  );
  Future<void> decide(
    ChangeView view,
    int changeId,
    String decision,
    String reason,
  ) => _write(
    view,
    () => _service.decide(view, changeId, decision, reason),
    decision == 'accept' ? 'Đã áp dụng thay đổi.' : 'Đã ghi nhận phản hồi.',
  );
  Future<void> _write(
    ChangeView view,
    Future<ChangeView> Function() send,
    String notice,
  ) async {
    if (isClosed ||
        state.busy ||
        state.view?.version != view.version ||
        view.id != id) {
      return;
    }
    emit((view: view, busy: true, message: null));
    try {
      final next = await send();
      if (!isClosed) emit((view: next, busy: false, message: notice));
    } on ArgumentError {
      if (!isClosed) {
        emit((
          view: view,
          busy: false,
          message: 'Kiểm tra lại nội dung thay đổi.',
        ));
      }
    } catch (e) {
      if (!isClosed) {
        await _refresh(
          e is ConflictFailure
              ? e.message
              : 'Chưa xác minh được kết quả. Kiểm tra lịch sử trước khi thử lại.',
        );
      }
    }
  }
}
