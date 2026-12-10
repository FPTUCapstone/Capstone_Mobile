import 'dart:convert';

import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/navigation_session_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';

/// Serializes UC-70 API payloads/responses and local queue persistence.
abstract final class OfflineSyncDto {
  /// Exact request item JSON for `POST /api/v1/navigation-sessions/{id}/offline-sync`.
  static Map<String, dynamic> recordToApiJson(OfflineSyncRecord record) {
    final map = <String, dynamic>{
      'clientRecordId': record.clientRecordId,
      'type': record.type.wireName,
      'capturedAtUtc': record.capturedAtUtc.toUtc().toIso8601String(),
      'localVersion': record.localVersion,
    };
    if (record.itemId != null) map['itemId'] = record.itemId;
    if (record.latitude != null) map['latitude'] = record.latitude;
    if (record.longitude != null) map['longitude'] = record.longitude;
    if (record.noteText != null) map['noteText'] = record.noteText;
    if (record.photoRef != null) map['photoRef'] = record.photoRef;
    return map;
  }

  static OfflineSyncBatchResponse batchResponseFromJson(
    Map<String, dynamic> json, {
    required int sessionId,
  }) {
    final batchId = json['batchId'];
    final status = json['status'];
    final syncedAt = _date(json['syncedAtUtc']);
    final summaryRaw = json['summary'];
    final resultsRaw = json['results'];
    if (batchId is! String ||
        status is! String ||
        syncedAt == null ||
        summaryRaw is! Map ||
        resultsRaw is! List) {
      throw const FormatException('Invalid offline sync batch response.');
    }

    final summaryMap = Map<String, dynamic>.from(summaryRaw);
    final summary = OfflineSyncSummary(
      total: _int(summaryMap['total']),
      applied: _int(summaryMap['applied']),
      replayed: _int(summaryMap['replayed']),
      conflicts: _int(summaryMap['conflicts']),
      rejected: _int(summaryMap['rejected']),
    );

    final sessionRaw = json['session'];
    NavigationSession? session;
    if (sessionRaw is Map) {
      session = NavigationSessionModel.fromJson(
        Map<String, dynamic>.from(sessionRaw),
      );
    }

    final results = resultsRaw
        .map((entry) {
          if (entry is! Map) {
            throw const FormatException('Invalid offline sync record result.');
          }
          return _recordResultFromJson(
            Map<String, dynamic>.from(entry),
            sessionId: sessionId,
            itineraryId: session?.itineraryId,
          );
        })
        .toList(growable: false);

    return OfflineSyncBatchResponse(
      batchId: batchId,
      status: status,
      syncedAtUtc: syncedAt,
      summary: summary,
      results: results,
      session: session,
    );
  }

  static OfflineSyncRecordResult _recordResultFromJson(
    Map<String, dynamic> json, {
    required int sessionId,
    int? itineraryId,
  }) {
    final index = json['index'];
    final rawType = json['type'];
    final outcome = OfflineSyncOutcome.fromWire(json['outcome'] as String?);
    if (index is! int || rawType is! String || outcome == null) {
      throw const FormatException('Invalid offline sync record result entry.');
    }
    final clientRecordId = json['clientRecordId'] as String?;
    final parsedType = OfflineSyncRecordType.fromWire(rawType);
    final conflictRaw = json['conflict'];
    OfflineSyncConflict? conflict;
    if (conflictRaw is Map) {
      final map = Map<String, dynamic>.from(conflictRaw);
      conflict = OfflineSyncConflict(
        conflictId: _int(map['conflictId']),
        sessionId: sessionId,
        itineraryId: itineraryId,
        clientRecordId: clientRecordId,
        type: parsedType,
        rawType: rawType,
        field: (map['field'] as String?) ?? 'ItemStatus',
        localValue: (map['localValue'] as String?) ?? '',
        serverValue: (map['serverValue'] as String?) ?? '',
        appliedValue: (map['appliedValue'] as String?) ?? '',
      );
    }
    return OfflineSyncRecordResult(
      index: index,
      clientRecordId: clientRecordId,
      rawType: rawType,
      type: parsedType,
      outcome: outcome,
      reasonCode: json['reasonCode'] as String?,
      conflict: conflict,
    );
  }

  static OfflineSyncConflict conflictFromJson(
    Map<String, dynamic> json, {
    required int sessionId,
  }) {
    final conflictId = json['conflictId'];
    final field = json['field'];
    final localValue = json['localValue'];
    final serverValue = json['serverValue'];
    final appliedValue = json['appliedValue'];
    if (conflictId is! int ||
        field is! String ||
        localValue is! String ||
        serverValue is! String ||
        appliedValue is! String) {
      throw const FormatException('Invalid offline sync conflict entry.');
    }
    final rawType = json['type'] as String?;
    return OfflineSyncConflict(
      conflictId: conflictId,
      sessionId: sessionId,
      clientRecordId: json['clientRecordId'] as String?,
      type: OfflineSyncRecordType.fromWire(rawType),
      rawType: rawType,
      itemId: _optionalInt(json['itemId']),
      field: field,
      localValue: localValue,
      serverValue: serverValue,
      appliedValue: appliedValue,
      capturedAtUtc: _date(json['capturedAtUtc']),
      resolvedAtUtc: _date(json['resolvedAtUtc']),
      acknowledgedAtUtc: _date(json['acknowledgedAtUtc']),
    );
  }

  // ── Local persistence JSON ──────────────────────────────────────────── //

  static List<int> encodeLocalSnapshot(OfflineSyncLocalSnapshot snapshot) {
    final json = <String, dynamic>{
      'schemaVersion': 1,
      'pending': snapshot.pending.map(_recordToLocalJson).toList(),
      'rejected': snapshot.rejected
          .map(
            (item) => {
              'record': _recordToLocalJson(item.record),
              'reasonCode': item.reasonCode,
              'rejectedAtUtc': item.rejectedAtUtc.toUtc().toIso8601String(),
            },
          )
          .toList(),
      'activeBatches': {
        for (final entry in snapshot.activeBatches.entries)
          '${entry.key}': {
            'sessionId': entry.value.sessionId,
            'batchId': entry.value.batchId,
            'recordIds': entry.value.recordIds,
          },
      },
      'knownSessionIds': snapshot.knownSessionIds.toList(),
    };
    return utf8.encode(jsonEncode(json));
  }

  static OfflineSyncLocalSnapshot decodeLocalSnapshot(
    List<int> bytes, {
    required int storageBytes,
  }) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid offline sync local snapshot.');
    }
    final pendingRaw = decoded['pending'];
    final rejectedRaw = decoded['rejected'];
    final batchesRaw = decoded['activeBatches'];
    final knownRaw = decoded['knownSessionIds'];

    final pending = <OfflineSyncRecord>[
      if (pendingRaw is List)
        for (final entry in pendingRaw)
          if (entry is Map)
            _recordFromLocalJson(Map<String, dynamic>.from(entry)),
    ];
    final rejected = <RejectedOfflineRecord>[
      if (rejectedRaw is List)
        for (final entry in rejectedRaw)
          if (entry is Map)
            _rejectedFromLocalJson(Map<String, dynamic>.from(entry)),
    ];
    final activeBatches = <int, OfflineSyncPendingBatch>{};
    if (batchesRaw is Map) {
      for (final entry in batchesRaw.values) {
        if (entry is Map) {
          final map = Map<String, dynamic>.from(entry);
          final sessionId = _optionalInt(map['sessionId']);
          final batchId = map['batchId'];
          final ids = map['recordIds'];
          if (sessionId != null &&
              sessionId > 0 &&
              batchId is String &&
              batchId.isNotEmpty &&
              ids is List) {
            activeBatches[sessionId] = OfflineSyncPendingBatch(
              sessionId: sessionId,
              batchId: batchId,
              recordIds: ids.whereType<String>().toList(growable: false),
            );
          }
        }
      }
    }
    final knownSessionIds = <int>{
      if (knownRaw is List)
        for (final item in knownRaw)
          if (item is int && item > 0) item,
    };

    return OfflineSyncLocalSnapshot(
      pending: List.unmodifiable(pending),
      rejected: List.unmodifiable(rejected),
      activeBatches: Map.unmodifiable(activeBatches),
      storageBytes: storageBytes,
      knownSessionIds: Set.unmodifiable(knownSessionIds),
    );
  }

  static Map<String, dynamic> _recordToLocalJson(OfflineSyncRecord record) => {
    'clientRecordId': record.clientRecordId,
    'sessionId': record.sessionId,
    'itineraryId': record.itineraryId,
    'type': record.type.wireName,
    'capturedAtUtc': record.capturedAtUtc.toUtc().toIso8601String(),
    'localVersion': record.localVersion,
    if (record.itemId != null) 'itemId': record.itemId,
    if (record.latitude != null) 'latitude': record.latitude,
    if (record.longitude != null) 'longitude': record.longitude,
    if (record.stopName != null) 'stopName': record.stopName,
    if (record.itineraryTitle != null) 'itineraryTitle': record.itineraryTitle,
    if (record.noteText != null) 'noteText': record.noteText,
    if (record.photoRef != null) 'photoRef': record.photoRef,
  };

  static OfflineSyncRecord _recordFromLocalJson(Map<String, dynamic> json) {
    final type = OfflineSyncRecordType.fromWire(json['type'] as String?);
    final capturedAt = _date(json['capturedAtUtc']);
    if (type == null || capturedAt == null) {
      throw const FormatException('Invalid stored offline sync record.');
    }
    return OfflineSyncRecord(
      clientRecordId: json['clientRecordId'] as String,
      sessionId: _int(json['sessionId']),
      itineraryId: _int(json['itineraryId']),
      type: type,
      capturedAtUtc: capturedAt,
      localVersion: _optionalInt(json['localVersion']) ?? 1,
      itemId: _optionalInt(json['itemId']),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      stopName: json['stopName'] as String?,
      itineraryTitle: json['itineraryTitle'] as String?,
      noteText: json['noteText'] as String?,
      photoRef: json['photoRef'] as String?,
    );
  }

  static RejectedOfflineRecord _rejectedFromLocalJson(
    Map<String, dynamic> json,
  ) {
    final recordRaw = json['record'];
    final reasonCode = json['reasonCode'];
    final rejectedAt = _date(json['rejectedAtUtc']);
    if (recordRaw is! Map || reasonCode is! String || rejectedAt == null) {
      throw const FormatException('Invalid stored rejected offline record.');
    }
    return RejectedOfflineRecord(
      record: _recordFromLocalJson(Map<String, dynamic>.from(recordRaw)),
      reasonCode: reasonCode,
      rejectedAtUtc: rejectedAt,
    );
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw const FormatException('Expected integer.');
  }

  static int? _optionalInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw const FormatException('Expected optional integer.');
  }

  static DateTime? _date(Object? value) {
    if (value == null) return null;
    final parsed = value is String ? DateTime.tryParse(value) : null;
    if (parsed == null) throw const FormatException('Invalid UTC date.');
    return parsed.toUtc();
  }
}
