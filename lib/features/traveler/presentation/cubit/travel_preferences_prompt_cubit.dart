import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/storage/preferences_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_preferences_repository.dart';

/// TM-244: whether Home should invite the Traveler to set travel preferences
/// (UC-09), which tour recommendations (UC-25) depend on.
///
/// The state is `true` only when preferences loaded successfully with no
/// interests and the Traveler has not chosen "Để sau" on this device. A load
/// failure keeps the prompt hidden rather than nag on stale information.
final class TravelPreferencesPromptCubit extends Cubit<bool> {
  TravelPreferencesPromptCubit(this._repository, this._storage) : super(false);

  final TravelPreferencesRepository _repository;
  final PreferencesService _storage;

  Future<void> load() async {
    if (_storage.getBool(AppConstants.travelPreferencesPromptDismissedKey) ==
        true) {
      emit(false);
      return;
    }
    try {
      final preferences = await _repository.getPreferences();
      if (!isClosed) emit(preferences.interests.isEmpty);
    } catch (_) {
      if (!isClosed) emit(false);
    }
  }

  Future<void> dismiss() async {
    emit(false);
    await _storage.setBool(
      AppConstants.travelPreferencesPromptDismissedKey,
      true,
    );
  }
}
