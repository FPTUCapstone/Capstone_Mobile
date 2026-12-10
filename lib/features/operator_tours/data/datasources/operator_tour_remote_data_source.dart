import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/operator_tours/data/models/tour_package_parsers.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_draft.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_options.dart';

abstract interface class OperatorTourRemoteDataSource {
  Future<int> createDraft(TourPackageDraft draft, String idempotencyKey);
  Future<TourPackageOptions> loadOptions();
  Future<TourPackagePage> listTours({
    String? status,
    int page = 1,
    int pageSize = 20,
  });
  Future<TourPackageDetail> getTour(int tourId);
  Future<void> updateDraft(int tourId, TourPackageDraft draft);
  Future<int> createPendingChange(int tourId);
  Future<TourPendingChange> getPendingChange(int tourId);
  Future<void> savePendingChange(
    int tourId,
    int changeId,
    TourPackageDraft draft,
  );
  Future<void> submitPendingChange(int tourId, int changeId);
  Future<void> discardPendingChange(int tourId, int changeId);
  Future<void> deleteTour(int tourId);
  Future<TourDepartureDetail> addDeparture(
    int tourId,
    TourScheduleDraft departure,
    String idempotencyKey,
  );
  Future<TourReviewSubmission> submitForReview(
    int tourId, {
    String? submissionNote,
  });
  Future<List<TourMediaItem>> listMedia(int tourId);
  Future<void> uploadMedia(
    int tourId,
    TourImageUpload image, {
    required String altText,
    String? caption,
    required bool makePrimary,
    required String idempotencyKey,
  });
  Future<void> setPrimaryMedia(int tourId, int mediaId);
  Future<void> deleteMedia(int tourId, int mediaId);
  Future<TourItineraryEvaluation> evaluateItineraryWarnings(
    TourItineraryWarningsEvaluationRequest request,
  );
}

final class DioOperatorTourRemoteDataSource
    implements OperatorTourRemoteDataSource {
  DioOperatorTourRemoteDataSource(DioClient client) : _dio = client.dio;
  final Dio _dio;

  static const _toursPath = '/api/v1/operator/tours';

  @override
  Future<int> createDraft(TourPackageDraft draft, String idempotencyKey) async {
    final response = await _dio.post<Object?>(
      _toursPath,
      data: draft.toJson(),
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    final payload = response.data;
    if (payload is! Map) {
      throw const FormatException('Tour creation response is invalid.');
    }
    final id = payload['tourId'];
    if (id is! num || id <= 0) {
      throw const FormatException('Created tour ID is missing.');
    }
    return id.toInt();
  }

  @override
  Future<TourPackageOptions> loadOptions() async {
    final destinationsFuture = _dio.get<Object?>('/api/v1/destinations');
    final policiesFuture = _dio.get<Object?>(
      '$_toursPath/cancellation-policies',
    );
    final categoriesFuture = _loadCategoriesBestEffort();
    final responses = await Future.wait([destinationsFuture, policiesFuture]);
    final categories = await categoriesFuture;
    return parseTourPackageOptions(
      responses[0].data,
      responses[1].data,
      categories,
    );
  }

  Future<Object?> _loadCategoriesBestEffort() async {
    try {
      final response = await _dio.get<Object?>('/api/v1/tour-categories');
      return response.data;
    } on Object {
      return null;
    }
  }

  @override
  Future<TourPackagePage> listTours({
    String? status,
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _dio.get<Object?>(
      _toursPath,
      queryParameters: {'page': page, 'pageSize': pageSize, 'status': ?status},
    );
    return parseTourPackagePage(response.data);
  }

  @override
  Future<TourPackageDetail> getTour(int tourId) async {
    final response = await _dio.get<Object?>('$_toursPath/$tourId');
    return parseTourPackageDetail(response.data);
  }

  @override
  Future<void> updateDraft(int tourId, TourPackageDraft draft) async {
    await _dio.put<Object?>('$_toursPath/$tourId', data: draft.toJson());
  }

  String _pendingChangesPath(int tourId) =>
      '$_toursPath/$tourId/pending-changes';

  @override
  Future<int> createPendingChange(int tourId) async {
    final response = await _dio.post<Object?>(_pendingChangesPath(tourId));
    return parsePendingChangeAcknowledgement(response.data, tourId);
  }

  @override
  Future<TourPendingChange> getPendingChange(int tourId) async {
    final response = await _dio.get<Object?>(
      '${_pendingChangesPath(tourId)}/current',
    );
    return parsePendingChange(response.data, tourId);
  }

  @override
  Future<void> savePendingChange(
    int tourId,
    int changeId,
    TourPackageDraft draft,
  ) async {
    final response = await _dio.put<Object?>(
      '${_pendingChangesPath(tourId)}/$changeId',
      data: draft.toPendingChangeJson(),
    );
    parsePendingChangeAcknowledgement(
      response.data,
      tourId,
      changeId: changeId,
    );
  }

  @override
  Future<void> submitPendingChange(int tourId, int changeId) async {
    final response = await _dio.post<Object?>(
      '${_pendingChangesPath(tourId)}/$changeId/submit',
    );
    parsePendingChangeAcknowledgement(
      response.data,
      tourId,
      changeId: changeId,
      submitted: true,
    );
  }

  @override
  Future<void> discardPendingChange(int tourId, int changeId) async {
    await _dio.delete<Object?>('${_pendingChangesPath(tourId)}/$changeId');
  }

  @override
  Future<void> deleteTour(int tourId) async {
    await _dio.delete<Object?>('$_toursPath/$tourId');
  }

  @override
  Future<TourDepartureDetail> addDeparture(
    int tourId,
    TourScheduleDraft departure,
    String idempotencyKey,
  ) async {
    final response = await _dio.post<Object?>(
      '$_toursPath/$tourId/departures',
      data: departure.toJson(),
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return parseAddedDeparture(response.data);
  }

  @override
  Future<TourReviewSubmission> submitForReview(
    int tourId, {
    String? submissionNote,
  }) async {
    final response = await _dio.post<Object?>(
      '$_toursPath/$tourId/submit-review',
      data: submissionNote == null ? null : {'submissionNote': submissionNote},
    );
    return parseTourReviewSubmission(response.data, tourId);
  }

  @override
  Future<List<TourMediaItem>> listMedia(int tourId) async {
    final response = await _dio.get<Object?>('$_toursPath/$tourId/media');
    return parseTourMediaList(response.data);
  }

  @override
  Future<void> uploadMedia(
    int tourId,
    TourImageUpload image, {
    required String altText,
    String? caption,
    required bool makePrimary,
    required String idempotencyKey,
  }) async {
    await _dio.post<Object?>(
      '$_toursPath/$tourId/media',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(
          image.bytes,
          filename: image.fileName,
          contentType: DioMediaType.parse(image.contentType),
        ),
        'altText': altText,
        'caption': ?caption,
        'isPrimary': makePrimary.toString(),
      }),
      options: Options(
        headers: {'Idempotency-Key': idempotencyKey},
        contentType: 'multipart/form-data',
      ),
    );
  }

  @override
  Future<void> setPrimaryMedia(int tourId, int mediaId) async {
    final current = await listMedia(tourId);
    await _dio.put<Object?>(
      '$_toursPath/$tourId/media/order',
      data: {
        'mediaIds': [for (final item in current) item.id],
        'primaryMediaId': mediaId,
      },
    );
  }

  @override
  Future<void> deleteMedia(int tourId, int mediaId) async {
    await _dio.delete<Object?>('$_toursPath/$tourId/media/$mediaId');
  }

  @override
  Future<TourItineraryEvaluation> evaluateItineraryWarnings(
    TourItineraryWarningsEvaluationRequest request,
  ) async {
    final response = await _dio.post<Object?>(
      '$_toursPath/itinerary-warnings',
      data: request.toJson(),
    );
    return parseTourItineraryEvaluation(response.data);
  }
}
