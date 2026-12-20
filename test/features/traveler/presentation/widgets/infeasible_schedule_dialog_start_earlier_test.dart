import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/infeasible_schedule_dialog.dart';

void main() {
  testWidgets('offers to start earlier at the time the server suggests (F02)', (
    tester,
  ) async {
    PlanOption? picked;
    final option = PlanOption(
      kind: PlanOptionKind.startEarlier,
      // 14:30 in Vietnam.
      startAtUtc: DateTime.utc(2099, 5, 20, 7, 30),
      availableMinutes: 240,
      mandatoryPoiIds: const [4],
      allowShorterVisits: false,
      endAtUtc: DateTime.utc(2099, 5, 20, 11, 30),
      droppedPoiIds: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfeasibleScheduleDialog(
            message: 'Không kịp giờ tham quan.',
            selectedMandatoryPois: const [],
            tomorrowWindowLabel: '08:00 – 12:00',
            isNextDayOfSelected: true,
            feasibility: PlanFeasibility(
              feasible: false,
              options: [option],
              blockedPlaces: const [],
            ),
            onStartEarlier: (value) => picked = value,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Bắt đầu sớm hơn (14:30) & tạo lại'));
    await tester.pumpAndSettle();

    expect(picked, option);
  });
}
