import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';
import 'package:uuid/uuid.dart';

typedef CommercialBookingState = ({
  bool busy,
  CommercialBookingReceipt? receipt,
  String? error,
  bool refreshAvailability,
});

final class CommercialBookingCubit extends Cubit<CommercialBookingState> {
  CommercialBookingCubit(this._repository)
    : super((
        busy: false,
        receipt: null,
        error: null,
        refreshAvailability: false,
      ));

  final CommercialBookingRepository _repository;
  CommercialBookingRequest? _previousRequest;
  String? _requestKey;

  Future<CommercialServiceCatalogPage> explore({
    required String category,
    String? search,
    int page = 1,
  }) => _repository.explore(category: category, search: search, page: page);
  Future<CommercialServiceDetail> detail(int serviceId) =>
      _repository.detail(serviceId);
  Future<List<CommercialOption>> options(int poiId) =>
      _repository.options(poiId);
  Future<List<CommercialSlot>> availability(int serviceId) =>
      _repository.availability(serviceId);
  Future<List<TravelerServiceRequest>> requests({
    int? beforeId,
    int? itineraryId,
  }) => _repository.requests(beforeId: beforeId, itineraryId: itineraryId);
  Future<TravelerServiceRequest> requestById(int id) =>
      _repository.requestById(id);
  Future<num> cancel(int id, {required num expectedRefund}) =>
      _repository.cancel(id, expectedRefund: expectedRefund);
  Future<ServiceCheckout> createPayment(int id) =>
      _repository.createPayment(id);
  Future<ServicePaymentOutcome> syncPayment(int id) =>
      _repository.syncPayment(id);
  Future<ServicePaymentOutcome> completeMockPayment(int id) =>
      _repository.completeMockPayment(id);

  void clearError() {
    if (state.error != null) {
      emit((
        busy: state.busy,
        receipt: state.receipt,
        error: null,
        refreshAvailability: false,
      ));
    }
  }

  Future<void> submit(CommercialBookingRequest request) async {
    if (state.busy || state.receipt != null) return;
    emit((busy: true, receipt: null, error: null, refreshAvailability: false));
    try {
      if (_previousRequest != request) {
        _previousRequest = request;
        _requestKey = const Uuid().v4();
      }
      final receipt = await _repository.submit(request, _requestKey!);
      if (!isClosed) {
        emit((
          busy: false,
          receipt: receipt,
          error: null,
          refreshAvailability: false,
        ));
      }
    } catch (error) {
      if (!isClosed) {
        emit((
          busy: false,
          receipt: null,
          error: error is Failure ? error.message : 'Không thể gửi yêu cầu.',
          refreshAvailability: error is ConflictFailure,
        ));
      }
    }
  }
}
