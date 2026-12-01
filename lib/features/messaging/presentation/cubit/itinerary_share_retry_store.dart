import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:uuid/uuid.dart';

/// Session memory shared by all Messenger routes. Never persisted to disk.
final class ItineraryShareRetryStore {
  int? _userId;
  int _generation = 0;
  final _pending =
      <
        (int, ChatThreadRef, int),
        ({String requestId, ItinerarySummary item})
      >{};

  int bindUser(int userId) {
    if (_userId != userId) {
      clear();
      _userId = userId;
    }
    return _generation;
  }

  bool isCurrent(int userId, int generation) =>
      _userId == userId && _generation == generation;

  List<ItinerarySummary> pendingFor(int userId, ChatThreadRef conversation) => [
    for (final entry in _pending.entries)
      if (entry.key.$1 == userId && entry.key.$2 == conversation)
        entry.value.item,
  ];

  String begin(int userId, ChatThreadRef conversation, ItinerarySummary item) {
    if (_userId != userId) throw StateError('Inactive sharing session.');
    return _pending.putIfAbsent((
      userId,
      conversation,
      item.itineraryId,
    ), () => (requestId: const Uuid().v4(), item: item)).requestId;
  }

  void complete(
    int userId,
    ChatThreadRef conversation,
    int itineraryId,
    String requestId,
  ) {
    final key = (userId, conversation, itineraryId);
    if (_pending[key]?.requestId == requestId) _pending.remove(key);
  }

  void clear() {
    _generation++;
    _pending.clear();
    _userId = null;
  }
}
