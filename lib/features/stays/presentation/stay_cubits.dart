import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:uuid/uuid.dart';

String _failureMessage(Object error, String fallback) =>
    error is Failure ? error.message : fallback;

bool _accessLost(Object error) =>
    error is NotFoundFailure ||
    error is PermissionFailure ||
    error is AuthenticationFailure;

typedef StayLoadState<T> = ({T? data, bool loading, String? error});

final class StayLoadCubit<T> extends Cubit<StayLoadState<T>> {
  StayLoadCubit(this._read) : super((data: null, loading: true, error: null));

  final Future<T> Function() _read;
  int _generation = 0;

  Future<void> load() async {
    final generation = ++_generation;
    emit((data: state.data, loading: true, error: null));
    try {
      final result = await _read();
      if (!isClosed && _generation == generation) {
        emit((data: result, loading: false, error: null));
      }
    } catch (error) {
      if (!isClosed && _generation == generation) {
        emit((
          data: _accessLost(error) ? null : state.data,
          loading: false,
          error: _failureMessage(error, 'Không thể tải dữ liệu lưu trú.'),
        ));
      }
    }
  }
}

typedef StayListState<T> = ({
  List<T> items,
  bool loading,
  bool hasMore,
  String? error,
});

final class StayListCubit<T> extends Cubit<StayListState<T>> {
  StayListCubit(this._read, {required int Function(T) idOf})
    : _idOf = idOf,
      super((items: <T>[], loading: true, hasMore: false, error: null));

  static const _pageSize = 30;
  final Future<List<T>> Function(String? query, int? beforeId) _read;
  final int Function(T) _idOf;
  int _generation = 0;
  String? _query;
  int? _nextBeforeId;
  bool _moreFailed = false;

  Future<void> refresh({String? query}) {
    final trimmed = query?.trim();
    final next = trimmed == null || trimmed.isEmpty ? null : trimmed;
    final unchanged = next == _query;
    _query = next;
    _nextBeforeId = null;
    _moreFailed = false;
    return _load(beforeId: null, current: unchanged ? state.items : <T>[]);
  }

  Future<void> loadMore() async {
    final beforeId = _nextBeforeId;
    if (state.loading || beforeId == null) return;
    await _load(beforeId: beforeId, current: state.items);
  }

  Future<void> retry() => _moreFailed ? loadMore() : refresh(query: _query);

  Future<void> _load({required int? beforeId, required List<T> current}) async {
    final generation = ++_generation;
    emit((items: current, loading: true, hasMore: false, error: null));
    try {
      final page = await _read(_query, beforeId);
      if (isClosed || _generation != generation) return;
      final seen = beforeId == null ? <int>{} : current.map(_idOf).toSet();
      final items = [
        if (beforeId != null) ...current,
        ...page.where((item) => seen.add(_idOf(item))),
      ];
      final last = page.isEmpty ? null : _idOf(page.last);
      _nextBeforeId =
          page.length == _pageSize &&
              last != null &&
              (beforeId == null || last < beforeId)
          ? last
          : null;
      emit((
        items: items,
        loading: false,
        hasMore: _nextBeforeId != null,
        error: null,
      ));
    } catch (error) {
      if (isClosed || _generation != generation) return;
      final accessLost = _accessLost(error);
      if (accessLost) _nextBeforeId = null;
      _moreFailed = !accessLost && beforeId != null;
      emit((
        items: accessLost ? <T>[] : current,
        loading: false,
        hasMore: false,
        error: _failureMessage(error, 'Không thể tải dữ liệu lưu trú.'),
      ));
    }
  }
}

typedef StayDetailState = ({
  StayFacility? facility,
  bool loading,
  String? loadError,
  bool submitting,
  StayInquiry? receipt,
  String? submitError,
});

final class StayDetailCubit extends Cubit<StayDetailState> {
  StayDetailCubit(this._repository, this._poiId)
    : super((
        facility: null,
        loading: true,
        loadError: null,
        submitting: false,
        receipt: null,
        submitError: null,
      ));

  final StayRepository _repository;
  final int _poiId;
  int _generation = 0;
  int _accessEpoch = 0;
  Object? _previousPayload;
  String? _requestKey;

  Future<void> load() async {
    final generation = ++_generation;
    _loading(facility: state.facility, loading: true);
    try {
      final facility = await _repository.facility(_poiId);
      if (!isClosed && _generation == generation) {
        _loading(facility: facility, loading: false);
      }
    } catch (error) {
      if (!isClosed && _generation == generation) {
        final accessLost = _accessLost(error);
        if (accessLost) _accessEpoch++;
        _loading(
          facility: accessLost ? null : state.facility,
          loading: false,
          accessLost: accessLost,
          error: _failureMessage(
            error,
            'Không thể tải thông tin cơ sở lưu trú.',
          ),
        );
      }
    }
  }

  Future<void> submit(StayInquiryDraft draft) async {
    if (state.submitting ||
        state.receipt != null ||
        state.facility?.acceptingRequests == false) {
      return;
    }
    final payload = (
      draft.poiId,
      draft.itineraryId,
      draft.arrival,
      draft.departure,
      draft.guests,
      draft.contactName,
      draft.contact,
      draft.note,
    );
    if (_previousPayload != payload) {
      _previousPayload = payload;
      _requestKey = const Uuid().v4();
    }

    _submitting(submitting: true);
    final accessEpoch = _accessEpoch;
    try {
      final receipt = await _repository.submit(draft, _requestKey!);
      if (!isClosed && _accessEpoch == accessEpoch) {
        _submitting(submitting: false, receipt: receipt);
      }
    } on StayFacilityClosed {
      if (isClosed || _accessEpoch != accessEpoch) return;
      _submitting(
        submitting: false,
        facility: state.facility?.stopAcceptingRequests(),
        error: 'Cơ sở hiện chưa nhận yêu cầu.',
      );
      await load();
    } catch (error) {
      if (!isClosed && _accessEpoch == accessEpoch) {
        _submitting(
          submitting: false,
          error: _failureMessage(error, 'Không thể gửi yêu cầu lưu trú.'),
        );
      }
    }
  }

  void _loading({
    required StayFacility? facility,
    required bool loading,
    bool accessLost = false,
    String? error,
  }) => emit((
    facility: facility,
    loading: loading,
    loadError: error,
    submitting: !accessLost && state.submitting,
    receipt: accessLost ? null : state.receipt,
    submitError: accessLost ? null : state.submitError,
  ));

  void _submitting({
    required bool submitting,
    StayFacility? facility,
    StayInquiry? receipt,
    String? error,
  }) => emit((
    facility: facility ?? state.facility,
    loading: state.loading,
    loadError: state.loadError,
    submitting: submitting,
    receipt: receipt,
    submitError: error,
  ));
}
