import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preference_options.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preferences.dart';

enum TravelPreferencesStatus { loading, ready, saving, success, error }

final class TravelPreferencesState extends Equatable {
  const TravelPreferencesState({
    this.status = TravelPreferencesStatus.loading,
    this.options = const TravelPreferenceOptions.empty(),
    this.preferences = const TravelPreferences.empty(),
    this.baselinePreferences = const TravelPreferences.empty(),
    this.errorMessage,
    this.fieldErrors = const <String, List<String>>{},
  });

  final TravelPreferencesStatus status;
  final TravelPreferenceOptions options;
  final TravelPreferences preferences;
  final TravelPreferences baselinePreferences;
  final String? errorMessage;
  final Map<String, List<String>> fieldErrors;

  bool get isLoading => status == TravelPreferencesStatus.loading;
  bool get isSaving => status == TravelPreferencesStatus.saving;

  bool get isDirty =>
      !_sameStringSet(preferences.interests, baselinePreferences.interests) ||
      preferences.preferredTransportMode !=
          baselinePreferences.preferredTransportMode ||
      preferences.travelPace != baselinePreferences.travelPace ||
      preferences.riskTolerance != baselinePreferences.riskTolerance ||
      !_sameStringSet(
        preferences.foodPreferences,
        baselinePreferences.foodPreferences,
      );

  bool get hasAnySelection =>
      preferences.interests.isNotEmpty ||
      preferences.preferredTransportMode != null ||
      preferences.travelPace != null ||
      preferences.riskTolerance != null ||
      preferences.foodPreferences.isNotEmpty;

  static bool _sameStringSet(List<String> a, List<String> b) {
    final setA = a.toSet();
    final setB = b.toSet();
    return setA.length == setB.length && setA.containsAll(setB);
  }

  @override
  List<Object?> get props => [
    status,
    options,
    preferences,
    baselinePreferences,
    errorMessage,
    fieldErrors,
  ];
}
