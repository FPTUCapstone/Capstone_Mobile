import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';

abstract interface class ItineraryShareRepository {
  /// The server snapshots the itinerary and creates the marker text message.
  Future<ItineraryShareReceipt> share({
    required int itineraryId,
    required ChatThreadRef conversation,
    required String clientRequestId,
  });
  Future<ItineraryShareSnapshot> snapshot(String shareId);
}
