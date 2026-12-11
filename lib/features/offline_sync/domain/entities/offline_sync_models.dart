import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';

/// Supported UC-70 offline record types (exact case matching Backend contract).
enum OfflineSyncRecordType {
  gpsPoint('GpsPoint'),
  itemReached('ItemReached'),
  itemSkipped('ItemSkipped'),
  departed('Departed'),
  finished('Finished'),
  note('Note'),
  photo('Photo');

  const OfflineSyncRecordType(this.wireName);

  final String wireName;

  static OfflineSyncRecordType? fromWire(String? value) {
    for (final type in OfflineSyncRecordType.values) {
      if (type.wireName == value) return type;
    }
    return null;
  }
}

/// Per-record sync outcome from `POST .../offline-sync`.
enum OfflineSyncOutcome {
  applied('Applied'),
  replayed('Replayed'),
  conflict('Conflict'),
  rejected('Rejected');

  const OfflineSyncOutcome(this.wireName);

  final String wireName;

  bool get shouldReleaseLocalCopy => this != OfflineSyncOutcome.rejected;

  static OfflineSyncOutcome? fromWire(String? value) {
    for (final outcome in OfflineSyncOutcome.values) {
      if (outcome.wireName == value) return outcome;
    }
    return null;
  }
}

/// Known `reasonCode` constants from Backend plus client-local session loss.
abstract final class OfflineSyncReasonCodes {
  static const unsupportedRecordType = 'unsupported_record_type';
  static const incompleteRecord = 'incomplete_record';
  static const invalidCoordinates = 'invalid_coordinates';
  static const capturedInFuture = 'captured_in_future';
  static const capturedBeforeSessionStart = 'captured_before_session_start';
  static const capturedAfterSessionEnd = 'captured_after_session_end';
  static const sessionInterrupted = 'session_interrupted';
  static const sessionCompleted = 'session_completed';
  static const itemNotInSnapshot = 'item_not_in_snapshot';
  static const clientRecordIdReused = 'client_record_id_reused';

  /// Client-local reason when `POST .../offline-sync` fails with 403/404
  /// (MSG32: itinerary/session no longer exists or access was lost).
  static const sessionUnavailable = 'session_unavailable';
}

/// One queued offline record captured during an active navigation session.
///
/// `clientRecordId` is generated once at capture and never mutated (BR-166).
final class OfflineSyncRecord extends Equatable {
  OfflineSyncRecord({
    required this.clientRecordId,
    required this.sessionId,
    required this.itineraryId,
    required this.type,
    required DateTime capturedAtUtc,
    this.localVersion = 1,
    this.itemId,
    this.latitude,
    this.longitude,
    this.stopName,
    this.itineraryTitle,
    this.noteText,
    this.photoRef,
  }) : capturedAtUtc = capturedAtUtc.toUtc() {
    if (clientRecordId.trim().isEmpty || clientRecordId.length > 100) {
      throw ArgumentError.value(
        clientRecordId,
        'clientRecordId',
        'Must be 1..100 characters.',
      );
    }
    if (sessionId <= 0 || itineraryId <= 0) {
      throw ArgumentError('sessionId and itineraryId must be positive.');
    }
    if (localVersion < 1) {
      throw ArgumentError.value(localVersion, 'localVersion', 'Must be >= 1.');
    }
    if ((type == OfflineSyncRecordType.itemReached ||
            type == OfflineSyncRecordType.itemSkipped) &&
        (itemId == null || itemId! <= 0)) {
      throw ArgumentError('itemId is required for reach/skip records.');
    }
    if (type == OfflineSyncRecordType.gpsPoint) {
      if (latitude == null ||
          longitude == null ||
          latitude! < -90 ||
          latitude! > 90 ||
          longitude! < -180 ||
          longitude! > 180) {
        throw ArgumentError('Valid latitude/longitude required for GpsPoint.');
      }
    }
    if (type == OfflineSyncRecordType.note) {
      final trimmed = noteText?.trim() ?? '';
      if (trimmed.isEmpty || trimmed.length > 2000) {
        throw ArgumentError('noteText (1..2000 chars) is required for Note.');
      }
    }
    if (type == OfflineSyncRecordType.photo) {
      final trimmed = photoRef?.trim() ?? '';
      if (trimmed.isEmpty || trimmed.length > 1000) {
        throw ArgumentError('photoRef (1..1000 chars) is required for Photo.');
      }
    }
  }

  factory OfflineSyncRecord.gpsPoint({
    required String clientRecordId,
    required int sessionId,
    required int itineraryId,
    required DateTime capturedAtUtc,
    int localVersion = 1,
    required double latitude,
    required double longitude,
    String? itineraryTitle,
  }) => OfflineSyncRecord(
    clientRecordId: clientRecordId,
    sessionId: sessionId,
    itineraryId: itineraryId,
    type: OfflineSyncRecordType.gpsPoint,
    capturedAtUtc: capturedAtUtc,
    localVersion: localVersion,
    latitude: _round6(latitude),
    longitude: _round6(longitude),
    itineraryTitle: itineraryTitle,
  );

  factory OfflineSyncRecord.itemReached({
    required String clientRecordId,
    required int sessionId,
    required int itineraryId,
    required DateTime capturedAtUtc,
    int localVersion = 1,
    required int itemId,
    String? stopName,
    String? itineraryTitle,
  }) => OfflineSyncRecord(
    clientRecordId: clientRecordId,
    sessionId: sessionId,
    itineraryId: itineraryId,
    type: OfflineSyncRecordType.itemReached,
    capturedAtUtc: capturedAtUtc,
    localVersion: localVersion,
    itemId: itemId,
    stopName: stopName,
    itineraryTitle: itineraryTitle,
  );

  factory OfflineSyncRecord.itemSkipped({
    required String clientRecordId,
    required int sessionId,
    required int itineraryId,
    required DateTime capturedAtUtc,
    int localVersion = 1,
    required int itemId,
    String? stopName,
    String? itineraryTitle,
  }) => OfflineSyncRecord(
    clientRecordId: clientRecordId,
    sessionId: sessionId,
    itineraryId: itineraryId,
    type: OfflineSyncRecordType.itemSkipped,
    capturedAtUtc: capturedAtUtc,
    localVersion: localVersion,
    itemId: itemId,
    stopName: stopName,
    itineraryTitle: itineraryTitle,
  );

  factory OfflineSyncRecord.departed({
    required String clientRecordId,
    required int sessionId,
    required int itineraryId,
    required DateTime capturedAtUtc,
    int localVersion = 1,
    String? stopName,
    String? itineraryTitle,
  }) => OfflineSyncRecord(
    clientRecordId: clientRecordId,
    sessionId: sessionId,
    itineraryId: itineraryId,
    type: OfflineSyncRecordType.departed,
    capturedAtUtc: capturedAtUtc,
    localVersion: localVersion,
    stopName: stopName,
    itineraryTitle: itineraryTitle,
  );

  factory OfflineSyncRecord.finished({
    required String clientRecordId,
    required int sessionId,
    required int itineraryId,
    required DateTime capturedAtUtc,
    int localVersion = 1,
    String? itineraryTitle,
  }) => OfflineSyncRecord(
    clientRecordId: clientRecordId,
    sessionId: sessionId,
    itineraryId: itineraryId,
    type: OfflineSyncRecordType.finished,
    capturedAtUtc: capturedAtUtc,
    localVersion: localVersion,
    itineraryTitle: itineraryTitle,
  );

  factory OfflineSyncRecord.note({
    required String clientRecordId,
    required int sessionId,
    required int itineraryId,
    required DateTime capturedAtUtc,
    required String noteText,
    int localVersion = 1,
    int? itemId,
    String? stopName,
    String? itineraryTitle,
  }) => OfflineSyncRecord(
    clientRecordId: clientRecordId,
    sessionId: sessionId,
    itineraryId: itineraryId,
    type: OfflineSyncRecordType.note,
    capturedAtUtc: capturedAtUtc,
    localVersion: localVersion,
    itemId: itemId,
    stopName: stopName,
    itineraryTitle: itineraryTitle,
    noteText: noteText.trim(),
  );

  factory OfflineSyncRecord.photo({
    required String clientRecordId,
    required int sessionId,
    required int itineraryId,
    required DateTime capturedAtUtc,
    required String photoRef,
    int localVersion = 1,
    int? itemId,
    String? stopName,
    String? itineraryTitle,
  }) => OfflineSyncRecord(
    clientRecordId: clientRecordId,
    sessionId: sessionId,
    itineraryId: itineraryId,
    type: OfflineSyncRecordType.photo,
    capturedAtUtc: capturedAtUtc,
    localVersion: localVersion,
    itemId: itemId,
    stopName: stopName,
    itineraryTitle: itineraryTitle,
    photoRef: photoRef.trim(),
  );

  final String clientRecordId;
  final int sessionId;
  final int itineraryId;
  final OfflineSyncRecordType type;
  final DateTime capturedAtUtc;
  final int localVersion;
  final int? itemId;
  final double? latitude;
  final double? longitude;
  final String? stopName;
  final String? itineraryTitle;
  final String? noteText;
  final String? photoRef;

  static double _round6(double value) => double.parse(value.toStringAsFixed(6));

  @override
  List<Object?> get props => [
    clientRecordId,
    sessionId,
    itineraryId,
    type,
    capturedAtUtc,
    localVersion,
    itemId,
    latitude,
    longitude,
    stopName,
    itineraryTitle,
    noteText,
    photoRef,
  ];
}

/// Persisted chunk assignment so retries reuse the exact same `batchId`.
final class OfflineSyncPendingBatch extends Equatable {
  const OfflineSyncPendingBatch({
    required this.sessionId,
    required this.batchId,
    required this.recordIds,
  });

  final int sessionId;
  final String batchId;
  final List<String> recordIds;

  @override
  List<Object?> get props => [sessionId, batchId, recordIds];
}

/// A server-resolved conflict entry (BR-165: server value always prevails).
final class OfflineSyncConflict extends Equatable {
  const OfflineSyncConflict({
    required this.conflictId,
    required this.sessionId,
    this.itineraryId,
    this.clientRecordId,
    this.type,
    this.rawType,
    this.itemId,
    this.stopName,
    required this.field,
    required this.localValue,
    required this.serverValue,
    required this.appliedValue,
    this.capturedAtUtc,
    this.resolvedAtUtc,
    this.acknowledgedAtUtc,
  });

  final int conflictId;
  final int sessionId;
  final int? itineraryId;
  final String? clientRecordId;
  final OfflineSyncRecordType? type;
  final String? rawType;
  final int? itemId;
  final String? stopName;
  final String field;
  final String localValue;
  final String serverValue;
  final String appliedValue;
  final DateTime? capturedAtUtc;
  final DateTime? resolvedAtUtc;
  final DateTime? acknowledgedAtUtc;

  bool get isAcknowledged => acknowledgedAtUtc != null;

  OfflineSyncConflict copyWith({
    int? itineraryId,
    String? stopName,
    DateTime? capturedAtUtc,
    DateTime? resolvedAtUtc,
    DateTime? acknowledgedAtUtc,
  }) => OfflineSyncConflict(
    conflictId: conflictId,
    sessionId: sessionId,
    itineraryId: itineraryId ?? this.itineraryId,
    clientRecordId: clientRecordId,
    type: type,
    rawType: rawType,
    itemId: itemId,
    stopName: stopName ?? this.stopName,
    field: field,
    localValue: localValue,
    serverValue: serverValue,
    appliedValue: appliedValue,
    capturedAtUtc: capturedAtUtc ?? this.capturedAtUtc,
    resolvedAtUtc: resolvedAtUtc ?? this.resolvedAtUtc,
    acknowledgedAtUtc: acknowledgedAtUtc ?? this.acknowledgedAtUtc,
  );

  @override
  List<Object?> get props => [
    conflictId,
    sessionId,
    itineraryId,
    clientRecordId,
    type,
    rawType,
    itemId,
    stopName,
    field,
    localValue,
    serverValue,
    appliedValue,
    capturedAtUtc,
    resolvedAtUtc,
    acknowledgedAtUtc,
  ];
}

/// A local record retained on device after rejection (PC-05).
final class RejectedOfflineRecord extends Equatable {
  RejectedOfflineRecord({
    required this.record,
    required this.reasonCode,
    required DateTime rejectedAtUtc,
  }) : rejectedAtUtc = rejectedAtUtc.toUtc();

  final OfflineSyncRecord record;
  final String reasonCode;
  final DateTime rejectedAtUtc;

  @override
  List<Object?> get props => [record, reasonCode, rejectedAtUtc];
}

/// Summary counters returned by `POST .../offline-sync` (or aggregated across chunks).
final class OfflineSyncSummary extends Equatable {
  const OfflineSyncSummary({
    this.total = 0,
    this.applied = 0,
    this.replayed = 0,
    this.conflicts = 0,
    this.rejected = 0,
  });

  final int total;
  final int applied;
  final int replayed;
  final int conflicts;
  final int rejected;

  int get syncedCount => applied + replayed;

  OfflineSyncSummary operator +(OfflineSyncSummary other) => OfflineSyncSummary(
    total: total + other.total,
    applied: applied + other.applied,
    replayed: replayed + other.replayed,
    conflicts: conflicts + other.conflicts,
    rejected: rejected + other.rejected,
  );

  @override
  List<Object?> get props => [total, applied, replayed, conflicts, rejected];
}

/// Per-record entry in `results[]` of `POST .../offline-sync`.
final class OfflineSyncRecordResult extends Equatable {
  const OfflineSyncRecordResult({
    required this.index,
    required this.clientRecordId,
    required this.rawType,
    required this.type,
    required this.outcome,
    this.reasonCode,
    this.conflict,
  });

  final int index;
  final String? clientRecordId;
  final String rawType;
  final OfflineSyncRecordType? type;
  final OfflineSyncOutcome outcome;
  final String? reasonCode;
  final OfflineSyncConflict? conflict;

  @override
  List<Object?> get props => [
    index,
    clientRecordId,
    rawType,
    type,
    outcome,
    reasonCode,
    conflict,
  ];
}

/// Response of `POST /api/v1/navigation-sessions/{sessionId}/offline-sync`.
final class OfflineSyncBatchResponse extends Equatable {
  const OfflineSyncBatchResponse({
    required this.batchId,
    required this.status,
    required this.syncedAtUtc,
    required this.summary,
    required this.results,
    this.session,
  });

  final String batchId;
  final String status;
  final DateTime syncedAtUtc;
  final OfflineSyncSummary summary;
  final List<OfflineSyncRecordResult> results;
  final NavigationSession? session;

  @override
  List<Object?> get props => [
    batchId,
    status,
    syncedAtUtc,
    summary,
    results,
    session,
  ];
}

/// Snapshot of the current Traveler's local offline sync store.
final class OfflineSyncLocalSnapshot extends Equatable {
  const OfflineSyncLocalSnapshot({
    this.pending = const [],
    this.rejected = const [],
    this.activeBatches = const {},
    this.storageBytes = 0,
    this.knownSessionIds = const {},
  });

  final List<OfflineSyncRecord> pending;
  final List<RejectedOfflineRecord> rejected;
  final Map<int, OfflineSyncPendingBatch> activeBatches;

  /// Exact disk usage of the queue file in bytes (for BR-37 150 MB budget).
  final int storageBytes;

  /// Session IDs that have synced/conflict history on this device so conflicts
  /// can be refreshed from the server.
  final Set<int> knownSessionIds;

  @override
  List<Object?> get props => [
    pending,
    rejected,
    activeBatches,
    storageBytes,
    knownSessionIds,
  ];
}
