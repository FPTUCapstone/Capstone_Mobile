abstract final class AppConstants {
  static const appName = 'TripMate';
  static const accessTokenKey = 'access_token';
  static const refreshTokenKey = 'refresh_token';
  static const sessionRoleKey = 'session_role';
  static const sessionApplicationStatusKey = 'session_application_status';
  static const sessionOnboardingStateKey = 'session_onboarding_state';
  static const sessionContractStatusKey = 'session_contract_status';
  static const sessionCurrentContractIdKey = 'session_current_contract_id';
  static const keepSignedInKey = 'keep_signed_in';
  static const pushInstallationIdKey = 'push_installation_id';
  static const pushPermissionAskedKey = 'push_permission_asked';

  /// TM-244: the Traveler chose "Để sau" on the Home travel-preferences prompt.
  static const travelPreferencesPromptDismissedKey =
      'travel_preferences_prompt_dismissed';
}
