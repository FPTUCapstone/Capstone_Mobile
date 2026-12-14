import 'package:equatable/equatable.dart';

enum PlanOptionKind {
  shorterVisits,
  endLater,
  startEarlier,
  dropPlaces,
  increaseBudget,
}

final class BlockedPlace extends Equatable {
  const BlockedPlace({
    required this.poiId,
    required this.poiName,
    required this.reason,
    this.closesAt,
  });

  final int poiId;
  final String poiName;
  final String reason;
  final String? closesAt;

  @override
  List<Object?> get props => [poiId, poiName, reason, closesAt];
}

final class PlanOption extends Equatable {
  const PlanOption({
    required this.kind,
    required this.startAtUtc,
    required this.availableMinutes,
    required this.mandatoryPoiIds,
    required this.allowShorterVisits,
    required this.endAtUtc,
    required this.droppedPoiIds,
    this.budgetVnd,
  });

  final PlanOptionKind kind;
  final DateTime startAtUtc;
  final int availableMinutes;
  final List<int> mandatoryPoiIds;
  final bool allowShorterVisits;
  final double? budgetVnd;
  final DateTime endAtUtc;
  final List<int> droppedPoiIds;

  @override
  List<Object?> get props => [
    kind,
    startAtUtc,
    availableMinutes,
    mandatoryPoiIds,
    allowShorterVisits,
    budgetVnd,
    endAtUtc,
    droppedPoiIds,
  ];
}

final class PlanFeasibility extends Equatable {
  const PlanFeasibility({
    required this.feasible,
    required this.options,
    required this.blockedPlaces,
    this.requiredMinutes,
  });

  final bool feasible;
  final int? requiredMinutes;
  final List<PlanOption> options;
  final List<BlockedPlace> blockedPlaces;

  @override
  List<Object?> get props => [
    feasible,
    requiredMinutes,
    options,
    blockedPlaces,
  ];
}
