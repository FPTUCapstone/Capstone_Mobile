import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/operator_check_in/domain/entities/operator_check_in_models.dart';
import 'package:trip_mate_mobile/features/operator_check_in/presentation/widgets/check_in_result_banner.dart';

void main() {
  Future<void> pumpBanner(WidgetTester tester, CheckInFailure failure) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CheckInResultBanner(failure: failure)),
      ),
    );
  }

  group('CheckInResultBanner uncertain failures', () {
    testWidgets('system failure hides ticket field lines', (tester) async {
      await pumpBanner(
        tester,
        const CheckInFailure(kind: CheckInFailureKind.system),
      );

      expect(find.text('Chưa thể xác nhận điểm danh'), findsOneWidget);
      expect(find.textContaining('Mã đơn đặt tour'), findsNothing);
      expect(find.textContaining('Tên hành khách'), findsNothing);
      expect(find.textContaining('Số lượng hành khách'), findsNothing);
      expect(find.textContaining('Trạng thái vé'), findsNothing);
    });

    testWidgets('network failure hides ticket field lines', (tester) async {
      await pumpBanner(
        tester,
        const CheckInFailure(kind: CheckInFailureKind.network),
      );

      expect(find.text('Chưa thể xác nhận điểm danh'), findsOneWidget);
      expect(find.textContaining('Mã đơn đặt tour'), findsNothing);
      expect(find.textContaining('Tên hành khách'), findsNothing);
      expect(find.textContaining('Số lượng hành khách'), findsNothing);
      expect(find.textContaining('Trạng thái vé'), findsNothing);
    });
  });

  group('CheckInResultBanner non-uncertain failures (regression guard)', () {
    testWidgets('invalidQr failure still shows ticket field lines', (
      tester,
    ) async {
      await pumpBanner(
        tester,
        const CheckInFailure(kind: CheckInFailureKind.invalidQr),
      );

      expect(find.text('Mã đơn đặt tour: Không có thông tin'), findsOneWidget);
      expect(find.text('Tên hành khách: Không có thông tin'), findsOneWidget);
      expect(
        find.text('Số lượng hành khách: Không có thông tin'),
        findsOneWidget,
      );
      expect(find.text('Trạng thái vé: Không xác định'), findsOneWidget);
    });

    testWidgets('alreadyUsed failure still shows ticket field lines', (
      tester,
    ) async {
      await pumpBanner(
        tester,
        const CheckInFailure(kind: CheckInFailureKind.alreadyUsed),
      );

      expect(find.text('Mã đơn đặt tour: Không có thông tin'), findsOneWidget);
      expect(find.text('Tên hành khách: Không có thông tin'), findsOneWidget);
      expect(find.text('Trạng thái vé: Đã sử dụng'), findsOneWidget);
    });
  });
}
