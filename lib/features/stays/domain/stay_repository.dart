abstract interface class StayRepository {
  Future<List<StayFacility>> catalog({String? query, int? beforeId});
  Future<StayFacility> facility(int poiId);
  Future<List<StayFacility>> suggestions(int itineraryId);
  Future<List<StayInquiry>> inquiries({int? itineraryId, int? beforeId});
  Future<StayInquiry> inquiry(int id);
  Future<StayInquiry> submit(StayInquiryDraft draft, String key);

  /// Turns the offer into a booking; repeating it returns the same booking.
  Future<void> acceptOffer(int offerId, {String? terms});
}

final class StayFacility {
  const StayFacility({
    required this.poiId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.acceptingRequests,
    this.address,
    this.description,
    this.imageUrl,
  });

  final int poiId;
  final String name;
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? description;
  final bool acceptingRequests;
  final String? imageUrl;

  ({double latitude, double longitude})? get startPoint {
    final lat = latitude;
    final lon = longitude;
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180 ||
        (lat == 0 && lon == 0)) {
      return null;
    }
    return (latitude: lat, longitude: lon);
  }

  StayFacility stopAcceptingRequests() => StayFacility(
    poiId: poiId,
    name: name,
    address: address,
    latitude: latitude,
    longitude: longitude,
    description: description,
    acceptingRequests: false,
    imageUrl: imageUrl,
  );
}

/// The provider stopped accepting new inquiries after the facility was loaded.
final class StayFacilityClosed implements Exception {
  const StayFacilityClosed();
}

enum StayInquiryStatus { sent, replied, declined }

final class StayInquiry {
  const StayInquiry({
    required this.id,
    required this.poiId,
    required this.facilityName,
    required this.arrival,
    required this.departure,
    required this.guests,
    required this.status,
    this.itineraryId,
    this.contactName,
    this.contact,
    this.note,
    this.reply,
    this.offer,
    this.facilityAddress,
    this.facilityLatitude,
    this.facilityLongitude,
  });

  final int id;
  final int poiId;
  final String facilityName;
  final int? itineraryId;
  final DateTime arrival;
  final DateTime departure;
  final int guests;
  final StayInquiryStatus status;
  final String? contactName;
  final String? contact;
  final String? note;
  final String? reply;
  final StayOffer? offer;
  final String? facilityAddress;
  final double? facilityLatitude;
  final double? facilityLongitude;
}

enum StayOfferStatus { open, accepted, expired, withdrawn }

/// The provider's latest priced answer to an inquiry (TM-231 SB-12).
typedef StayReturnTerms = ({
  String code,
  num securityPerRoom,
  num perHour,
  int graceMinutes,
  num? cap,
});

final class StayOffer {
  const StayOffer({
    required this.id,
    required this.serviceName,
    required this.quantity,
    required this.totalPrice,
    required this.amountDueOnline,
    required this.status,
    required this.expiresAt,
    this.bookingId,
    this.terms,
    this.note,
    this.fulfilmentLocationLabel,
    this.pickupOrArrivalInstructions,
  });

  final int id;
  final String serviceName;
  final int quantity;
  final num totalPrice;

  /// Paid online after accepting; 0 when the stay is paid at the facility.
  final num amountDueOnline;
  final StayOfferStatus status;
  final DateTime expiresAt;
  final int? bookingId;
  final StayReturnTerms? terms;
  final String? note;
  final String? fulfilmentLocationLabel;
  final String? pickupOrArrivalInstructions;
}

final class StayInquiryDraft {
  const StayInquiryDraft({
    required this.poiId,
    required this.arrival,
    required this.departure,
    required this.guests,
    required this.contactName,
    required this.contact,
    this.itineraryId,
    this.note,
  });

  final int poiId;
  final int? itineraryId;
  final DateTime arrival;
  final DateTime departure;
  final int guests;
  final String contactName;
  final String contact;
  final String? note;
}
