import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';

enum CreateItineraryStatus { initial, generating, success, failure }

final class CreateItineraryState extends Equatable {
  const CreateItineraryState._({
    required this.status,
    this.result,
    this.message,
    this.isConstraintFailure = false,
    this.feasibility,
    this.failedRequest,
  });

  const CreateItineraryState.initial()
    : this._(status: CreateItineraryStatus.initial);
  const CreateItineraryState.generating()
    : this._(status: CreateItineraryStatus.generating);
  const CreateItineraryState.success(GeneratedItinerary result)
    : this._(status: CreateItineraryStatus.success, result: result);
  const CreateItineraryState.failure(
    String message, {
    bool isConstraintFailure = false,
    PlanFeasibility? feasibility,
    ItineraryGenerationRequest? failedRequest,
  }) : this._(
         status: CreateItineraryStatus.failure,
         message: message,
         isConstraintFailure: isConstraintFailure,
         feasibility: feasibility,
         failedRequest: failedRequest,
       );

  final CreateItineraryStatus status;
  final GeneratedItinerary? result;
  final String? message;
  final bool isConstraintFailure;
  final PlanFeasibility? feasibility;
  final ItineraryGenerationRequest? failedRequest;

  @override
  List<Object?> get props => [
    status,
    result,
    message,
    isConstraintFailure,
    feasibility,
    failedRequest,
  ];
}
