import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/travel_feasibility.dart';

enum CreateItineraryStatus {
  initial,
  generating,
  success,

  /// Nothing was created: the plan would be back hours late, so the Traveler
  /// is asked first.
  veryLate,
  failure,
}

final class CreateItineraryState extends Equatable {
  const CreateItineraryState._({
    required this.status,
    this.result,
    this.tripResult,
    this.message,
    this.isConstraintFailure = false,
    this.isMultiDayFailure = false,
    this.retryAfterSeconds,
    this.feasibility,
    this.failedRequest,
    this.latePlan,
  });

  const CreateItineraryState.initial()
    : this._(status: CreateItineraryStatus.initial);
  const CreateItineraryState.generating()
    : this._(status: CreateItineraryStatus.generating);
  const CreateItineraryState.success(GeneratedItinerary result)
    : this._(status: CreateItineraryStatus.success, result: result);
  const CreateItineraryState.tripSuccess(MultiDayTrip tripResult)
    : this._(status: CreateItineraryStatus.success, tripResult: tripResult);
  const CreateItineraryState.veryLate(VeryLatePlan latePlan)
    : this._(status: CreateItineraryStatus.veryLate, latePlan: latePlan);
  const CreateItineraryState.failure(
    String message, {
    bool isConstraintFailure = false,
    bool isMultiDayFailure = false,
    int? retryAfterSeconds,
    PlanFeasibility? feasibility,
    ItineraryGenerationRequest? failedRequest,
  }) : this._(
         status: CreateItineraryStatus.failure,
         message: message,
         isConstraintFailure: isConstraintFailure,
         isMultiDayFailure: isMultiDayFailure,
         retryAfterSeconds: retryAfterSeconds,
         feasibility: feasibility,
         failedRequest: failedRequest,
       );

  final CreateItineraryStatus status;
  final GeneratedItinerary? result;
  final MultiDayTrip? tripResult;
  final String? message;
  final bool isConstraintFailure;
  final bool isMultiDayFailure;
  final int? retryAfterSeconds;
  final PlanFeasibility? feasibility;
  final ItineraryGenerationRequest? failedRequest;
  final VeryLatePlan? latePlan;

  @override
  List<Object?> get props => [
    status,
    result,
    tripResult,
    message,
    isConstraintFailure,
    isMultiDayFailure,
    retryAfterSeconds,
    feasibility,
    failedRequest,
    latePlan,
  ];
}
