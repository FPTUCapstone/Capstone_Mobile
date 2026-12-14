import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_weather_tips.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_pre_trip_check_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_suggestion_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_weather_tips_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/itinerary_detail_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/itinerary_detail_page.dart';

ItineraryDetail _detail({int schedulingRequestId = 20}) {
  // Tomorrow, whatever the clock says when the test runs.
  final arrival = DateTime.now().toUtc().add(const Duration(days: 1));
  return ItineraryDetail(
    itineraryId: 10,
    schedulingRequestId: schedulingRequestId,
    title: 'Ngày mai',
    version: 1,
    status: 'Active',
    validFrom: arrival,
    validTo: arrival.add(const Duration(hours: 2)),
    canManage: true,
    totalEstimatedCost: 0,
    totalDurationMinutes: 60,
    items: [
      ItineraryDetailItem(
        itemId: 1,
        sequenceNo: 1,
        poiId: 7,
        poiName: 'Bãi biển Mỹ Khê',
        category: 'Biển',
        itemKind: ItineraryItemKind.visit,
        plannedArrival: arrival,
        plannedDeparture: arrival.add(const Duration(hours: 1)),
        travelDurationFromPreviousMinutes: null,
        stayDurationMinutes: 60,
        estimatedCost: null,
        isMandatory: false,
        recommendationReason: null,
        isUnavailable: false,
      ),
    ],
  );
}

const _check = ItineraryPreTripCheck(
  itineraryId: 10,
  date: '2026-12-10',
  weatherAvailable: true,
  stops: [
    PreTripStopRisk(
      itineraryItemId: 1,
      poiId: 7,
      name: 'Bãi biển Mỹ Khê',
      risks: [PreTripRisk(code: 'pre_trip.storm', text: 'Dự báo có dông')],
    ),
  ],
);

final class _Repository implements ItineraryRepository {
  _Repository(this.detail);

  final ItineraryDetail detail;

  @override
  Future<ItineraryDetail> getById(int itineraryId) async => detail;

  @override
  Future<ItineraryDetail> accept(int itineraryId) => throw UnimplementedError();

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> updateStops({
    required int itineraryId,
    required List<ItineraryStop> stops,
    required String idempotencyKey,
    Map<int, StopRemovalReason> removalReasons = const {},
    bool requireCurrentVersion = false,
  }) => throw UnimplementedError();
}

final class _PreTripRepository implements ItineraryPreTripCheckRepository {
  final calls = <int>[];

  @override
  Future<ItineraryPreTripCheck?> getPreTripCheck(int itineraryId) async {
    calls.add(itineraryId);
    return _check;
  }
}

final class _NoWeather implements ItineraryWeatherTipsRepository {
  @override
  Future<ItineraryWeatherTips?> getWeatherTips(int itineraryId) async => null;
}

final class _Suggestions implements ItinerarySuggestionRepository {
  final indoorRequests = <bool>[];

  @override
  Future<void> closeFillPrompt(int itineraryId) async {}

  @override
  Future<ItinerarySuggestions> getSuggestions({
    required int itineraryId,
    required SuggestionKind kind,
    required int itemId,
    bool indoorOnly = false,
  }) async {
    indoorRequests.add(indoorOnly);
    return ItinerarySuggestions(
      itineraryId: itineraryId,
      kind: kind,
      searchRadiusKm: 10,
      items: const [],
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  ItineraryDetail detail,
  _PreTripRepository preTrip,
  _Suggestions suggestions,
) async {
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final cubit = ItineraryDetailCubit(repository: _Repository(detail));
  addTearDown(cubit.close);
  await tester.pumpWidget(
    MaterialApp(
      home: BlocProvider.value(
        value: cubit,
        child: ItineraryDetailPage(
          itineraryId: 10,
          weatherTipsRepository: _NoWeather(),
          preTripCheckRepository: preTrip,
          suggestionRepository: suggestions,
          useMapbox: false,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('shows the risks of tomorrow and opens indoor suggestions', (
    tester,
  ) async {
    final preTrip = _PreTripRepository();
    final suggestions = _Suggestions();
    await _pump(tester, _detail(), preTrip, suggestions);

    expect(preTrip.calls, [10]);
    expect(find.byKey(const Key('pre_trip_check_banner')), findsOneWidget);
    expect(find.text('Cần xem lại: Dự báo có dông'), findsOneWidget);

    await tester.tap(find.text('Tìm điểm trong nhà'));
    await tester.pumpAndSettle();

    expect(suggestions.indoorRequests, [true]);
  });

  testWidgets('a manual itinerary shows the risks without actions', (
    tester,
  ) async {
    await _pump(
      tester,
      _detail(schedulingRequestId: 0),
      _PreTripRepository(),
      _Suggestions(),
    );

    expect(find.byKey(const Key('pre_trip_check_banner')), findsOneWidget);
    expect(find.text('Tìm điểm trong nhà'), findsNothing);
  });
}
