import 'dart:async';
import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/plan_feasibility_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/travel_feasibility.dart';

final class CreateItineraryCubit extends Cubit<CreateItineraryState> {
  CreateItineraryCubit({
    required ItineraryRepository repository,
    PlanFeasibilityRepository? feasibilityRepository,
    TripRepository? tripRepository,
    String Function()? operationKeyFactory,
  }) : _repository = repository,
       _feasibilityRepository = feasibilityRepository,
       _tripRepository =
           tripRepository ??
           (repository is TripRepository ? repository as TripRepository : null),
       _operationKeyFactory = operationKeyFactory ?? _createUuidV4,
       super(const CreateItineraryState.initial());

  final ItineraryRepository _repository;
  final PlanFeasibilityRepository? _feasibilityRepository;
  final TripRepository? _tripRepository;
  final String Function() _operationKeyFactory;
  String? _operationKey;
  ItineraryGenerationRequest? _lastAttemptRequest;
  String? _tripOperationKey;
  CreateTripRequest? _lastAttemptTripRequest;
  Timer? _retryCountdownTimer;
  int _generation = 0;

  /// [checkLate] asks the server first whether the plan would be back hours
  /// late; if so nothing is created and the Traveler decides (BUG-01).
  Future<void> generate(
    ItineraryGenerationRequest request, {
    bool checkLate = false,
  }) async {
    _cancelRetryCountdown();
    final generation = ++_generation;
    if (_lastAttemptRequest != null && _lastAttemptRequest != request) {
      _operationKey = null;
    }

    final key = _operationKey ??= _operationKeyFactory();
    _lastAttemptRequest = request;
    if (isClosed) return;
    emit(const CreateItineraryState.generating());
    if (checkLate) {
      final latePlan = veryLatePlanOf(
        await _loadPreviewSafely(request),
        request.availableMinutes,
        chosenPoiIds: request.mandatoryPoiIds,
      );
      if (isClosed || generation != _generation) return;
      if (latePlan != null) {
        emit(CreateItineraryState.veryLate(latePlan));
        return;
      }
    }
    try {
      final result = await _repository.generate(
        request: request,
        idempotencyKey: key,
      );
      if (isClosed || generation != _generation) return;
      _operationKey = null;
      _lastAttemptRequest = null;
      emit(CreateItineraryState.success(result));
    } catch (error) {
      if (isClosed || generation != _generation) return;
      if (error is ConstraintFailure) {
        final feasibility = await _loadPreviewSafely(request);
        if (isClosed || generation != _generation) return;
        emit(
          CreateItineraryState.failure(
            error.message,
            isConstraintFailure: true,
            feasibility: feasibility,
            failedRequest: request,
          ),
        );
        return;
      }
      if (error is RateLimitFailure) {
        _failRateLimited(error, generation, isMultiDay: false);
        return;
      }
      final message = switch (error) {
        AuthenticationFailure() =>
          'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại để tiếp tục.',
        PermissionFailure() => 'Bạn không có quyền tạo lịch trình.',
        ConflictFailure() => _handleConflict(),
        RoutingProviderFailure failure => failure.message,
        ValidationFailure failure => failure.message,
        _ =>
          'TripMate tạm thời không thể tạo lịch trình cho bạn. Vui lòng thử lại.',
      };
      emit(CreateItineraryState.failure(message));
    }
  }

  Future<void> generateTrip(CreateTripRequest request) async {
    _cancelRetryCountdown();
    final generation = ++_generation;
    final tripRepository = _tripRepository;
    if (tripRepository == null) {
      if (isClosed) return;
      emit(
        const CreateItineraryState.failure(
          'Tính năng lập chuyến nhiều ngày hiện chưa khả dụng.',
          isMultiDayFailure: true,
        ),
      );
      return;
    }

    if (_lastAttemptTripRequest != null && _lastAttemptTripRequest != request) {
      _tripOperationKey = null;
    }

    final key = _tripOperationKey ??= _operationKeyFactory();
    _lastAttemptTripRequest = request;
    if (isClosed) return;
    emit(const CreateItineraryState.generating());
    try {
      final result = await tripRepository.createTrip(
        request: request,
        idempotencyKey: key,
      );
      if (isClosed || generation != _generation) return;
      _tripOperationKey = null;
      _lastAttemptTripRequest = null;
      emit(CreateItineraryState.tripSuccess(result));
    } catch (error) {
      if (isClosed || generation != _generation) return;
      if (error is ConstraintFailure) {
        // Multi-day trips have no `/preview` endpoint and must not open
        // `InfeasibleScheduleDialog`.
        emit(
          CreateItineraryState.failure(
            error.message,
            isConstraintFailure: false,
            isMultiDayFailure: true,
          ),
        );
        return;
      }
      if (error is RateLimitFailure) {
        _failRateLimited(error, generation, isMultiDay: true);
        return;
      }
      final message = switch (error) {
        AuthenticationFailure() =>
          'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại để tiếp tục.',
        PermissionFailure() => 'Bạn không có quyền tạo chuyến đi.',
        ConflictFailure() => _handleTripConflict(),
        NotFoundFailure failure => failure.message,
        ServerFailure failure => failure.message,
        NetworkFailure failure => failure.message,
        ValidationFailure failure => failure.message,
        _ =>
          'TripMate tạm thời không thể tạo chuyến đi cho bạn. Vui lòng thử lại.',
      };
      emit(CreateItineraryState.failure(message, isMultiDayFailure: true));
    }
  }

  void _failRateLimited(
    RateLimitFailure error,
    int gen, {
    required bool isMultiDay,
  }) {
    final seconds = error.retryAfterSeconds;
    emit(
      CreateItineraryState.failure(
        error.message,
        isMultiDayFailure: isMultiDay,
        retryAfterSeconds: seconds,
      ),
    );
    if (seconds != null && seconds > 0) {
      _startRetryCountdown(seconds, gen, isMultiDay: isMultiDay);
    }
  }

  void _startRetryCountdown(
    int initialSeconds,
    int gen, {
    required bool isMultiDay,
  }) {
    var remaining = initialSeconds;
    _retryCountdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (isClosed || gen != _generation) {
        timer.cancel();
        return;
      }
      remaining -= 1;
      if (remaining <= 0) {
        timer.cancel();
        _retryCountdownTimer = null;
        emit(
          CreateItineraryState.failure(
            'Bạn có thể thử tạo lại ${isMultiDay ? 'chuyến đi' : 'lịch trình'} '
            'ngay bây giờ.',
            isMultiDayFailure: isMultiDay,
            retryAfterSeconds: 0,
          ),
        );
        return;
      }
      emit(
        CreateItineraryState.failure(
          'Bạn thao tác quá nhanh. Vui lòng đợi $remaining giây rồi thử lại.',
          isMultiDayFailure: isMultiDay,
          retryAfterSeconds: remaining,
        ),
      );
    });
  }

  void _cancelRetryCountdown() {
    _retryCountdownTimer?.cancel();
    _retryCountdownTimer = null;
  }

  String _handleTripConflict() {
    _tripOperationKey = null;
    _lastAttemptTripRequest = null;
    return 'Yêu cầu này đã được sử dụng với thông tin khác. Vui lòng thử lại.';
  }

  @override
  Future<void> close() {
    _cancelRetryCountdown();
    return super.close();
  }

  Future<PlanFeasibility?> _loadPreviewSafely(
    ItineraryGenerationRequest request,
  ) async {
    final previewRepo =
        _feasibilityRepository ??
        (_repository is PlanFeasibilityRepository
            ? _repository as PlanFeasibilityRepository
            : null);
    if (previewRepo == null) return null;
    try {
      return await previewRepo.previewPlan(request: request);
    } catch (_) {
      return null;
    }
  }

  String _handleConflict() {
    _operationKey = null;
    _lastAttemptRequest = null;
    return 'Yêu cầu này đã được sử dụng với thông tin khác. Vui lòng tạo yêu cầu lịch trình mới.';
  }

  static String _createUuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
