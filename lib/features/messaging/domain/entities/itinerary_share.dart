/// Only an entire normal text message with this marker is a snapshot link.
String? itineraryShareId(String content) {
  final match = RegExp(
    r'^tripmate:itinerary-share:([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})$',
  ).firstMatch(content);
  return match != null && match.end == content.length ? match.group(1) : null;
}

final class ItineraryShareReceipt {
  const ItineraryShareReceipt({required this.shareId, required this.messageId});
  final String shareId;
  final int messageId;
}

final class ItineraryShareSnapshot {
  ItineraryShareSnapshot({
    required this.shareId,
    required this.title,
    required this.sharedAtUtc,
    required this.itineraryVersion,
    required List<ItineraryShareItem> items,
  }) : items = List.unmodifiable(items);
  final String shareId, title;
  final DateTime sharedAtUtc;
  final int itineraryVersion;
  final List<ItineraryShareItem> items;
}

final class ItineraryShareItem {
  const ItineraryShareItem({
    required this.sequenceNo,
    required this.name,
    required this.arrivalUtc,
    required this.departureUtc,
    required this.stayDurationMinutes,
    this.latitude,
    this.longitude,
    this.address,
  });
  final int sequenceNo, stayDurationMinutes;
  final String name;
  final DateTime? arrivalUtc, departureUtc;
  final double? latitude, longitude;
  final String? address;
}
