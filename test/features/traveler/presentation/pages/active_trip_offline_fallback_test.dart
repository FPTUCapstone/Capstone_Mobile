import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/network_info.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/active_trip_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/offline_itinerary_map_page.dart';

import '../../support/offline_fixture.dart';
import '../../support/offline_guidance_fixture.dart';
import '../cubit/active_trip_cubit_test.dart';

void usePhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  Widget app({
    required bool online,
    FakeOfflineRepository? offline,
    String? title = 'Real Trip',
    ItineraryRepository? repository,
    FakeSessionRepository? sessions,
  }) {
    final sessionRepo =
        sessions ??
        (FakeSessionRepository()..startFailure = const NetworkFailure());
    return MaterialApp(
      home: ActiveTripPage(
        itineraryId: 101,
        title: title,
        repository: repository,
        sessionRepository: sessionRepo,
        locationTracker: FakeLocationTracker(),
        offlineRepository:
            offline ??
            (FakeOfflineRepository()
              ..manifest = offlineFixture(snapshot: gSnapshot())),
        networkInfo: _Network(online),
        clock: () => gNow,
        useMapbox: false,
      ),
    );
  }

  testWidgets(
    'offline with a downloaded package seamlessly enters unified offline guidance inside ActiveTripPage',
    (tester) async {
      usePhoneSurface(tester);
      final sessions = FakeSessionRepository()
        ..startFailure = const NetworkFailure();
      await tester.pumpWidget(app(online: false, sessions: sessions));
      await tester.pumpAndSettle();

      // Jumps straight into unified Coastal Heritage offline guidance (no error wall).
      expect(find.byType(OfflineItineraryMapPage), findsOneWidget);
      expect(find.text('Không thể bắt đầu dẫn đường'), findsNothing);
      expect(find.text('Ngoại tuyến'), findsOneWidget);
      expect(find.text('Đang đến: Điểm 1'), findsOneWidget);
      expect(
        find.text(
          'Ngoại tuyến — chỉ hướng dẫn đường, chưa ghi nhận tiến trình.',
        ),
        findsOneWidget,
      );

      // Tapping retry-online attempts starting the online session again and
      // seamlessly returns to online ActiveTripPage when the server responds.
      expect(sessions.calls.where((c) => c.startsWith('start:')).length, 1);
      await tester.tap(find.byTooltip('Thử kết nối lại'));
      await tester.pumpAndSettle();
      expect(sessions.calls.where((c) => c.startsWith('start:')).length, 2);
      expect(find.byType(OfflineItineraryMapPage), findsNothing);

      // Dispose ActiveTripPage cleanly so periodic arrival timer cancels.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('online, the start error does not enter offline guidance', (
    tester,
  ) async {
    usePhoneSurface(tester);
    await tester.pumpWidget(app(online: true));
    await tester.pumpAndSettle();

    expect(find.text('Không thể bắt đầu dẫn đường'), findsOneWidget);
    expect(find.byType(OfflineItineraryMapPage), findsNothing);
  });

  testWidgets(
    'offline without a readable package shows calm offline error card',
    (tester) async {
      usePhoneSurface(tester);
      final offline = FakeOfflineRepository()
        ..manifest = offlineFixture(locked: true);
      await tester.pumpWidget(app(online: false, offline: offline));
      await tester.pumpAndSettle();

      expect(find.text('Không thể bắt đầu dẫn đường'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(find.byType(OfflineItineraryMapPage), findsNothing);
    },
  );

  testWidgets(
    'offline metadata failure with a downloaded package seamlessly enters offline guidance',
    (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        app(online: false, title: null, repository: _FailingItineraries()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineItineraryMapPage), findsOneWidget);
      expect(find.text('Không thể tải chuyến đi'), findsNothing);
      expect(find.text('Đang đến: Điểm 1'), findsOneWidget);
    },
  );
}

final class _Network implements NetworkInfo {
  _Network(this.online);
  final bool online;
  @override
  Future<bool> get isConnected async => online;
  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();
}

final class _FailingItineraries implements ItineraryRepository {
  @override
  Future<ItineraryDetail> getById(int itineraryId) async =>
      throw const NetworkFailure();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
