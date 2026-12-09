import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preferences.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_prompt_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/travel_preferences_prompt_card.dart';

import '../cubit/travel_preferences_prompt_cubit_test.dart'
    show FakePreferencesRepository, FakePreferencesService;

void main() {
  late FakePreferencesRepository repository;
  late FakePreferencesService storage;
  late TravelPreferencesPromptCubit cubit;

  setUp(() {
    repository = FakePreferencesRepository();
    storage = FakePreferencesService();
    cubit = TravelPreferencesPromptCubit(repository, storage);
  });

  tearDown(() => cubit.close());

  Future<void> pump(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: AppRoutes.traveler,
      routes: [
        GoRoute(
          path: AppRoutes.traveler,
          builder: (_, _) =>
              Scaffold(body: TravelPreferencesPromptCard(cubit: cubit)),
        ),
        GoRoute(
          path: AppRoutes.travelerPreferences,
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.pop(),
              child: const Text('Preferences destination'),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await cubit.load();
    await tester.pumpAndSettle();
  }

  testWidgets('invites a Traveler without interests to choose preferences', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('Chọn sở thích du lịch'), findsOneWidget);
    expect(find.text('Chọn sở thích'), findsOneWidget);
    expect(find.text('Để sau'), findsOneWidget);
  });

  testWidgets('renders nothing when interests are already set', (tester) async {
    repository.preferences = const TravelPreferences(
      interests: ['beach'],
      preferredTransportMode: null,
      travelPace: null,
      riskTolerance: null,
      foodPreferences: [],
    );
    await pump(tester);

    expect(find.text('Chọn sở thích du lịch'), findsNothing);
  });

  testWidgets('opens travel preferences and re-checks them on return', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(find.text('Chọn sở thích'));
    await tester.pumpAndSettle();
    expect(find.text('Preferences destination'), findsOneWidget);

    repository.preferences = const TravelPreferences(
      interests: ['culture'],
      preferredTransportMode: null,
      travelPace: null,
      riskTolerance: null,
      foodPreferences: [],
    );
    await tester.tap(find.text('Preferences destination'));
    await tester.pumpAndSettle();

    expect(repository.getPreferencesCalls, 2);
    expect(find.text('Chọn sở thích du lịch'), findsNothing);
  });

  testWidgets('"Để sau" hides the card and remembers the choice', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();

    expect(find.text('Chọn sở thích du lịch'), findsNothing);
    expect(
      storage.values[AppConstants.travelPreferencesPromptDismissedKey],
      isTrue,
    );
  });
}
