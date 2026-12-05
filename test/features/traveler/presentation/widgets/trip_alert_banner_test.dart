import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/trip_alert.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_alert_banner.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_alerts_sheet.dart';

void main() {
  testWidgets('weather warning exposes the skip shortcut', (tester) async {
    var skipRequests = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TripAlertBanner(
            alert: TripAlert(
              id: '51',
              title: 'Heavy rain',
              description: 'Heavy rain is forecast at the next stop.',
              severity: AlertSeverity.warning,
              type: TripAlertType.weather,
              affectedStopName: 'My Khe Beach',
              timestamp: DateTime.utc(2026, 10, 28, 9),
              messageCode: 'trip_alert.severe_weather',
              rainIntensityMmPerHour: 12,
              canSkipAffectedStop: true,
            ),
            onDismiss: () {},
            onSkipAffectedStop: () => skipRequests++,
          ),
        ),
      ),
    );

    expect(find.text('Bỏ qua điểm này'), findsOneWidget);
    await tester.tap(find.text('Bỏ qua điểm này'));
    expect(skipRequests, 1);
  });

  testWidgets('extreme rain does not assume the affected stop is Outdoor', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TripAlertBanner(
            alert: TripAlert(
              id: '52',
              title: 'Extreme rain',
              description: 'Extreme rain is forecast at the next stop.',
              severity: AlertSeverity.warning,
              type: TripAlertType.weather,
              affectedStopName: 'Museum',
              timestamp: DateTime.utc(2026, 10, 28, 9),
              messageCode: 'trip_alert.severe_weather',
              rainIntensityMmPerHour: 55,
            ),
            onDismiss: () {},
            onSkipAffectedStop: () {},
          ),
        ),
      ),
    );

    expect(find.text('Bỏ qua điểm này'), findsNothing);
  });

  testWidgets('reviewed Outdoor extreme rain offers the skip shortcut', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TripAlertBanner(
            alert: TripAlert(
              id: '54',
              title: 'Extreme rain',
              description: 'Extreme rain at the beach.',
              severity: AlertSeverity.warning,
              type: TripAlertType.weather,
              affectedStopName: 'My Khe Beach',
              timestamp: DateTime.utc(2026, 10, 28, 9),
              messageCode: 'trip_alert.severe_weather',
              rainIntensityMmPerHour: 55,
              canSkipAffectedStop: true,
            ),
            onDismiss: () {},
            onSkipAffectedStop: () {},
          ),
        ),
      ),
    );

    expect(find.text('Bỏ qua điểm này'), findsOneWidget);
  });

  testWidgets('thunderstorm at an unreviewed stop has no skip shortcut', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TripAlertBanner(
            alert: TripAlert(
              id: '53',
              title: 'Thunderstorm',
              description: 'Thunderstorm at the destination.',
              severity: AlertSeverity.warning,
              type: TripAlertType.weather,
              affectedStopName: 'Museum',
              timestamp: DateTime.utc(2026, 10, 28, 9),
              messageCode: 'trip_alert.severe_weather',
              rainIntensityMmPerHour: 20,
              canSkipAffectedStop: false,
            ),
            onDismiss: () {},
            onSkipAffectedStop: () {},
          ),
        ),
      ),
    );

    expect(find.text('Bỏ qua điểm này'), findsNothing);
  });

  testWidgets(
    'stop overstay warning offers Leave this stop and hides Confirm arrived',
    (tester) async {
      var departRequests = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripAlertBanner(
              alert: TripAlert(
                id: 'local-overstay:7',
                title: 'Stay time exceeded',
                description:
                    'You have stayed past the planned departure time at Cham Museum.',
                severity: AlertSeverity.warning,
                type: TripAlertType.delay,
                affectedStopName: 'Cham Museum',
                timestamp: DateTime.utc(2026, 10, 28, 10, 16),
                messageCode: TripAlert.stopOverstayMessageCode,
                affectedItemId: 7,
              ),
              onDismiss: () {},
              onConfirmArrival: () {},
              onDepartStop: () => departRequests++,
            ),
          ),
        ),
      );

      expect(find.text('Xác nhận đã đến'), findsNothing);
      expect(find.text('Rời điểm ngay'), findsOneWidget);
      await tester.tap(find.text('Rời điểm ngay'));
      expect(departRequests, 1);
    },
  );

  testWidgets(
    'TripAlertsSheet hides Confirm arrived and shows Leave this stop for unresolved overstay',
    (tester) async {
      var departRequests = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripAlertsSheet(
              alerts: [
                TripAlert(
                  id: '6',
                  type: TripAlertType.delay,
                  severity: AlertSeverity.warning,
                  title: 'Stay time exceeded',
                  description:
                      'You have stayed past the planned departure time (17:03) at Linh Ung Pagoda.',
                  affectedStopName: 'Linh Ung Pagoda',
                  timestamp: DateTime.utc(2026, 11, 23, 10, 23),
                  messageCode: TripAlert.stopOverstayMessageCode,
                  affectedItemId: 150657,
                ),
                TripAlert(
                  id: '5',
                  type: TripAlertType.delay,
                  severity: AlertSeverity.warning,
                  title: 'Stay time exceeded',
                  description: 'Resolved overstay',
                  affectedStopName: 'Cham Museum',
                  timestamp: DateTime.utc(2026, 11, 23, 9, 23),
                  resolvedAt: DateTime.utc(2026, 11, 23, 9, 40),
                  messageCode: TripAlert.stopOverstayMessageCode,
                  affectedItemId: 150656,
                ),
              ],
              onConfirmArrival: (_) {},
              onDepartStop: (_) => departRequests++,
            ),
          ),
        ),
      );

      expect(find.text('Xác nhận đã đến'), findsNothing);
      expect(find.text('Rời điểm ngay'), findsOneWidget);
      await tester.tap(find.text('Rời điểm ngay'));
      expect(departRequests, 1);
    },
  );

  testWidgets('banner stays compact for long copy and opens/dismisses cleanly', (
    tester,
  ) async {
    var openCount = 0;
    var dismissCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: TripAlertBanner(
              alert: TripAlert(
                id: '55',
                title: 'Cập nhật lịch trình có tiêu đề rất dài cho màn nhỏ',
                description:
                    'Cầu Rồng (Dragon Bridge) sắp vượt quá thời gian dự kiến. Bạn có thể xác nhận đã đến hoặc mở chi tiết để điều chỉnh lịch trình.',
                severity: AlertSeverity.warning,
                type: TripAlertType.delay,
                affectedStopName: 'Cầu Rồng',
                timestamp: DateTime.utc(2026, 11, 29, 10, 43),
              ),
              onDismiss: () => dismissCount++,
              onOpen: () => openCount++,
              onConfirmArrival: () {},
            ),
          ),
        ),
      ),
    );

    final bannerSize = tester.getSize(find.byType(TripAlertBanner));
    expect(bannerSize.height, lessThanOrEqualTo(80));
    expect(find.text('Đã đến'), findsOneWidget);

    await tester.tap(
      find.text('Cập nhật lịch trình có tiêu đề rất dài cho màn nhỏ'),
    );
    expect(openCount, 1);

    await tester.tap(find.byTooltip('Đóng cảnh báo'));
    expect(dismissCount, 1);
  });
}
