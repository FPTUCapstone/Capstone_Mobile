import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/pre_trip_check_banner.dart';

const _check = ItineraryPreTripCheck(
  itineraryId: 42,
  date: '2026-12-10',
  weatherAvailable: true,
  stops: [
    PreTripStopRisk(
      itineraryItemId: 9,
      poiId: 41,
      name: 'Bãi biển Mỹ Khê',
      risks: [PreTripRisk(code: 'pre_trip.storm', text: 'Dự báo có dông')],
    ),
    PreTripStopRisk(
      itineraryItemId: 10,
      poiId: 42,
      name: 'Bảo tàng Chăm',
      risks: [
        PreTripRisk(
          code: 'pre_trip.poi_closed',
          text: 'Điểm này có thể đóng cửa vào giờ bạn đến',
        ),
      ],
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  ItineraryPreTripCheck check, {
  bool canReplace = true,
  ValueChanged<int>? onIndoor,
  ValueChanged<int>? onReplace,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: PreTripCheckBanner(
          check: check,
          canReplace: canReplace,
          onFindIndoor: onIndoor ?? (_) {},
          onFindReplacement: onReplace ?? (_) {},
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('lists flagged stops with the matching actions', (tester) async {
    final indoor = <int>[];
    final replace = <int>[];
    await _pump(tester, _check, onIndoor: indoor.add, onReplace: replace.add);

    expect(find.text('Lịch trình ngày 10/12 cần xem lại'), findsOneWidget);
    expect(find.text('Dự báo có dông'), findsOneWidget);
    expect(find.text('Tìm điểm trong nhà'), findsOneWidget);
    expect(find.text('Tìm điểm thay thế'), findsOneWidget);

    await tester.tap(find.text('Tìm điểm trong nhà'));
    await tester.tap(find.text('Tìm điểm thay thế'));
    expect(indoor, [9]);
    expect(replace, [10]);
  });

  testWidgets('a manual itinerary shows the risks without actions', (
    tester,
  ) async {
    await _pump(tester, _check, canReplace: false);

    expect(find.text('Bảo tàng Chăm'), findsOneWidget);
    expect(find.text('Tìm điểm trong nhà'), findsNothing);
    expect(find.text('Tìm điểm thay thế'), findsNothing);
  });

  testWidgets('says when the forecast could not be checked', (tester) async {
    await _pump(
      tester,
      const ItineraryPreTripCheck(
        itineraryId: 42,
        date: '2026-12-10',
        weatherAvailable: false,
        stops: [
          PreTripStopRisk(
            itineraryItemId: 10,
            poiId: 42,
            name: 'Bảo tàng Chăm',
            risks: [PreTripRisk(code: 'pre_trip.poi_inactive', text: 'Ngừng')],
          ),
        ],
      ),
    );

    expect(
      find.text(
        'Chưa kiểm tra được dự báo thời tiết; chỉ kiểm tra giờ mở cửa.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('renders nothing without flagged stops', (tester) async {
    await _pump(
      tester,
      const ItineraryPreTripCheck(
        itineraryId: 42,
        date: '2026-12-10',
        weatherAvailable: true,
        stops: [],
      ),
    );

    expect(find.byType(Card), findsNothing);
    expect(find.textContaining('cần xem lại'), findsNothing);
  });
}
