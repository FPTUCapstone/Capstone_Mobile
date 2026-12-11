import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_draft.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/repositories/operator_tour_repository.dart';

final class ListTourPackagesUseCase {
  const ListTourPackagesUseCase(this._repository);
  final OperatorTourRepository _repository;
  Future<TourPackagePage> call({String? status, int page = 1}) =>
      _repository.listTours(status: status, page: page);
}

final class GetTourPackageUseCase {
  const GetTourPackageUseCase(this._repository);
  final OperatorTourRepository _repository;
  Future<TourPackageDetail> call(int tourId) => _repository.getTour(tourId);
}

final class UpdateTourPackageUseCase {
  const UpdateTourPackageUseCase(this._repository);
  final OperatorTourRepository _repository;
  Future<void> call(int tourId, TourPackageDraft draft) =>
      _repository.updateDraft(tourId, draft);
}

final class DeleteTourPackageUseCase {
  const DeleteTourPackageUseCase(this._repository);
  final OperatorTourRepository _repository;
  Future<void> call(int tourId) => _repository.deleteTour(tourId);
}

final class ManagePendingTourChangeUseCase {
  const ManagePendingTourChangeUseCase(this._repository);
  final OperatorTourRepository _repository;

  Future<TourPendingChange> open(int tourId) async {
    final id = await _repository.createPendingChange(tourId);
    final change = await current(tourId);
    if (change.$1 != id) {
      throw const ConflictFailure('Bản nháp đã thay đổi. Vui lòng mở lại.');
    }
    return change;
  }

  Future<TourPendingChange> current(int tourId) =>
      _repository.getPendingChange(tourId);

  Future<void> save(int tourId, int changeId, TourPackageDraft draft) =>
      _repository.savePendingChange(tourId, changeId, draft);

  Future<void> submit(int tourId, int changeId) =>
      _repository.submitPendingChange(tourId, changeId);

  Future<void> discard(int tourId, int changeId) =>
      _repository.discardPendingChange(tourId, changeId);
}

final class AddTourDepartureUseCase {
  const AddTourDepartureUseCase(this._repository);
  final OperatorTourRepository _repository;
  Future<TourDepartureDetail> call(
    int tourId,
    TourScheduleDraft departure,
    String idempotencyKey,
  ) => _repository.addDeparture(tourId, departure, idempotencyKey);
}

final class SubmitTourForReviewUseCase {
  const SubmitTourForReviewUseCase(this._repository);
  final OperatorTourRepository _repository;
  Future<TourReviewSubmission> call(int tourId, {String? submissionNote}) {
    final note = normalizeSubmissionNote(submissionNote);
    if (note != null && note.length > 4000) {
      throw const ValidationFailure(
        'Vui lòng rút gọn ghi chú gửi duyệt xuống tối đa 4.000 ký tự.',
      );
    }
    return _repository.submitForReview(tourId, submissionNote: note);
  }
}

/// Cover-photo operations share one use case: they are thin and always travel together.
final class ManageTourMediaUseCase {
  const ManageTourMediaUseCase(this._repository);
  final OperatorTourRepository _repository;

  Future<List<TourMediaItem>> list(int tourId) => _repository.listMedia(tourId);

  Future<void> upload(
    int tourId,
    TourImageUpload image, {
    required String altText,
    String? caption,
    required bool makePrimary,
    required String idempotencyKey,
  }) => _repository.uploadMedia(
    tourId,
    image,
    altText: altText,
    caption: caption,
    makePrimary: makePrimary,
    idempotencyKey: idempotencyKey,
  );

  Future<void> setPrimary(int tourId, int mediaId) =>
      _repository.setPrimaryMedia(tourId, mediaId);

  Future<void> delete(int tourId, int mediaId) =>
      _repository.deleteMedia(tourId, mediaId);
}

final class EvaluateTourItineraryWarningsUseCase {
  const EvaluateTourItineraryWarningsUseCase(this._repository);
  final OperatorTourRepository _repository;

  Future<TourItineraryEvaluation> call(
    TourItineraryWarningsEvaluationRequest request,
  ) => _repository.evaluateItineraryWarnings(request);
}
