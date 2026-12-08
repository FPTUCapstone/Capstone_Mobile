import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/storage/preferences_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preference_options.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preferences.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_preferences_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_prompt_cubit.dart';

/// TM-244: the Home prompt inviting a Traveler without interests to set
/// travel preferences (UC-09), which UC-25 recommendations need.
void main() {
  late FakePreferencesRepository repository;
  late FakePreferencesService storage;

  setUp(() {
    repository = FakePreferencesRepository();
    storage = FakePreferencesService();
  });

  TravelPreferencesPromptCubit build() =>
      TravelPreferencesPromptCubit(repository, storage);

  test('starts hidden until preferences are known', () {
    final cubit = build();
    addTearDown(cubit.close);
    expect(cubit.state, isFalse);
  });

  test('shows the prompt when the Traveler has no interests', () async {
    repository.preferences = const TravelPreferences.empty();
    final cubit = build();
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isTrue);
  });

  test('hides the prompt when interests are already set', () async {
    repository.preferences = const TravelPreferences(
      interests: ['beach'],
      preferredTransportMode: null,
      travelPace: null,
      riskTolerance: null,
      foodPreferences: [],
    );
    final cubit = build();
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isFalse);
  });

  test('stays hidden when preferences cannot be loaded', () async {
    repository.error = Exception('offline');
    final cubit = build();
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isFalse);
  });

  test('a previous "Để sau" keeps it hidden without calling the API', () async {
    storage.values[AppConstants.travelPreferencesPromptDismissedKey] = true;
    repository.preferences = const TravelPreferences.empty();
    final cubit = build();
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isFalse);
    expect(repository.getPreferencesCalls, 0);
  });

  test('dismiss hides the prompt and remembers it on the device', () async {
    repository.preferences = const TravelPreferences.empty();
    final cubit = build();
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.dismiss();

    expect(cubit.state, isFalse);
    expect(
      storage.values[AppConstants.travelPreferencesPromptDismissedKey],
      isTrue,
    );
  });
}

final class FakePreferencesRepository implements TravelPreferencesRepository {
  TravelPreferences preferences = const TravelPreferences.empty();
  Object? error;
  var getPreferencesCalls = 0;

  @override
  Future<TravelPreferences> getPreferences() async {
    getPreferencesCalls += 1;
    if (error != null) throw error!;
    return preferences;
  }

  @override
  Future<TravelPreferenceOptions> getOptions() => throw UnimplementedError();

  @override
  Future<TravelPreferences> updatePreferences(TravelPreferences preferences) =>
      throw UnimplementedError();
}

final class FakePreferencesService implements PreferencesService {
  final values = <String, Object>{};

  @override
  bool? getBool(String key) => values[key] as bool?;

  @override
  String? getString(String key) => values[key] as String?;

  @override
  Future<bool> remove(String key) async => values.remove(key) != null;

  @override
  Future<bool> setBool(String key, bool value) async {
    values[key] = value;
    return true;
  }

  @override
  Future<bool> setString(String key, String value) async {
    values[key] = value;
    return true;
  }
}
