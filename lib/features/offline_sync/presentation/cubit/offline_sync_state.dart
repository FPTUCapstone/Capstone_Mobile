import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';

enum OfflineSyncStatus {
  idle,
  syncing,
  completed,
  postponed,
  error,
  sessionExpired,
}

enum OfflineSyncToastType { success, warning, error, info }

final class OfflineSyncToast extends Equatable {
  const OfflineSyncToast({
    required this.id,
    required this.message,
    this.type = OfflineSyncToastType.info,
  });

  final int id;
  final String message;
  final OfflineSyncToastType type;

  @override
  List<Object?> get props => [id, message, type];
}

final class OfflineSyncState extends Equatable {
  const OfflineSyncState({
    this.status = OfflineSyncStatus.idle,
    this.isOnline = true,
    this.pendingRecords = const [],
    this.rejectedRecords = const [],
    this.conflicts = const [],
    this.knownSessionIds = const {},
    this.storageBytes = 0,
    this.uploadedCount = 0,
    this.remainingCount = 0,
    this.elapsed = Duration.zero,
    this.lastSummary,
    this.lastSyncedAtUtc,
    this.lastSyncedSessions = const {},
    this.errorMessage,
    this.canRetryFailed = false,
    this.requiresReAuth = false,
    this.isBannerPostponed = false,
    this.isRefreshingConflicts = false,
    this.acknowledgingConflictIds = const {},
    this.toast,
  });

  final OfflineSyncStatus status;
  final bool isOnline;
  final List<OfflineSyncRecord> pendingRecords;
  final List<RejectedOfflineRecord> rejectedRecords;
  final List<OfflineSyncConflict> conflicts;
  final Set<int> knownSessionIds;
  final int storageBytes;
  final int uploadedCount;
  final int remainingCount;
  final Duration elapsed;
  final OfflineSyncSummary? lastSummary;
  final DateTime? lastSyncedAtUtc;
  final Map<int, NavigationSession> lastSyncedSessions;
  final String? errorMessage;
  final bool canRetryFailed;
  final bool requiresReAuth;
  final bool isBannerPostponed;
  final bool isRefreshingConflicts;
  final Set<int> acknowledgingConflictIds;
  final OfflineSyncToast? toast;

  int get pendingCount => pendingRecords.length;
  int get rejectedCount => rejectedRecords.length;
  bool get isSyncing => status == OfflineSyncStatus.syncing;
  bool get hasPending => pendingRecords.isNotEmpty;
  bool get hasRejected => rejectedRecords.isNotEmpty;

  List<OfflineSyncConflict> get unacknowledgedConflicts =>
      conflicts.where((c) => !c.isAcknowledged).toList(growable: false);

  bool get hasUnacknowledgedConflicts =>
      conflicts.any((c) => !c.isAcknowledged);

  bool get shouldShowBanner =>
      hasPending ||
      isSyncing ||
      hasUnacknowledgedConflicts ||
      hasRejected ||
      (status == OfflineSyncStatus.error && canRetryFailed) ||
      requiresReAuth;

  int? get primaryItineraryId {
    if (pendingRecords.isNotEmpty) return pendingRecords.first.itineraryId;
    for (final conflict in unacknowledgedConflicts) {
      if (conflict.itineraryId != null) return conflict.itineraryId;
    }
    if (rejectedRecords.isNotEmpty) {
      return rejectedRecords.first.record.itineraryId;
    }
    if (lastSyncedSessions.isNotEmpty) {
      return lastSyncedSessions.values.first.itineraryId;
    }
    return null;
  }

  OfflineSyncState copyWith({
    OfflineSyncStatus? status,
    bool? isOnline,
    List<OfflineSyncRecord>? pendingRecords,
    List<RejectedOfflineRecord>? rejectedRecords,
    List<OfflineSyncConflict>? conflicts,
    Set<int>? knownSessionIds,
    int? storageBytes,
    int? uploadedCount,
    int? remainingCount,
    Duration? elapsed,
    OfflineSyncSummary? lastSummary,
    bool clearLastSummary = false,
    DateTime? lastSyncedAtUtc,
    Map<int, NavigationSession>? lastSyncedSessions,
    String? errorMessage,
    bool clearErrorMessage = false,
    bool? canRetryFailed,
    bool? requiresReAuth,
    bool? isBannerPostponed,
    bool? isRefreshingConflicts,
    Set<int>? acknowledgingConflictIds,
    OfflineSyncToast? toast,
    bool clearToast = false,
  }) => OfflineSyncState(
    status: status ?? this.status,
    isOnline: isOnline ?? this.isOnline,
    pendingRecords: pendingRecords ?? this.pendingRecords,
    rejectedRecords: rejectedRecords ?? this.rejectedRecords,
    conflicts: conflicts ?? this.conflicts,
    knownSessionIds: knownSessionIds ?? this.knownSessionIds,
    storageBytes: storageBytes ?? this.storageBytes,
    uploadedCount: uploadedCount ?? this.uploadedCount,
    remainingCount: remainingCount ?? this.remainingCount,
    elapsed: elapsed ?? this.elapsed,
    lastSummary: clearLastSummary ? null : (lastSummary ?? this.lastSummary),
    lastSyncedAtUtc: lastSyncedAtUtc ?? this.lastSyncedAtUtc,
    lastSyncedSessions: lastSyncedSessions ?? this.lastSyncedSessions,
    errorMessage: clearErrorMessage
        ? null
        : (errorMessage ?? this.errorMessage),
    canRetryFailed: canRetryFailed ?? this.canRetryFailed,
    requiresReAuth: requiresReAuth ?? this.requiresReAuth,
    isBannerPostponed: isBannerPostponed ?? this.isBannerPostponed,
    isRefreshingConflicts: isRefreshingConflicts ?? this.isRefreshingConflicts,
    acknowledgingConflictIds:
        acknowledgingConflictIds ?? this.acknowledgingConflictIds,
    toast: clearToast ? null : (toast ?? this.toast),
  );

  @override
  List<Object?> get props => [
    status,
    isOnline,
    pendingRecords,
    rejectedRecords,
    conflicts,
    knownSessionIds,
    storageBytes,
    uploadedCount,
    remainingCount,
    elapsed,
    lastSummary,
    lastSyncedAtUtc,
    lastSyncedSessions,
    errorMessage,
    canRetryFailed,
    requiresReAuth,
    isBannerPostponed,
    isRefreshingConflicts,
    acknowledgingConflictIds,
    toast,
  ];
}
