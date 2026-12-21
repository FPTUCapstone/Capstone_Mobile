import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';

typedef ServiceFollowupState = ({
  bool busy,
  bool finished,
  int? newBookingId,
  Failure? failure,
});

final class ServiceFollowupCubit extends Cubit<ServiceFollowupState> {
  ServiceFollowupCubit(this._service, this.id, this.data)
    : super((busy: false, finished: false, newBookingId: null, failure: null));
  final ServiceFollowup _service;
  final int id;
  final ServiceFollowupData data;
  Future<void> submit(FollowupAction action) async {
    if (isClosed || state.busy || state.finished || data.id != id) return;
    emit((busy: true, finished: false, newBookingId: null, failure: null));
    try {
      final next = await _service.submit(data, action);
      if (!isClosed) {
        emit((busy: false, finished: true, newBookingId: next, failure: null));
      }
    } catch (e) {
      if (!isClosed) {
        emit((
          busy: false,
          finished: true,
          newBookingId: null,
          failure: e is Failure
              ? e
              : const ServerFailure(
                  'Vui lòng kiểm tra trạng thái mới nhất của đơn.',
                ),
        ));
      }
    }
  }
}
