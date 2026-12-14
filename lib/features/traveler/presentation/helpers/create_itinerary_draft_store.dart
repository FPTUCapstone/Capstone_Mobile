import 'dart:convert';

import 'package:flutter/material.dart' show TimeOfDay;
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';

/// What the Traveler entered on the planning page.
typedef CreateItineraryDraft = ({
  DeviceLocation? startLocation,
  String? startLabel,
  SelectablePoi? explorationPoi,
  SelectablePoi? endPoi,
  List<SelectablePoi> mandatoryPois,
  DateTime startAt,
  TimeOfDay endTime,
  int? availableMinutes,
  String? durationError,
  TransportMode transportMode,
  RestPreference restPreference,
  bool returnToStart,
  double searchRadiusKm,
  bool lunchBreak,
  String budgetText,
  double? budgetVnd,
  String? budgetError,
});

/// Keep form reads synchronous. Persist locations and plans only in secure
/// storage, bound to the traveler's login session across process restarts.
final class CreateItineraryDraftStore {
  CreateItineraryDraftStore() : _storage = null, _sessionKey = null;
  CreateItineraryDraftStore._(this._storage, this._sessionKey);

  static const _key = 'traveler.planningDraft.v1';
  final SecureStorageService? _storage;
  final Future<String?> Function()? _sessionKey;
  CreateItineraryDraft? _draft;
  int _revision = 0;
  Future<void> _pending = Future.value();
  Future<void> get pending => _pending;
  CreateItineraryDraft? get draft => _draft;

  static Future<CreateItineraryDraftStore> open(
    SecureStorageService storage,
    Future<String?> Function() sessionKey,
  ) async {
    final store = CreateItineraryDraftStore._(storage, sessionKey);
    try {
      final raw = await storage.read(_key);
      if (raw == null) return store;
      final session = await sessionKey();
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (session != null && session == data['session']) {
        store._draft = _decode(data);
      } else {
        await storage.delete(_key);
      }
    } catch (_) {
      // A damaged draft or unavailable device storage must not block startup.
    }
    return store;
  }

  set draft(CreateItineraryDraft? value) {
    _draft = value;
    final storage = _storage;
    if (storage == null) return;
    // Serialize saves and logout deletion, and
    // skip superseded edits while a previous write is still in flight.
    final revision = ++_revision;
    _pending = _pending.then((_) async {
      try {
        if (value == null) {
          await storage.delete(_key);
          return;
        }
        if (revision != _revision) return;
        final id = await _sessionKey!();
        if (id == null || revision != _revision) return;
        await storage.write(
          _key,
          jsonEncode({'session': id, ..._encode(value)}),
        );
      } catch (_) {
        // The current form remains usable in memory on storage failure.
      }
    });
  }

  void clear() => draft = null;
}

Map<String, Object?>? _poi(SelectablePoi? value) => value == null
    ? null
    : {
        'id': value.id,
        'name': value.name,
        'address': value.address,
        'latitude': value.latitude,
        'longitude': value.longitude,
        'averageVisitDurationMinutes': value.averageVisitDurationMinutes,
        'estimatedVisitCost': value.estimatedVisitCost,
        'openingHoursKnown': value.openingHoursKnown,
        'hasShelter': value.hasShelter,
        'categoryName': value.categoryName,
      };

SelectablePoi _readPoi(dynamic data) => SelectablePoi(
  id: data['id'] as int,
  name: data['name'] as String,
  address: data['address'] as String?,
  latitude: data['latitude'] as double,
  longitude: data['longitude'] as double,
  averageVisitDurationMinutes: data['averageVisitDurationMinutes'] as int,
  estimatedVisitCost: data['estimatedVisitCost'] as double?,
  openingHoursKnown: data['openingHoursKnown'] as bool,
  hasShelter: data['hasShelter'] as bool,
  categoryName: data['categoryName'] as String?,
);

Map<String, Object?> _encode(CreateItineraryDraft value) => {
  'startLabel': value.startLabel,
  'availableMinutes': value.availableMinutes,
  'durationError': value.durationError,
  'returnToStart': value.returnToStart,
  'searchRadiusKm': value.searchRadiusKm,
  'lunchBreak': value.lunchBreak,
  'budgetText': value.budgetText,
  'budgetVnd': value.budgetVnd,
  'budgetError': value.budgetError,
  'latitude': value.startLocation?.latitude,
  'longitude': value.startLocation?.longitude,
  'explorationPoi': _poi(value.explorationPoi),
  'endPoi': _poi(value.endPoi),
  'mandatoryPois': value.mandatoryPois.map(_poi).toList(),
  'startAt': value.startAt.toIso8601String(),
  'endHour': value.endTime.hour,
  'endMinute': value.endTime.minute,
  'transportMode': value.transportMode.name,
  'restPreference': value.restPreference.name,
};

CreateItineraryDraft _decode(Map<String, dynamic> data) {
  final hour = data['endHour'] as int;
  final minute = data['endMinute'] as int;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    throw const FormatException();
  }
  return (
    startLabel: data['startLabel'] as String?,
    availableMinutes: data['availableMinutes'] as int?,
    durationError: data['durationError'] as String?,
    returnToStart: data['returnToStart'] as bool,
    searchRadiusKm: data['searchRadiusKm'] as double,
    lunchBreak: data['lunchBreak'] as bool,
    budgetText: data['budgetText'] as String,
    budgetVnd: data['budgetVnd'] as double?,
    budgetError: data['budgetError'] as String?,
    startLocation: data['latitude'] == null
        ? null
        : DeviceLocation(
            latitude: data['latitude'] as double,
            longitude: data['longitude'] as double,
          ),
    explorationPoi: data['explorationPoi'] == null
        ? null
        : _readPoi(data['explorationPoi']),
    endPoi: data['endPoi'] == null ? null : _readPoi(data['endPoi']),
    mandatoryPois: (data['mandatoryPois'] as List).map(_readPoi).toList(),
    startAt: DateTime.parse(data['startAt'] as String),
    endTime: TimeOfDay(hour: hour, minute: minute),
    transportMode: TransportMode.values.byName(data['transportMode'] as String),
    restPreference: RestPreference.values.byName(
      data['restPreference'] as String,
    ),
  );
}
