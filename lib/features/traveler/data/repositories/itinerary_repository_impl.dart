import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_detail_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_generation_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_pre_trip_check_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_suggestions_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_summary_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/itinerary_weather_tips_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/multi_day_trip_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/plan_feasibility_model.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/scheduling_input_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_weather_tips.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/scheduling_input.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_pre_trip_check_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_suggestion_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_weather_tips_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/plan_feasibility_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/recommendation_feedback_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/scheduling_input_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';

final class ItineraryRepositoryImpl
    implements
        ItineraryRepository,
        ItineraryListRepository,
        ItinerarySuggestionRepository,
        ItineraryWeatherTipsRepository,
        ItineraryPreTripCheckRepository,
        PlanFeasibilityRepository,
        SchedulingInputRepository,
        RecommendationFeedbackRepository,
        TripRepository {
  const ItineraryRepositoryImpl({required DioClient dioClient})
    : _dioClient = dioClient;

  static const _path = '/api/v1/scheduling-requests';
  static const _itineraryPath = '/api/v1/itineraries';
  static const _tripPath = '/api/v1/trips';
  final DioClient _dioClient;

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        _path,
        data: request.toJson(),
        options: Options(
          headers: {'Idempotency-Key': idempotencyKey},
          // A generation can outlast the default 30 s. Giving up early leaves the backend
          // finishing a draft the app never sees, and a later tap with a new key adds another.
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty itinerary generation response.');
      }
      return ItineraryGenerationModel.fromJson(data).toEntity();
    } catch (error) {
      if (error is DioException &&
          ErrorMapper.extractErrorCode(error.response?.data) ==
              'planning.generation_contended') {
        // The backend asks for a retry with the same key; this is not a key conflict.
        throw const RateLimitFailure(
          'Hệ thống đang bận, vui lòng thử lại sau giây lát.',
        );
      }
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<SchedulingInput> getSchedulingInput(int schedulingRequestId) async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        '$_path/$schedulingRequestId',
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty planning input response.');
      }
      return SchedulingInputModel.fromJson(data);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<PlanFeasibility> previewPlan({
    required ItineraryGenerationRequest request,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        '$_path/preview',
        data: request.toJson(),
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty plan feasibility preview response.');
      }
      return PlanFeasibilityModel.fromJson(data);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<MultiDayTrip> createTrip({
    required CreateTripRequest request,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        _tripPath,
        data: request.toJson(),
        options: Options(
          headers: {'Idempotency-Key': idempotencyKey},
          // Planning four days is expected to take under 20 s but was not
          // measured on the server; giving up early would leave a trip the app
          // never sees.
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      final data = response.data;
      if (data == null) throw const FormatException('Empty trip response.');
      return MultiDayTripModel.fromJson(data).toEntity();
    } catch (error) {
      if (error is DioException) {
        final status = error.response?.statusCode;
        final code = ErrorMapper.extractErrorCode(error.response?.data);
        // The Backend answers a bare 404 while `Trips__Enabled` is off.
        if (status == 404 && code == null) {
          throw const NotFoundFailure(
            'Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống.',
          );
        }
        if (status == 409 && code == 'planning.generation_contended') {
          // Retry with the same key; this is not a key conflict.
          throw const RateLimitFailure(
            'Hệ thống đang bận, vui lòng thử lại sau giây lát.',
          );
        }
      }
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<MultiDayTrip> getTrip(int tripId) async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        '$_tripPath/$tripId',
      );
      final data = response.data;
      if (data == null) throw const FormatException('Empty trip response.');
      return MultiDayTripModel.fromJson(data).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ItinerarySummaryPage> listMine({
    int page = 1,
    int pageSize = 20,
    bool groupTrips = false,
  }) async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        _itineraryPath,
        queryParameters: {
          'page': page,
          'pageSize': pageSize,
          if (groupTrips) 'groupTrips': true,
        },
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty itinerary list response.');
      }
      return ItinerarySummaryPageModel.fromJson(data).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ItineraryDetail> getById(int itineraryId) async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        '$_itineraryPath/$itineraryId',
      );
      return _detail(response.data);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ItineraryWeatherTips?> getWeatherTips(int itineraryId) async {
    if (itineraryId <= 0) return null;
    try {
      final response = await _dioClient.dio.get<Object?>(
        '$_itineraryPath/$itineraryId/weather-tips',
      );
      return response.statusCode == 200
          ? ItineraryWeatherTipsModel.tryParse(response.data)
          : null;
    } catch (_) {
      // UC-10: whatever goes wrong the card is simply not shown; no message,
      // no HTTP detail reaches the traveler.
      return null;
    }
  }

  @override
  Future<ItineraryPreTripCheck?> getPreTripCheck(int itineraryId) async {
    if (itineraryId <= 0) return null;
    try {
      final response = await _dioClient.dio.get<Object?>(
        '$_itineraryPath/$itineraryId/pre-trip-check',
      );
      return response.statusCode == 200
          ? ItineraryPreTripCheckModel.tryParse(response.data)
          : null;
    } catch (_) {
      // TM-234: any failure simply shows no banner; no HTTP detail reaches
      // the traveler.
      return null;
    }
  }

  @override
  Future<ItineraryDetail> accept(int itineraryId) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        '$_itineraryPath/$itineraryId/accept',
      );
      return _detail(response.data);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dioClient.dio.post<Map<String, dynamic>>(
        '$_itineraryPath/$itineraryId/regenerate',
        options: Options(
          headers: {'Idempotency-Key': idempotencyKey},
          // As slow as a generation; see [generate].
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      return _detail(response.data);
    } catch (error) {
      final failure = ErrorMapper.toFailure(error);
      // The backend sent no Vietnamese reason.
      if (failure == const ConstraintFailure() &&
          error is DioException &&
          ErrorMapper.extractErrorCode(error.response?.data) ==
              'itinerary.constraints_infeasible') {
        throw const ConstraintFailure(
          'Không tạo lại được vì các địa điểm đã chọn không vừa với thời gian, '
          'giờ mở cửa và ngân sách của chuyến. Hãy bỏ bớt điểm rồi thử lại. '
          'Lịch trình hiện tại vẫn được giữ nguyên.',
        );
      }
      throw failure;
    }
  }

  @override
  Future<ItineraryDetail> updateStops({
    required int itineraryId,
    required List<ItineraryStop> stops,
    required String idempotencyKey,
    Map<int, StopRemovalReason> removalReasons = const {},
    bool requireCurrentVersion = false,
  }) async {
    try {
      final response = await _dioClient.dio.put<Map<String, dynamic>>(
        '$_itineraryPath/$itineraryId/items',
        data: {
          if (requireCurrentVersion) 'requireCurrentVersion': true,
          'stops': [
            for (final stop in stops)
              {
                'poiId': stop.poiId,
                if (stop.transportModeToNext case final mode?)
                  'transportModeToNext': transportModeApiName(mode),
                'stayMinutes': ?stop.stayMinutes,
              },
          ],
          if (removalReasons.isNotEmpty)
            'removedStops': [
              for (final MapEntry(key: poiId, value: reason)
                  in removalReasons.entries)
                {'poiId': poiId, 'reason': _removalReasonName(reason)},
            ],
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      return _detail(response.data);
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<ItinerarySuggestions> getSuggestions({
    required int itineraryId,
    required SuggestionKind kind,
    required int itemId,
    bool indoorOnly = false,
  }) async {
    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        '$_itineraryPath/$itineraryId/suggestions',
        queryParameters: switch (kind) {
          SuggestionKind.food => {'kind': 'Food', 'afterItemId': itemId},
          SuggestionKind.replace => {
            'kind': 'Replace',
            'replaceItemId': itemId,
            if (indoorOnly) 'indoorOnly': true,
          },
          SuggestionKind.fill => {'kind': 'Fill'},
        },
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty itinerary suggestions response.');
      }
      return ItinerarySuggestionsModel.fromJson(data).toEntity();
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<void> closeFillPrompt(int itineraryId) async {
    try {
      await _dioClient.dio.post<Object?>(
        '$_itineraryPath/$itineraryId/fill-prompt/close',
      );
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<void> sendStopFeedback({
    required String clientEventId,
    required int itineraryId,
    required int poiId,
    required bool liked,
  }) async {
    try {
      await _dioClient.dio.post<Object?>(
        '/api/v1/recommendation-feedback',
        data: {
          'clientEventId': clientEventId,
          'eventType': liked ? 'Like' : 'Dislike',
          'poiId': poiId,
          'itineraryId': itineraryId,
          'source': 'Itinerary',
        },
      );
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  static String _removalReasonName(StopRemovalReason reason) =>
      switch (reason) {
        StopRemovalReason.notInterested => 'NotInterested',
        StopRemovalReason.noTime => 'NoTime',
        StopRemovalReason.alreadyVisited => 'AlreadyVisited',
      };

  ItineraryDetail _detail(Map<String, dynamic>? data) {
    if (data == null) {
      throw const FormatException('Empty itinerary detail response.');
    }
    return ItineraryDetailModel.fromJson(data).toEntity();
  }
}
