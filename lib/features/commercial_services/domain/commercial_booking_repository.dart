typedef CommercialOption = ({
  int id,
  String name,
  String category,
  num priceAmount,
  String priceUnit,
  num? refundableDepositAmount,
  String? fulfilmentLocationLabel,
  String? pickupOrArrivalInstructions,
  String? cancellationPolicySummary,
});
typedef CommercialSlot = ({DateTime startsAt, int remainingQuantity});
typedef CommercialBookingRequest = ({
  int serviceId,
  DateTime startsAt,
  DateTime? endsAt,
  int quantity,
  String contactName,
  String contactPhone,
  String contactEmail,
  String specialRequest,
  int? itineraryId,
});
typedef CommercialBookingReceipt = ({
  String requestCode,
  String status,
  num estimatedAmount,
});
typedef TravelerServiceRequest = ({
  int id,
  String requestCode,
  String serviceName,
  String serviceCategory,
  String status,
  DateTime startsAt,
  DateTime? endsAt,
  int quantity,
  num estimatedAmount,
  String? rejectionReason,
  DateTime? responseDeadlineUtc,
});
typedef CommercialServiceCatalogItem = ({
  int id,
  String category,
  String name,
  String providerName,
  num priceAmount,
  String priceUnit,
  num? refundableDepositAmount,
  String? fulfilmentLocationLabel,
  int? poiId,
  String? coverImageUrl,
});
typedef CommercialServiceCatalogPage = ({
  List<CommercialServiceCatalogItem> items,
  int totalPages,
});
typedef CommercialServiceDetail = ({
  int id,
  int providerId,
  String category,
  String name,
  String providerName,
  String? providerContactEmail,
  String? providerContactPhone,
  String? description,
  num priceAmount,
  String currencyCode,
  String priceUnit,
  bool priceIncludesTax,
  num? refundableDepositAmount,
  int? capacity,
  Map<String, Object?> attributes,
  String? coverImageUrl,
  int? poiId,
  String? fulfilmentLocationLabel,
  String? pickupOrArrivalInstructions,
  String? cancellationPolicySummary,
  DateTime? lastUpdatedAtUtc,
});

abstract interface class CommercialBookingRepository {
  Future<CommercialServiceCatalogPage> explore({
    required String category,
    String? search,
    int page = 1,
  });
  Future<CommercialServiceDetail> detail(int serviceId);
  Future<List<CommercialOption>> options(int poiId);
  Future<List<CommercialSlot>> availability(int serviceId);
  Future<CommercialBookingReceipt> submit(
    CommercialBookingRequest request,
    String key,
  );
  Future<List<TravelerServiceRequest>> requests({
    int? beforeId,
    int? itineraryId,
  });
  Future<void> cancel(int id);
}
