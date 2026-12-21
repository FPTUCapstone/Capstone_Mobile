import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_operations_page.dart';

import '../tool/service_record_live_test.dart' show checkVehicleSettlement;

// Disposable NextServiceHostTests only, via adb reverse tcp:5317 tcp:5317.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const id = int.fromEnvironment('UAT_RECORD_ID');
  const password = String.fromEnvironment('NEXT_UAT_PASSWORD');
  registerVehicleScreenTest(id, password);
}

void registerVehicleScreenTest(int id, String password) {
  testWidgets('customer receives the vehicle and disputes a missing refund', (
    tester,
  ) async {
    const labels = {
      'receive': 'Tôi đã nhận xe',
      'agree': 'Đồng ý quyết toán',
      'dispute': 'Phản đối biên bản',
      'received': 'Tôi đã nhận lại cọc',
    };
    var opened = false;
    await checkVehicleSettlement(
      id,
      password,
      onScreen: (cubit, action, note) async {
        if (!opened) {
          await tester.pumpWidget(
            MaterialApp(
              home: BlocProvider.value(
                value: cubit,
                child: const ServiceOperationsPage(),
              ),
            ),
          );
          opened = true;
        }
        await tester.pumpAndSettle();
        final button = find.widgetWithText(OutlinedButton, labels[action]!);
        // A longer history can leave the previous scroll position below
        // the action section when the server replaces the record.
        final list = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        list.position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(button, 200, maxScrolls: 10);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        if (action == 'receive') {
          expect(
            find.textContaining('200.000 ₫ và cọc 500.000 ₫'),
            findsOneWidget,
          );
        }
        if (action == 'agree') {
          expect(find.textContaining('Cọc còn lại 450.000 ₫'), findsOneWidget);
        }
        if (note.isNotEmpty) {
          await tester.enterText(find.byType(TextField), note);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.widgetWithText(FilledButton, 'Xác nhận'));
        await tester.pumpAndSettle();
        if (cubit.state.busy) {
          await cubit.stream
              .firstWhere((s) => !s.busy)
              .timeout(const Duration(seconds: 20));
        }
        await tester.pumpAndSettle();
        if (action == 'dispute') {
          expect(
            find.widgetWithText(OutlinedButton, labels['received']!),
            findsNothing,
          );
        }
      },
    );
    await tester.pumpAndSettle();
    // The confirmation button scrolls out of the tree after settlement.
    // Return to the summary above the (now longer) history.
    await tester.scrollUntilVisible(
      find.text('Đã hoàn tất'),
      -200,
      maxScrolls: 12,
    );
    await tester.pumpAndSettle();
    final refunded = find.text('Đã nhận lại cọc');
    await tester.scrollUntilVisible(refunded, 120, maxScrolls: 8);
    expect(refunded, findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(of: refunded, matching: find.byType(Wrap)).first,
        matching: find.text('450.000 ₫'),
      ),
      findsOneWidget,
    );
  }, skip: id <= 0 || password.isEmpty);
}
