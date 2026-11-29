import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/offline_trip_manifest.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/offline_guidance_cubit.dart';

import '../../support/offline_guidance_fixture.dart';

OfflineGuidanceCubit _cubit(OfflineTripSnapshot snapshot) =>
    OfflineGuidanceCubit(snapshot: snapshot, clock: () => gNow);

void main() {
  test('pairs each stop with the saved leg that ends at it', () async {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);

    final stops = cubit.state.stops;
    expect(stops.map((s) => s.name), ['Điểm 1', 'Điểm 2', 'Điểm kết thúc']);
    expect(stops.map((s) => s.leg?.geometry.first), [gStart, gStopA, gStopB]);
    expect(cubit.state.targetIndex, 0);
    expect(cubit.state.status, OfflineGuidanceStatus.waitingForPosition);
  });

  test('a stop at the same place as the previous one has no leg', () async {
    final cubit = _cubit(
      gSnapshot(
        withEnd: false,
        items: [
          gVisit(1, 1, gStopA, departure: gNow.add(const Duration(hours: 1))),
          gVisit(2, 2, gStopA, departure: gNow.add(const Duration(hours: 2))),
          gVisit(3, 3, gStopB, departure: gNow.add(const Duration(hours: 3))),
        ],
        routes: [gLegSA, gLegAB],
      ),
    );
    addTearDown(cubit.close);

    expect(cubit.state.stops.map((s) => s.leg?.geometry.first), [
      gStart,
      null,
      gStopA,
    ]);
  });

  test('a leg count mismatch falls back to straight-line for every stop', () {
    final cubit = _cubit(gSnapshot(routes: [gLegSA]));
    addTearDown(cubit.close);

    expect(cubit.state.stops.every((s) => s.leg == null), isTrue);
  });

  test('starts at the first stop whose planned departure is ahead', () {
    final cubit = _cubit(
      gSnapshot(
        items: [
          gVisit(
            1,
            1,
            gStopA,
            departure: gNow.subtract(const Duration(hours: 1)),
          ),
          gVisit(2, 2, gStopB, departure: gNow.add(const Duration(hours: 1))),
        ],
      ),
    );
    addTearDown(cubit.close);

    expect(cubit.state.target?.name, 'Điểm 2');
  });

  test('on route it shows the next maneuver and what is left', () {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);

    cubit.updatePosition(
      gFix(const NavigationCoordinate(latitude: 16.0, longitude: 108.002)),
    );

    final state = cubit.state;
    expect(state.status, OfflineGuidanceStatus.onRoute);
    expect(state.nextStep, gTurnRight);
    expect(state.distanceToNextStepMeters, closeTo(320, 30));
    expect(state.remainingDistanceMeters, closeTo(855, 40));
    expect(state.remainingDurationSeconds, greaterThan(0));
  });

  test('three fixes off the saved leg switch to straight-line guidance', () {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);
    const away = NavigationCoordinate(latitude: 16.01, longitude: 108.002);

    cubit.updatePosition(gFix(away));
    cubit.updatePosition(gFix(away, after: const Duration(seconds: 5)));
    expect(cubit.state.status, OfflineGuidanceStatus.onRoute);

    cubit.updatePosition(gFix(away, after: const Duration(seconds: 10)));
    final state = cubit.state;
    expect(state.status, OfflineGuidanceStatus.offRoute);
    expect(state.straightLineMeters, closeTo(1380, 60));
    expect(state.compassDirection, 'Đông Nam');
  });

  test('without a saved leg it gives straight-line guidance only', () {
    final cubit = _cubit(gSnapshot(routes: const []));
    addTearDown(cubit.close);

    cubit.updatePosition(gFix(gStart));

    final state = cubit.state;
    expect(state.status, OfflineGuidanceStatus.noSavedRoute);
    expect(state.nextStep, isNull);
    expect(state.straightLineMeters, closeTo(1070, 20));
    expect(state.compassDirection, 'Đông');
  });

  test('staying at the stop reports arrival; next stop moves on', () {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);

    cubit.updatePosition(gFix(gStopA));
    cubit.updatePosition(gFix(gStopA, after: const Duration(seconds: 25)));
    expect(cubit.state.status, OfflineGuidanceStatus.arrived);
    expect(cubit.state.hasNextStop, isTrue);

    cubit.nextStop();
    expect(cubit.state.target?.name, 'Điểm 2');
    // Immediately re-evaluates last known GPS position so standing still
    // never stalls on "Đang chờ tín hiệu GPS…".
    expect(cubit.state.status, OfflineGuidanceStatus.onRoute);
  });

  test('nextStop before any GPS fix stays waitingForPosition', () {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);

    cubit.nextStop();
    expect(cubit.state.target?.name, 'Điểm 2');
    expect(cubit.state.status, OfflineGuidanceStatus.waitingForPosition);
  });

  test('selectStop switches directly to chosen stop using last position', () {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);

    cubit.updatePosition(gFix(gStopA));
    cubit.selectStop(1);
    expect(cubit.state.targetIndex, 1);
    expect(cubit.state.target?.name, 'Điểm 2');
    expect(cubit.state.status, OfflineGuidanceStatus.onRoute);
  });

  test('reportLocationError surfaces error and recovers on next GPS fix', () {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);

    cubit.reportLocationError();
    expect(cubit.state.status, OfflineGuidanceStatus.locationError);

    cubit.updatePosition(
      gFix(const NavigationCoordinate(latitude: 16.0, longitude: 108.002)),
    );
    expect(cubit.state.status, OfflineGuidanceStatus.onRoute);
  });

  test('the last stop has no next stop', () {
    final cubit = _cubit(gSnapshot());
    addTearDown(cubit.close);

    cubit
      ..nextStop()
      ..nextStop();
    expect(cubit.state.target?.name, 'Điểm kết thúc');
    expect(cubit.state.hasNextStop, isFalse);

    cubit.nextStop();
    expect(cubit.state.target?.name, 'Điểm kết thúc');
  });
}
