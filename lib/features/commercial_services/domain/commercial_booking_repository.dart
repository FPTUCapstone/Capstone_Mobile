import 'package:trip_mate_mobile/features/commercial_services/domain/service_followup.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_terms.dart';

typedef CommercialOption = ({
  Map<String, Object?> attributes,
  int id,
  String name,
  String category,
  num priceAmount,
  String priceUnit,
  num? refundableDepositAmount,
  String? fulfilmentLocationLabel,
  String? pickupOrArrivalInstructions,
  String? cancellationPolicySummary,
  bool prepaid,
  bool contactOnly,
});
typedef CommercialSlot = ({DateTime startsAt, int remainingQuantity});
typedef CommercialBookingRequest = ({
  String? expectedTerms,

  /// TM-253 (D3): the unit price and unit the traveler saw; the server
  /// refuses the request if the provider changed them in the meantime.
  num? expectedPriceAmount,
  String? expectedPriceUnit,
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
  int id,
  String requestCode,
  String status,
  num estimatedAmount,
});
typedef BookingSlip = ({
  String? provider,
  String? phone,
  String? email,
  String? location,
  String? address,
  String? instructions,
  String? policy,
  String? contact,
  String? note,
  int? guests,
  num security,
  num? actualAmount,
  ({num perHour, int graceMinutes, num? cap})? lateFee,

  /// TM-253 (D3): when the booking's terms were frozen; null for a booking
  /// made before that release, whose slip shows the provider's current details.
  DateTime? termsSavedAt,
  ServiceCancellationRule cancellationRule,
});

typedef TravelerServiceRequest = ({
  BookingSlip? slip,
  ServiceFollowupData? followup,
  bool hasServiceUse,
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
  num amountDueOnline,
  num amountPaid,
  DateTime? paymentDeadline,
  String refundStatus,
  num refundAmount,
  String? refundReference,
  bool canCancel,
  num cancelRefundAmount,
  String? cancelledBy,
  String? cancellationReason,
});

/// Where the traveler pays an accepted prepaid request (TM-231 C1/C2).
/// [isMock] is the local backend's fake gateway, which has no page to open.
typedef ServiceCheckout = ({Uri url, bool isMock});

/// What the backend knows about a payment after asking payOS (TM-231 C15).
enum ServicePaymentOutcome { paid, unpaid, refundPending }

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

  /// The whole amount is paid online once the provider accepts (TM-231).
  bool prepaid,

  /// Online payment is needed but the provider cannot receive it yet.
  bool contactOnly,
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

  /// Cancels a request and returns the amount the provider owes back.
  Future<num> cancel(int id, {required num expectedRefund});
  Future<TravelerServiceRequest> requestById(int id);

  Future<ServiceCheckout> createPayment(int id);
  Future<ServicePaymentOutcome> syncPayment(int id);
  Future<ServicePaymentOutcome> completeMockPayment(int id);
}
