import 'package:trip_mate_mobile/features/traveler/domain/entities/scheduling_input.dart';

abstract interface class SchedulingInputRepository {
  Future<SchedulingInput> getSchedulingInput(int schedulingRequestId);
}
