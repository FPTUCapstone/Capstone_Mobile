import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/scheduling_input_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/scheduling_input_draft.dart';

Map<String, dynamic> _place(int id, String name, int minutes) => {
  'id': id,
  'name': name,
  'categoryName': 'Culture',
  'address': null,
  'latitude': 16.05,
  'longitude': 108.22,
  'averageVisitDurationMinutes': minutes,
  'estimatedVisitCost': 60000,
  'openingHoursKnown': true,
  'hasShelter': false,
};

/// What the server answers for one plan (GET /scheduling-requests/{id}).
Map<String, dynamic> _json({Map<String, dynamic>? trip}) => {
  'schedulingRequestId': 55,
  'startAtUtc': '2099-06-01T00:30:00+00:00',
  'timeZoneId': 'Asia/Ho_Chi_Minh',
  'availableMinutes': 570,
  'start': {
    'latitude': 16.1,
    'longitude': 108.25,
    'name': 'AO DAI SHOW DA NANG',
    'poiId': null,
  },
  'exploration': {
    'latitude': 16.05,
    'longitude': 108.22,
    'name': 'Công viên',
    'poiId': 2,
  },
  'endPoi': {
    'latitude': 16.07,
    'longitude': 108.21,
    'name': 'Sea Breeze Condotel',
    'poiId': 90,
  },
  'returnToStart': false,
  'transportMode': 'Walking',
  'searchRadiusKm': 5,
  'budgetVnd': 800000,
  'restPreference': 'None',
  'lunchBreak': true,
  'mandatoryPois': [_place(2, 'Công viên', 60), _place(4, 'VinWonders', 180)],
  'unavailablePlaceCount': 1,
  'trip': trip,
};

void main() {
  test('plan again starts from what was entered for that plan (F07)', () {
    final input = SchedulingInputModel.fromJson(_json());
    final draft = draftFromSchedulingInput(input);

    expect(input.unavailablePlaceCount, 1);
    expect(draft.startAt, DateTime.utc(2099, 6, 1, 7, 30));
    expect(draft.endTime, const TimeOfDay(hour: 17, minute: 0));
    expect(draft.availableMinutes, 570);
    expect(draft.startLabel, 'AO DAI SHOW DA NANG');
    expect(draft.startLocation!.latitude, 16.1);
    expect(draft.explorationPoi!.id, 2);
    expect(draft.endPoi!.id, 90);
    expect(draft.mandatoryPois.map((poi) => poi.id), [2, 4]);
    expect(draft.mandatoryPois.last.averageVisitDurationMinutes, 180);
    expect(draft.transportMode, TransportMode.walking);
    expect(draft.restPreference, RestPreference.none);
    expect(draft.returnToStart, isFalse);
    expect(draft.searchRadiusKm, 5);
    expect(draft.budgetVnd, 800000);
    expect(draft.budgetText, '800000');
    expect(draft.lunchBreak, isTrue);
    expect(draft.dayCount, 1);
  });

  test('plan again restores a trip of several days', () {
    final draft = draftFromSchedulingInput(
      SchedulingInputModel.fromJson(
        _json(
          trip: {
            'title': 'QA 2 ngày',
            'days': [
              {'startTime': '08:00:00', 'endTime': '17:00:00'},
              {'startTime': '07:30:00', 'endTime': '20:00:00'},
            ],
            'lodging': {
              'latitude': 16.07,
              'longitude': 108.21,
              'name': 'Sea Breeze Condotel',
              'poiId': 90,
            },
          },
        ),
      ),
    );

    expect(draft.dayCount, 2);
    expect(draft.tripTitle, 'QA 2 ngày');
    expect(draft.lodgingPoi!.poiId, 90);
    expect(draft.dayHours.map((day) => (day.startMinutes, day.endMinutes)), [
      (480, 1020),
      (450, 1200),
    ]);
  });
}
