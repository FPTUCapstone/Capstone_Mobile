import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/entities/operator_check_in_models.dart';
import 'package:trip_mate_mobile/features/operator_check_in/presentation/widgets/check_in_participant_checklist.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

void main() {
  const participants = [
    BookingParticipantPresence(
      bookingParticipantId: 1,
      fullName: 'Nguyen Van A',
      isPresent: true,
    ),
    BookingParticipantPresence(
      bookingParticipantId: 2,
      fullName: 'Tran Thi B',
      isPresent: false,
    ),
  ];

  testWidgets('renders one row per participant with correct checked state', (
    tester,
  ) async {
    await _pump(
      tester,
      CheckInParticipantChecklist(
        participants: participants,
        onToggle: (_, _) {},
      ),
    );

    expect(find.text('Nguyen Van A'), findsOneWidget);
    expect(find.text('Tran Thi B'), findsOneWidget);
    expect(find.text('1 / 2 hành khách có mặt'), findsOneWidget);

    final checkboxA = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('participant_checkbox_1')),
    );
    expect(checkboxA.value, isTrue);

    final checkboxB = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('participant_checkbox_2')),
    );
    expect(checkboxB.value, isFalse);
  });

  testWidgets('tapping a row invokes onToggle with the right id and bool', (
    tester,
  ) async {
    int? toggledId;
    bool? toggledValue;
    await _pump(
      tester,
      CheckInParticipantChecklist(
        participants: participants,
        onToggle: (id, present) {
          toggledId = id;
          toggledValue = present;
        },
      ),
    );

    await tester.tap(find.byKey(const ValueKey('participant_checkbox_2')));
    await tester.pump();

    expect(toggledId, 2);
    expect(toggledValue, isTrue);
  });

  testWidgets('renders nothing for an empty list', (tester) async {
    await _pump(
      tester,
      CheckInParticipantChecklist(participants: const [], onToggle: (_, _) {}),
    );

    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Xác nhận hành khách có mặt'), findsNothing);
  });

  testWidgets('disables rows when busy', (tester) async {
    await _pump(
      tester,
      CheckInParticipantChecklist(
        participants: participants,
        onToggle: (_, _) {},
        busy: true,
      ),
    );

    final checkboxA = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('participant_checkbox_1')),
    );
    expect(checkboxA.onChanged, isNull);
  });
}
