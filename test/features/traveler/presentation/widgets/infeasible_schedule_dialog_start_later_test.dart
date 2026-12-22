import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/plan_feasibility_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/infeasible_schedule_dialog.dart';

/// UC-10 D5 (2026-12-22): the server may offer to start later, and names the
/// days a place closed that day opens.
void main() {
  test(
    'reads StartLater and open days, and skips an offer it does not know',
    () {
      final feasibility = PlanFeasibilityModel.fromJson({
        'feasible': false,
        'requiredMinutes': null,
        'options': [
          {
            'kind': 'StartLater',
            'startAtUtc': '2099-05-20T02:30:00Z',
            'availableMinutes': 180,
            'mandatoryPoiIds': [12],
            'allowShorterVisits': false,
            'budgetVnd': null,
            'endAtUtc': '2099-05-20T05:20:00Z',
            'droppedPoiIds': <int>[],
          },
          {
            'kind': 'SomethingNew',
            'startAtUtc': '2099-05-20T02:30:00Z',
            'availableMinutes': 180,
            'mandatoryPoiIds': [12],
            'droppedPoiIds': <int>[],
          },
        ],
        'blockedPlaces': [
          {
            'poiId': 12,
            'poiName': 'Bảo tàng',
            'reason': 'ClosedThatDay',
            'closesAt': null,
            'openDays': [3, 0, 9],
          },
          {
            'poiId': 13,
            'poiName': 'Cầu',
            'reason': 'Unreachable',
            'closesAt': null,
            'openDays': null,
          },
        ],
      });

      expect(feasibility.options.map((option) => option.kind), [
        PlanOptionKind.startLater,
      ]);
      expect(feasibility.blockedPlaces[0].openDays, [3, 0]);
      expect(feasibility.blockedPlaces[1].openDays, isNull);
    },
  );

  testWidgets('names the days a place opens, Monday first', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: InfeasibleScheduleDialog(
            message: 'Không xếp được.',
            selectedMandatoryPois: [],
            tomorrowWindowLabel: '08:00 – 17:00',
            isNextDayOfSelected: false,
            feasibility: PlanFeasibility(
              feasible: false,
              options: [],
              blockedPlaces: [
                BlockedPlace(
                  poiId: 12,
                  poiName: 'Bảo tàng Điêu khắc Chăm',
                  reason: 'ClosedThatDay',
                  openDays: [0, 3, 4],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(
      find.text('Đóng cửa ngày bạn chọn · Mở cửa: Thứ 4, Thứ 5, Chủ nhật'),
      findsOneWidget,
    );
  });

  testWidgets('offers to start later at the time the server found', (
    tester,
  ) async {
    PlanOption? picked;
    final option = PlanOption(
      kind: PlanOptionKind.startLater,
      // 09:30 in Vietnam.
      startAtUtc: DateTime.utc(2099, 5, 20, 2, 30),
      availableMinutes: 180,
      mandatoryPoiIds: const [12],
      allowShorterVisits: false,
      endAtUtc: DateTime.utc(2099, 5, 20, 5, 20),
      droppedPoiIds: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfeasibleScheduleDialog(
            message: 'Không kịp giờ mở cửa.',
            selectedMandatoryPois: const [],
            tomorrowWindowLabel: '08:00 – 11:00',
            isNextDayOfSelected: false,
            feasibility: PlanFeasibility(
              feasible: false,
              options: [option],
              blockedPlaces: const [],
            ),
            onStartLater: (value) => picked = value,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Bắt đầu muộn hơn (09:30) & tạo lại'));
    await tester.pumpAndSettle();

    expect(picked, option);
  });
}
