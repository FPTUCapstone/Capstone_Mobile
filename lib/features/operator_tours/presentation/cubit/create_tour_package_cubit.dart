import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_draft.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/create_tour_package_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/load_tour_package_options_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/tour_package_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/create_tour_package_state.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/services/tour_image_picker.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_detail_use_case.dart';
import 'package:uuid/uuid.dart';

/// Editor state for one tour package: creates a new draft, or loads, updates, photographs and
/// submits an existing one. The server is the source of truth; nothing is reported as saved
/// until the server confirmed it.
final class CreateTourPackageCubit extends Cubit<CreateTourPackageState> {
  CreateTourPackageCubit({
    required CreateTourPackageUseCase createTour,
    required LoadTourPackageOptionsUseCase loadOptions,
    GetTourPackageUseCase? getTour,
    UpdateTourPackageUseCase? updateTour,
    ManagePendingTourChangeUseCase? pendingChanges,
    DeleteTourPackageUseCase? deleteTour,
    AddTourDepartureUseCase? addDeparture,
    SubmitTourForReviewUseCase? submitForReview,
    ManageTourMediaUseCase? media,
    GetPoiDetailUseCase? getPoiDetail,
    TourImagePicker? imagePicker,
    EvaluateTourItineraryWarningsUseCase? evaluateWarnings,
  }) : _createTour = createTour,
       _loadOptions = loadOptions,
       _getTour = getTour,
       _updateTour = updateTour,
       _pendingChanges = pendingChanges,
       _deleteTour = deleteTour,
       _addDeparture = addDeparture,
       _submitForReview = submitForReview,
       _media = media,
       _getPoiDetail = getPoiDetail,
       _imagePicker = imagePicker,
       _evaluateWarnings = evaluateWarnings,
       super(const CreateTourPackageState());
  final CreateTourPackageUseCase _createTour;
  final LoadTourPackageOptionsUseCase _loadOptions;
  final GetTourPackageUseCase? _getTour;
  final UpdateTourPackageUseCase? _updateTour;
  final ManagePendingTourChangeUseCase? _pendingChanges;
  final DeleteTourPackageUseCase? _deleteTour;
  final AddTourDepartureUseCase? _addDeparture;
  final SubmitTourForReviewUseCase? _submitForReview;
  final ManageTourMediaUseCase? _media;
  final GetPoiDetailUseCase? _getPoiDetail;
  final TourImagePicker? _imagePicker;
  final EvaluateTourItineraryWarningsUseCase? _evaluateWarnings;
  int _detailEpoch = 0;
  int _warningEpoch = 0;
  Timer? _warningTimer;
  String? _pendingIdempotencyKey;
  String? _pendingPayload;
  String? _pendingUploadKey;
  String? _pendingUploadFingerprint;
  String? _pendingDepartureKey;
  String? _pendingDeparturePayload;

  /// Loads the destination and cancellation-policy catalogues. Safe to retry.
  Future<void> loadOptions() async {
    if (isClosed) return;
    emit(
      state.copyWith(
        optionsStatus: TourPackageOptionsStatus.loading,
        optionsFailure: null,
      ),
    );
    try {
      final options = await _loadOptions();
      if (!isClosed) {
        emit(
          state.copyWith(
            optionsStatus: TourPackageOptionsStatus.ready,
            options: options,
          ),
        );
      }
    } on Failure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            optionsStatus: TourPackageOptionsStatus.failure,
            optionsFailure: failure,
          ),
        );
      }
    }
  }

  /// Loads an existing package with its photos and readiness for editing or viewing.
  Future<void> loadDetail(int tourId) async {
    if (state.pendingChangeId != null) {
      await reloadPendingChange();
      return;
    }
    if (isClosed || state.mutationBusy) return;
    emit(
      state.copyWith(
        detailStatus: TourPackageDetailStatus.loading,
        detailFailure: null,
      ),
    );
    try {
      await _refreshDetail(tourId);
      if (!isClosed && state.reviewStatus == TourReviewStatus.uncertain) {
        emit(
          state.copyWith(
            reviewStatus: state.detail!.status.isEditable
                ? TourReviewStatus.idle
                : TourReviewStatus.submitted,
            reviewFailure: null,
          ),
        );
      }
    } on Failure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            detailStatus: TourPackageDetailStatus.failure,
            detailFailure: failure,
          ),
        );
      }
    }
  }

  Future<void> _refreshDetail(int tourId) async {
    if (isClosed) return;
    final getTour = _getTour;
    final media = _media;
    if (getTour == null || media == null) {
      throw const UnknownFailure();
    }
    final epoch = ++_detailEpoch;
    final detail = await getTour(tourId);
    if (isClosed || epoch != _detailEpoch) return;
    // Detail is authoritative even when the optional photo refresh is unavailable.
    var photos = state.media;
    try {
      photos = await media.list(tourId);
    } on Object {
      // Preserve the last known photos; a read failure cannot undo a mutation.
    }
    final names = await _resolvePoiNames({
      for (final item in detail.itineraryItems) item.poiId,
    }, state.poiNames);
    if (isClosed || epoch != _detailEpoch) return;
    if (state.reviewStatus == TourReviewStatus.submitted &&
        detail.status.isEditable) {
      emit(state.copyWith(detailStatus: TourPackageDetailStatus.ready));
      return;
    }
    _warningTimer?.cancel();
    _warningEpoch++;
    emit(
      state.copyWith(
        detailStatus: TourPackageDetailStatus.ready,
        detail: detail,
        media: photos,
        poiNames: names,
        liveWarnings: detail.warnings,
        liveLegs: const <TourItineraryLeg>[],
        warningsChecking: false,
        warningsFailure: null,
      ),
    );
  }

  Future<Map<int, String>> _resolvePoiNames(
    Set<int> ids,
    Map<int, String> known,
  ) async {
    final lookup = _getPoiDetail;
    final names = Map<int, String>.of(known);
    if (lookup == null) return names;
    await Future.wait([
      for (final id in ids.where((id) => !names.containsKey(id)))
        () async {
          try {
            names[id] = (await lookup(id)).name;
          } on Object {
            // A name is cosmetic; the editor falls back to "Point of interest #id".
          }
        }(),
    ]);
    return names;
  }

  Future<void> openPendingChange() async {
    final live = state.detail;
    final pendingChanges = _pendingChanges;
    if (isClosed ||
        state.mutationBusy ||
        state.pendingChangeId != null ||
        live == null ||
        !live.status.supportsPendingChange ||
        pendingChanges == null) {
      return;
    }
    emit(
      state.copyWith(status: CreateTourPackageStatus.submitting, failure: null),
    );
    try {
      final (id, rawProposed) = await pendingChanges.open(live.id);
      if (isClosed) return;
      final proposed = reconcilePendingChangeDepartures(rawProposed, live);
      final names = await _resolvePoiNames({
        for (final item in proposed.itineraryItems) item.poiId,
      }, state.poiNames);
      if (isClosed) return;
      emit(
        state.copyWith(
          status: CreateTourPackageStatus.initial,
          detail: proposed,
          pendingChangeId: id,
          poiNames: names,
        ),
      );
    } on Failure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            status: CreateTourPackageStatus.failure,
            failure: failure,
          ),
        );
      }
    }
  }

  Future<void> _savePendingChange(
    TourPackageDetail detail,
    int changeId,
    TourPackageDraft draft, {
    required bool submit,
  }) async {
    final pendingChanges = _pendingChanges!;
    if (submit) {
      emit(
        state.copyWith(
          reviewStatus: TourReviewStatus.submitting,
          reviewFailure: null,
        ),
      );
    } else {
      emit(
        state.copyWith(
          status: CreateTourPackageStatus.submitting,
          failure: null,
        ),
      );
    }
    var submitStarted = false;
    try {
      await pendingChanges.save(detail.id, changeId, draft);
      if (isClosed) return;
      if (submit) {
        submitStarted = true;
        await pendingChanges.submit(detail.id, changeId);
        if (!isClosed) {
          emit(
            state.copyWith(
              detail: detail.submitted(),
              reviewStatus: TourReviewStatus.submitted,
            ),
          );
        }
      } else {
        emit(
          state.copyWith(
            status: CreateTourPackageStatus.success,
            tourId: detail.id,
          ),
        );
      }
    } on Failure catch (failure) {
      if (isClosed) return;
      if (!submit) {
        emit(
          state.copyWith(
            status: CreateTourPackageStatus.failure,
            failure: failure,
          ),
        );
        return;
      }
      if (submitStarted &&
          (failure is NetworkFailure ||
              failure is ServerFailure ||
              failure is UnknownFailure ||
              failure is ConflictFailure)) {
        emit(
          state.copyWith(
            reviewStatus: TourReviewStatus.uncertain,
            reviewFailure: failure,
          ),
        );
        await reloadPendingChange();
      } else {
        emit(
          state.copyWith(
            reviewStatus: TourReviewStatus.failure,
            reviewFailure: failure,
          ),
        );
      }
    }
  }

  Future<void> reloadPendingChange() async {
    final tourId = state.detail?.id;
    if (isClosed ||
        state.mutationBusy ||
        tourId == null ||
        state.pendingChangeId == null) {
      return;
    }
    emit(
      state.copyWith(status: CreateTourPackageStatus.submitting, failure: null),
    );
    try {
      final live = state.detail;
      final (id, rawProposed) = await _pendingChanges!.current(tourId);
      if (isClosed) return;
      final proposed = live == null
          ? rawProposed
          : reconcilePendingChangeDepartures(rawProposed, live);
      emit(
        state.copyWith(
          status: CreateTourPackageStatus.initial,
          detail: proposed,
          pendingChangeId: id,
          reviewStatus: proposed.status == TourPackageStatus.pending
              ? TourReviewStatus.submitted
              : TourReviewStatus.idle,
          reviewFailure: null,
        ),
      );
    } on Failure catch (failure) {
      if (!isClosed) {
        emit(
          state.copyWith(
            status: CreateTourPackageStatus.failure,
            failure: failure,
          ),
        );
      }
    }
  }

  int? _createdDraftId;
  final _queuedPhotos = <QueuedTourPhoto>[];

  List<QueuedTourPhoto> get queuedPhotos => List.unmodifiable(_queuedPhotos);

  Future<void> pickDraftPhoto() async {
    final picker = _imagePicker;
    if (picker == null ||
        _media == null ||
        state.mutationBusy ||
        state.locked) {
      return;
    }
    emit(state.copyWith(mediaBusy: true, mediaFailure: null));
    try {
      final image = await picker.pickImage();
      if (!isClosed && image != null && _queuedPhotos.length < 10) {
        _queuedPhotos.add(QueuedTourPhoto(image, const Uuid().v4()));
      }
    } on TourImageReadFailure {
      if (!isClosed) {
        emit(
          state.copyWith(
            mediaFailure: const ValidationFailure(
              'Vui lòng chọn ảnh JPG hoặc PNG tối đa 5 MB.',
            ),
          ),
        );
      }
    } on Object catch (error) {
      if (!isClosed) {
        emit(state.copyWith(mediaFailure: ErrorMapper.toFailure(error)));
      }
    } finally {
      if (!isClosed) emit(state.copyWith(mediaBusy: false));
    }
  }

  void reorderDraftPhoto(int index, int target) {
    if (state.mutationBusy || _queuedPhotos[index].attempted) return;
    if (_queuedPhotos[target].attempted) return;
    _queuedPhotos.insert(target, _queuedPhotos.removeAt(index));
  }

  void removeDraftPhoto(int index) {
    if (state.mutationBusy || _queuedPhotos[index].attempted) return;
    _queuedPhotos.removeAt(index);
  }

  Future<void> _uploadDraftPhotos(int id) async {
    var isCover = !_draftCoverUploaded;
    while (_queuedPhotos.isNotEmpty && !isClosed) {
      final photo = _queuedPhotos.first;
      photo.attempted = true;
      await _media!.upload(
        id,
        photo.image,
        altText: photo.image.fileName,
        caption: photo.caption.trim().isEmpty ? null : photo.caption.trim(),
        makePrimary: isCover,
        idempotencyKey: photo.key,
      );
      _queuedPhotos.removeAt(0);
      _draftCoverUploaded = true;
      isCover = false;
    }
  }

  bool _draftCoverUploaded = false;

  bool get draftCoverUploaded => _draftCoverUploaded;

  /// Creates a new draft, or replaces the editable data of the loaded package.
  Future<void> submit(TourPackageDraft draft) async {
    if (isClosed || state.mutationBusy || state.locked) return;
    final changeId = state.pendingChangeId;
    if (changeId != null) {
      await _savePendingChange(state.detail!, changeId, draft, submit: false);
      return;
    }
    _detailEpoch++;
    emit(
      state.copyWith(status: CreateTourPackageStatus.submitting, failure: null),
    );
    try {
      final existing = state.detail;
      final int id;
      if (existing == null) {
        if (_createdDraftId case final savedId?) {
          id = savedId;
          await _requireUpdate()(id, draft);
        } else {
          id = await _createWithStableKey(draft);
          _createdDraftId = id;
        }
        await _uploadDraftPhotos(id);
        _createdDraftId = null;
        _draftCoverUploaded = false;
      } else {
        await _requireUpdate()(existing.id, draft);
        if (isClosed) return;
        try {
          await _refreshDetail(existing.id);
        } on Object {
          // The server already confirmed the save.
        }
        id = existing.id;
      }
      if (!isClosed) {
        emit(
          state.copyWith(status: CreateTourPackageStatus.success, tourId: id),
        );
      }
    } on Object catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            status: CreateTourPackageStatus.failure,
            tourId: _createdDraftId,
            failure: _createdDraftId != null && _queuedPhotos.isNotEmpty
                ? const ValidationFailure(
                    'Bản nháp đã lưu nhưng chưa tải được ảnh. Bấm Thử tải ảnh lại để dùng các ảnh đã chọn.',
                  )
                : ErrorMapper.toFailure(error),
          ),
        );
      }
    }
  }

  Future<int> _createWithStableKey(TourPackageDraft draft) async {
    // The same payload retried after a failed/lost response reuses its key, so the
    // server replays the original draft; any edit starts a new operation.
    final payload = jsonEncode(draft.toJson());
    if (_pendingPayload != payload) {
      _pendingPayload = payload;
      _pendingIdempotencyKey = const Uuid().v4();
    }
    final id = await _createTour(draft, _pendingIdempotencyKey!);
    _pendingIdempotencyKey = null;
    _pendingPayload = null;
    return id;
  }

  UpdateTourPackageUseCase _requireUpdate() =>
      _updateTour ?? (throw const UnknownFailure());

  /// Saves the form, then asks the server to move the package to review. The server decides
  /// whether the prerequisites are met; a refusal leaves the package a Draft.
  Future<void> saveAndSubmitForReview(
    TourPackageDraft draft, {
    String? submissionNote,
  }) async {
    final existing = state.detail;
    final changeId = state.pendingChangeId;
    if (changeId != null) {
      if (isClosed || state.mutationBusy || state.locked) return;
      await _savePendingChange(existing!, changeId, draft, submit: true);
      return;
    }
    final submit = _submitForReview;
    if (isClosed ||
        existing == null ||
        submit == null ||
        state.mutationBusy ||
        state.locked) {
      return;
    }
    final note = normalizeSubmissionNote(submissionNote);
    if (note != null && note.length > 4000) {
      emit(
        state.copyWith(
          reviewStatus: TourReviewStatus.failure,
          reviewFailure: const ValidationFailure(
            'Vui lòng rút gọn ghi chú gửi duyệt xuống tối đa 4.000 ký tự.',
          ),
        ),
      );
      return;
    }
    _detailEpoch++;
    emit(
      state.copyWith(
        reviewStatus: TourReviewStatus.submitting,
        reviewFailure: null,
      ),
    );
    var sent = false;
    try {
      await _requireUpdate()(existing.id, draft);
      if (isClosed) return;
      sent = true;
      final result = await submit(existing.id, submissionNote: note);
      if (isClosed) return;
      // Retain the acknowledged Pending state independently of subsequent reads.
      emit(
        state.copyWith(
          detail: existing.submitted(note: note, atUtc: result.submittedAtUtc),
          reviewStatus: TourReviewStatus.submitted,
          reviewFailure: null,
        ),
      );
      try {
        await _refreshDetail(existing.id);
      } on Object {
        // Submission is already confirmed; refresh is best effort.
      }
    } on Object catch (error) {
      if (isClosed) return;
      final failure = ErrorMapper.toFailure(error);
      var reconciled = false;
      try {
        await _refreshDetail(existing.id);
        reconciled = true;
      } on Object {
        // A lost response may have committed. Lock until an authoritative reload.
      }
      if (isClosed) return;
      if (sent && state.detail?.status == TourPackageStatus.pending) {
        emit(
          state.copyWith(
            reviewStatus: TourReviewStatus.submitted,
            reviewFailure: null,
          ),
        );
      } else if (sent &&
          !reconciled &&
          (failure is NetworkFailure ||
              failure is ServerFailure ||
              failure is UnknownFailure ||
              failure is ConflictFailure)) {
        emit(
          state.copyWith(
            reviewStatus: TourReviewStatus.uncertain,
            reviewFailure: const NetworkFailure(
              'Chưa thể xác nhận trạng thái gửi duyệt. Vui lòng tải lại gói tour trước khi thử lại.',
            ),
          ),
        );
      } else {
        emit(
          state.copyWith(
            reviewStatus: TourReviewStatus.failure,
            reviewFailure: failure,
          ),
        );
      }
    }
  }

  /// Picks one image and uploads it. The first image becomes the cover photo.
  Future<void> addImage() async {
    final detail = state.detail;
    final media = _media;
    final picker = _imagePicker;
    if (isClosed ||
        detail == null ||
        media == null ||
        picker == null ||
        state.pendingChangeId != null ||
        state.mutationBusy ||
        state.locked) {
      return;
    }
    _detailEpoch++;
    emit(state.copyWith(mediaBusy: true, mediaFailure: null));
    try {
      final image = await picker.pickImage();
      if (isClosed) return;
      if (image == null) {
        emit(state.copyWith(mediaBusy: false));
        return;
      }
      // One key per picked file: retrying the same file after a lost response replays the upload.
      final fingerprint = '${image.fileName}:${image.bytes.length}';
      if (_pendingUploadFingerprint != fingerprint) {
        _pendingUploadFingerprint = fingerprint;
        _pendingUploadKey = const Uuid().v4();
      }
      await media.upload(
        detail.id,
        image,
        altText: '${detail.title} - ${image.fileName}',
        makePrimary: state.media.isEmpty,
        idempotencyKey: _pendingUploadKey!,
      );
      _pendingUploadFingerprint = null;
      _pendingUploadKey = null;
      await _afterMediaChange(detail.id);
    } on TourImageReadFailure {
      if (isClosed) return;
      emit(
        state.copyWith(
          mediaBusy: false,
          mediaFailure: const ValidationFailure(
            'Vui lòng chọn ảnh định dạng JPG hoặc PNG dung lượng tối đa 5 MB.',
          ),
        ),
      );
    } on Object catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          mediaBusy: false,
          mediaFailure: ErrorMapper.toFailure(error),
        ),
      );
    }
  }

  Future<void> setPrimaryImage(int mediaId) =>
      _mediaAction((media, tourId) => media.setPrimary(tourId, mediaId));

  Future<void> deleteImage(int mediaId) =>
      _mediaAction((media, tourId) => media.delete(tourId, mediaId));

  Future<void> _mediaAction(
    Future<void> Function(ManageTourMediaUseCase media, int tourId) action,
  ) async {
    final detail = state.detail;
    final media = _media;
    if (isClosed ||
        detail == null ||
        media == null ||
        state.pendingChangeId != null ||
        state.mutationBusy ||
        state.locked) {
      return;
    }
    _detailEpoch++;
    emit(state.copyWith(mediaBusy: true, mediaFailure: null));
    try {
      await action(media, detail.id);
      await _afterMediaChange(detail.id);
    } on Object catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          mediaBusy: false,
          mediaFailure: ErrorMapper.toFailure(error),
        ),
      );
    }
  }

  Future<void> _afterMediaChange(int tourId) async {
    if (isClosed) return;
    try {
      await _refreshDetail(tourId);
    } on Object {
      // The media mutation succeeded even if its follow-up refresh did not.
    }
    if (!isClosed) emit(state.copyWith(mediaBusy: false));
  }

  /// Reopens/adds a new departure on a live published package without cloning a new version.
  Future<TourDepartureDetail?> reopenDeparture(
    TourScheduleDraft departure,
  ) async {
    final detail = state.detail;
    final addDeparture = _addDeparture;
    if (isClosed ||
        detail == null ||
        !detail.isLivePublished ||
        addDeparture == null ||
        state.mutationBusy) {
      return null;
    }
    _detailEpoch++;
    emit(state.copyWith(departureBusy: true, departureFailure: null));
    try {
      final fingerprint = jsonEncode(departure.toJson());
      if (_pendingDeparturePayload != fingerprint) {
        _pendingDeparturePayload = fingerprint;
        _pendingDepartureKey = const Uuid().v4();
      }
      final added = await addDeparture(
        detail.id,
        departure,
        _pendingDepartureKey!,
      );
      _pendingDeparturePayload = null;
      _pendingDepartureKey = null;
      if (isClosed) return added;
      try {
        await _refreshDetail(detail.id);
      } on Object {
        // Departure creation already succeeded on server.
      }
      if (!isClosed) emit(state.copyWith(departureBusy: false));
      return added;
    } on Object catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            departureBusy: false,
            departureFailure: ErrorMapper.toFailure(error),
          ),
        );
      }
      return null;
    }
  }

  /// Deletes an editable Draft tour package.
  Future<bool> deleteDraft() async {
    final detail = state.detail;
    final deleteTour = _deleteTour;
    final changeId = state.pendingChangeId;
    if (isClosed ||
        detail == null ||
        (changeId == null
            ? detail.status != TourPackageStatus.draft || deleteTour == null
            : state.locked) ||
        state.mutationBusy) {
      return false;
    }
    _detailEpoch++;
    emit(state.copyWith(deleting: true, deleteFailure: null));
    try {
      if (changeId == null) {
        await deleteTour!(detail.id);
      } else {
        await _pendingChanges!.discard(detail.id, changeId);
        if (isClosed) return true;
        emit(
          state.copyWith(
            status: CreateTourPackageStatus.initial,
            detailStatus: TourPackageDetailStatus.idle,
            pendingChangeId: null,
            reviewStatus: TourReviewStatus.idle,
            deleting: false,
          ),
        );
        await loadDetail(detail.id);
        return true;
      }
      if (!isClosed) {
        emit(state.copyWith(deleting: false, deleted: true));
      }
      return true;
    } on Object catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            deleting: false,
            deleteFailure: ErrorMapper.toFailure(error),
          ),
        );
      }
      return false;
    }
  }

  /// Debounces a live itinerary feasibility check while the operator edits stops or transport mode.
  void scheduleItineraryWarnings(
    TourItineraryWarningsEvaluationRequest request,
  ) {
    if (isClosed || _evaluateWarnings == null) return;
    _warningTimer?.cancel();
    // Invalidate the previous request at edit time, before this debounce fires.
    _warningEpoch++;
    if (request.itineraryItems.isEmpty) {
      emit(
        state.copyWith(
          liveWarnings: const <TourWarning>[],
          liveLegs: const <TourItineraryLeg>[],
          warningsChecking: false,
          warningsFailure: null,
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        liveWarnings: const <TourWarning>[],
        liveLegs: const <TourItineraryLeg>[],
        warningsChecking: true,
        warningsFailure: null,
      ),
    );
    _warningTimer = Timer(
      const Duration(milliseconds: 350),
      () => evaluateItineraryWarningsNow(request),
    );
  }

  /// Evaluates itinerary warnings immediately with a monotonic epoch guard against stale responses.
  Future<void> evaluateItineraryWarningsNow(
    TourItineraryWarningsEvaluationRequest request,
  ) async {
    final evaluator = _evaluateWarnings;
    if (isClosed || evaluator == null) return;
    _warningTimer?.cancel();
    if (request.itineraryItems.isEmpty) {
      _warningEpoch++;
      emit(
        state.copyWith(
          liveWarnings: const <TourWarning>[],
          liveLegs: const <TourItineraryLeg>[],
          warningsChecking: false,
          warningsFailure: null,
        ),
      );
      return;
    }
    final epoch = ++_warningEpoch;
    emit(
      state.copyWith(
        liveWarnings: const <TourWarning>[],
        liveLegs: const <TourItineraryLeg>[],
        warningsChecking: true,
        warningsFailure: null,
      ),
    );
    try {
      final evaluation = await evaluator(request);
      if (isClosed || epoch != _warningEpoch) return;
      emit(
        state.copyWith(
          liveWarnings: evaluation.warnings,
          liveLegs: evaluation.legs,
          warningsChecking: false,
          warningsFailure: null,
        ),
      );
    } on Object catch (error) {
      if (isClosed || epoch != _warningEpoch) return;
      emit(
        state.copyWith(
          liveWarnings: const <TourWarning>[],
          liveLegs: const <TourItineraryLeg>[],
          warningsChecking: false,
          warningsFailure: ErrorMapper.toFailure(error),
        ),
      );
    }
  }

  @override
  Future<void> close() {
    _warningTimer?.cancel();
    return super.close();
  }
}

/// Preserves live schedule occupancy/status and any departures opened after the pending-change snapshot.
TourPackageDetail reconcilePendingChangeDepartures(
  TourPackageDetail proposed,
  TourPackageDetail live,
) {
  final liveById = <int, TourDepartureDetail>{
    for (final dep in live.departures)
      if (dep.id != null) dep.id!: dep,
  };
  if (liveById.isEmpty) return proposed;
  final seenIds = <int>{};
  final merged = <TourDepartureDetail>[
    for (final dep in proposed.departures)
      if (dep.id != null && liveById.containsKey(dep.id))
        (() {
          final liveDep = liveById[dep.id]!;
          seenIds.add(dep.id!);
          return TourDepartureDetail(
            id: dep.id,
            status: liveDep.status ?? dep.status,
            startAtUtc: dep.startAtUtc,
            endAtUtc: dep.endAtUtc,
            minimumCapacity: dep.minimumCapacity,
            totalCapacity: dep.totalCapacity,
            reservedCapacity: liveDep.reservedCapacity,
            meetingPoint: dep.meetingPoint,
            registrationDeadlineAtUtc: dep.registrationDeadlineAtUtc,
            adultPrice: dep.adultPrice,
            childPrice: dep.childPrice,
            infantPrice: dep.infantPrice,
            meetingLatitude: dep.meetingLatitude,
            meetingLongitude: dep.meetingLongitude,
            isCompleted: liveDep.isCompleted || dep.isCompleted,
          );
        })()
      else
        dep,
    for (final dep in live.departures)
      if (dep.id != null && !seenIds.contains(dep.id)) dep,
  ]..sort((a, b) => a.startAtUtc.compareTo(b.startAtUtc));

  return TourPackageDetail(
    id: proposed.id,
    title: proposed.title,
    description: proposed.description,
    status: proposed.status,
    basePrice: proposed.basePrice,
    durationDays: proposed.durationDays,
    categoryId: proposed.categoryId,
    rejectionReason: proposed.rejectionReason,
    submissionNote: proposed.submissionNote,
    submittedAtUtc: proposed.submittedAtUtc,
    inclusions: proposed.inclusions,
    exclusions: proposed.exclusions,
    highlights: proposed.highlights,
    travellerRequirements: proposed.travellerRequirements,
    timeZoneId: proposed.timeZoneId,
    transportMode: proposed.transportMode,
    destinationIds: proposed.destinationIds,
    destinationNames: proposed.destinationNames,
    cancellationPolicyTemplateId: proposed.cancellationPolicyTemplateId,
    cancellationFeeRules: proposed.cancellationFeeRules,
    itineraryItems: proposed.itineraryItems,
    departures: merged,
    reviewBlockers: proposed.reviewBlockers,
    warnings: proposed.warnings,
    canSubmitForReview: proposed.canSubmitForReview,
    hasPrimaryImage: proposed.hasPrimaryImage,
    mediaCount: proposed.mediaCount,
    versionNo: proposed.versionNo,
    publishedAtUtc: proposed.publishedAtUtc,
    allowDeposit: proposed.allowDeposit,
    depositPercent: proposed.depositPercent,
    balanceDueDaysBeforeDeparture: proposed.balanceDueDaysBeforeDeparture,
    versions: proposed.versions,
  );
}

final class QueuedTourPhoto {
  QueuedTourPhoto(this.image, this.key);

  final TourImageUpload image;
  final String key;
  String caption = '';
  bool attempted = false;
}
