import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';

abstract interface class PlanFeasibilityRepository {
  Future<PlanFeasibility> previewPlan({
    required ItineraryGenerationRequest request,
  });
}
