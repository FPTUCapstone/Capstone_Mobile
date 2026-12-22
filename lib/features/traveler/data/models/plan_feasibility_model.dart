import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';

final class PlanFeasibilityModel {
  const PlanFeasibilityModel._();

  static PlanFeasibility fromJson(Map<String, dynamic> json) {
    final optionsRaw = json['options'] as List<dynamic>? ?? const [];
    final blockedRaw = json['blockedPlaces'] as List<dynamic>? ?? const [];
    return PlanFeasibility(
      feasible: json['feasible'] == true,
      requiredMinutes: (json['requiredMinutes'] as num?)?.toInt(),
      options: [
        for (final item in optionsRaw.whereType<Map<String, dynamic>>())
          if (_parseKind(item['kind']) != null) _optionFromJson(item),
      ],
      blockedPlaces: [
        for (final item in blockedRaw.whereType<Map<String, dynamic>>())
          _blockedFromJson(item),
      ],
    );
  }

  static BlockedPlace _blockedFromJson(Map<String, dynamic> json) =>
      BlockedPlace(
        poiId: (json['poiId'] as num?)?.toInt() ?? 0,
        poiName: (json['poiName'] as String? ?? '').trim(),
        reason: (json['reason'] as String? ?? '').trim(),
        closesAt: (json['closesAt'] as String?)?.trim(),
        openDays: json['openDays'] is List
            ? [
                for (final day in (json['openDays'] as List).whereType<num>())
                  if (day == day.toInt() && day >= 0 && day <= 6) day.toInt(),
              ]
            : null,
      );

  static PlanOption _optionFromJson(Map<String, dynamic> json) => PlanOption(
    kind: _parseKind(json['kind'])!,
    startAtUtc:
        DateTime.tryParse(json['startAtUtc'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    availableMinutes: (json['availableMinutes'] as num?)?.toInt() ?? 0,
    mandatoryPoiIds: _intList(json['mandatoryPoiIds']),
    allowShorterVisits: json['allowShorterVisits'] == true,
    budgetVnd: (json['budgetVnd'] as num?)?.toDouble(),
    endAtUtc:
        DateTime.tryParse(json['endAtUtc'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    droppedPoiIds: _intList(json['droppedPoiIds']),
  );

  static List<int> _intList(Object? raw) => raw is List
      ? [for (final item in raw.whereType<num>()) item.toInt()]
      : const [];

  /// Null for an offer this build does not know, so it is skipped rather than
  /// shown as another kind.
  static PlanOptionKind? _parseKind(Object? raw) {
    if (raw is num) {
      final index = raw.toInt();
      if (index >= 0 && index < PlanOptionKind.values.length) {
        return PlanOptionKind.values[index];
      }
    }
    final text = raw?.toString().trim().toLowerCase() ?? '';
    return switch (text) {
      'shortervisits' || 'shorter_visits' => PlanOptionKind.shorterVisits,
      'endlater' || 'end_later' => PlanOptionKind.endLater,
      'startearlier' || 'start_earlier' => PlanOptionKind.startEarlier,
      'dropplaces' || 'drop_places' => PlanOptionKind.dropPlaces,
      'increasebudget' || 'increase_budget' => PlanOptionKind.increaseBudget,
      'startlater' || 'start_later' => PlanOptionKind.startLater,
      _ => null,
    };
  }
}
