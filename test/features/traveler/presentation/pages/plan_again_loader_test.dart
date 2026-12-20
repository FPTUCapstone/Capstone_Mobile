import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/scheduling_input.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/scheduling_input_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/plan_again_loader.dart';

final class _Inputs implements SchedulingInputRepository {
  bool fail = true;
  int? asked;

  @override
  Future<SchedulingInput> getSchedulingInput(int schedulingRequestId) async {
    asked = schedulingRequestId;
    if (fail) throw Exception('offline');
    return SchedulingInput(
      startAtUtc: DateTime.utc(2099, 6, 1, 1),
      availableMinutes: 480,
      start: const SchedulingInputLocation(
        latitude: 16.1,
        longitude: 108.25,
        name: 'AO DAI SHOW DA NANG',
      ),
      exploration: const SchedulingInputLocation(
        latitude: 16.05,
        longitude: 108.22,
      ),
      returnToStart: true,
      transportMode: TransportMode.car,
      searchRadiusKm: 10,
      restPreference: RestPreference.auto,
      lunchBreak: false,
      mandatoryPois: const [],
      unavailablePlaceCount: 0,
    );
  }
}

void main() {
  testWidgets('says so when the input cannot be read, and tries again', (
    tester,
  ) async {
    final repository = _Inputs();
    final drafts = CreateItineraryDraftStore();
    await tester.pumpWidget(
      MaterialApp(
        home: PlanAgainLoader(
          schedulingRequestId: 55,
          repository: repository,
          draftStore: drafts,
          formBuilder: (_) => Text('form: ${drafts.draft?.startLabel}'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.asked, 55);
    expect(find.textContaining('Chưa lấy được thông tin'), findsOneWidget);
    expect(find.textContaining('form:'), findsNothing);

    repository.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(find.text('form: AO DAI SHOW DA NANG'), findsOneWidget);
  });
}
