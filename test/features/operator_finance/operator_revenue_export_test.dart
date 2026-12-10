import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/operator_finance/data/repositories/demo_operator_finance_repository.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/cubit/operator_revenue_cubit.dart';
import 'package:trip_mate_mobile/features/operator_finance/presentation/widgets/operator_revenue_report_view.dart';

void main() {
  testWidgets(
    'UC-45 OperatorRevenueReportView exports revenue report (.xlsx)',
    (tester) async {
      final cubit = OperatorRevenueCubit(const DemoOperatorFinanceRepository());
      addTearDown(cubit.close);
      await cubit.ensureLoaded();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: OperatorRevenueReportView(cubit: cubit)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Xuất báo cáo'), findsOneWidget);
      await tester.tap(find.text('Xuất báo cáo'));
      await tester.pumpAndSettle();

      expect(find.text('Xuất báo cáo doanh thu (.xlsx)'), findsOneWidget);
      await tester.tap(find.text('Xuất tệp Excel'));
      await tester.pumpAndSettle();

      expect(find.textContaining('revenue-demo.xlsx'), findsWidgets);
      expect(find.text('Tải xuống'), findsWidgets);
    },
  );
}
