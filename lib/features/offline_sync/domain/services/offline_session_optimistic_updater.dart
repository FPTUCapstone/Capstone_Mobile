import 'package:trip_mate_mobile/features/offline_sync/domain/entities/offline_sync_models.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_session.dart';

/// Applies a queued offline trip-state event optimistically onto the local
/// [NavigationSession] so the Traveler can continue navigating seamlessly
/// while disconnected. The server remains authoritative upon sync (BR-165).
abstract final class OfflineSessionOptimisticUpdater {
  static NavigationSession apply(
    NavigationSession session,
    OfflineSyncRecord record,
  ) {
    if (session.isCompleted) return session;
    return switch (record.type) {
      OfflineSyncRecordType.gpsPoint ||
      OfflineSyncRecordType.note ||
      OfflineSyncRecordType.photo => session,
      OfflineSyncRecordType.itemReached => _applyReach(session, record),
      OfflineSyncRecordType.itemSkipped => _applySkip(session, record),
      OfflineSyncRecordType.departed => _rebuild(
        session,
        state: NavigationSessionState.navigating,
        clearExploring: true,
      ),
      OfflineSyncRecordType.finished => _rebuild(
        session,
        state: NavigationSessionState.completed,
        completionReason: session.hasPendingItems
            ? NavigationCompletionReason.travelerStopped
            : NavigationCompletionReason.routeFinished,
        endedAt: record.capturedAtUtc,
        clearExploring: true,
      ),
    };
  }

  static NavigationSession _applyReach(
    NavigationSession session,
    OfflineSyncRecord record,
  ) {
    final item = session.itemById(record.itemId);
    if (item == null || item.isReached) return session;
    return _rebuild(
      session,
      state: NavigationSessionState.exploring,
      exploringItemId: item.itemId,
      items: [
        for (final entry in session.items)
          entry.itemId == item.itemId
              ? entry.copyWith(
                  status: NavigationItemStatus.reached,
                  reachedAt: record.capturedAtUtc,
                )
              : entry,
      ],
    );
  }

  static NavigationSession _applySkip(
    NavigationSession session,
    OfflineSyncRecord record,
  ) {
    final item = session.itemById(record.itemId);
    if (item == null ||
        item.isReached ||
        item.status == NavigationItemStatus.skipped) {
      return session;
    }
    return _rebuild(
      session,
      items: [
        for (final entry in session.items)
          entry.itemId == item.itemId
              ? entry.copyWith(
                  status: NavigationItemStatus.skipped,
                  skippedAt: record.capturedAtUtc,
                )
              : entry,
      ],
    );
  }

  static NavigationSession _rebuild(
    NavigationSession session, {
    NavigationSessionState? state,
    NavigationCompletionReason? completionReason,
    DateTime? endedAt,
    int? exploringItemId,
    bool clearExploring = false,
    List<NavigationSessionItem>? items,
  }) {
    final nextItems = items ?? session.items;
    final nextState = state ?? session.state;
    final pending =
        nextItems
            .where((item) => item.status == NavigationItemStatus.pending)
            .toList()
          ..sort((a, b) => a.sequenceNo.compareTo(b.sequenceNo));
    final isTerminal =
        nextState == NavigationSessionState.completed ||
        nextState == NavigationSessionState.interrupted;
    return NavigationSession(
      sessionId: session.sessionId,
      itineraryId: session.itineraryId,
      itineraryVersion: session.itineraryVersion,
      state: nextState,
      completionReason: completionReason ?? session.completionReason,
      startedAt: session.startedAt,
      expiresAt: session.expiresAt,
      endedAt: endedAt ?? session.endedAt,
      exploringItemId: clearExploring
          ? null
          : (exploringItemId ?? session.exploringItemId),
      nextItemId: isTerminal || pending.isEmpty ? null : pending.first.itemId,
      items: nextItems,
      transportMode: session.transportMode,
      bookingId: session.bookingId,
    );
  }
}
