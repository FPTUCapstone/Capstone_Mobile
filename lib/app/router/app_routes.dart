abstract final class AppRoutes {
  static const splash = '/';
  static const home = traveler;
  static const login = '/auth/login';
  static const forgotPassword = '/auth/forgot-password';
  static const travelerRegistration = '/auth/register/traveler';
  static const verifyEmail = '/auth/verify-email';
  static const operatorRegistration = '/auth/register/operator';
  static const operatorEmailRecovery = '/auth/operator/verify-email';
  static const explore = '/explore';
  static const guestHome = '/guest/home';
  static const poiDetailPattern = '/explore/poi/:id';
  static const commercialServicesHub = '/traveler/services';
  static const commercialServiceDetailPattern =
      '/traveler/commercial-services/:serviceId';
  static const commercialBookingPattern =
      '/traveler/commercial-services/:poiId/book';
  static const commercialBookingRequests =
      '/traveler/commercial-services/requests';
  static const serviceRequestPattern = '$commercialBookingRequests/:bookingId';
  static String serviceRequest(int id) => '$commercialBookingRequests/$id';
  static const serviceChangesPattern = '$serviceRequestPattern/changes';
  static String serviceChanges(int id) => '${serviceRequest(id)}/changes';
  static const serviceRecordPattern =
      '$commercialBookingRequests/:bookingId/record';
  static String serviceRecord(int id) =>
      '$commercialBookingRequests/$id/record';
  static const stays = '/traveler/stays';
  static const stayDetailPattern = '$stays/:poiId';
  static const stayRequestsPath = '$stays/requests';
  static const stayInquiryPattern = '$stayRequestsPath/:inquiryId';
  static const tourSearch = '/explore/tours';
  static const tourDetailPattern = '/explore/tours/:tourId';
  static const bookTourPattern = '/explore/tours/:tourId/book';
  static const paymentPattern = '/payment/:bookingId';
  static const bookingRefundPattern = '/bookings/:bookingId/refund';
  static String payment(
    String bookingId, {
    String? bookingCode,
    int? amount,
    String? currency,
  }) {
    final params = <String, String>{};
    if (bookingCode != null) params['code'] = bookingCode;
    if (amount != null) params['amount'] = amount.toString();
    if (currency != null) params['currency'] = currency;
    return Uri(
      path: '/payment/$bookingId',
      queryParameters: params.isEmpty ? null : params,
    ).toString();
  }

  static const partialRefundProposalPattern =
      '/traveler/complaints/:complaintId/partial-refund-proposal';
  static const postTripComplaintPattern =
      '/traveler/bookings/:bookingId/complaint';
  static const myPostTripComplaints = '/traveler/complaints';
  static String postTripComplaint(int bookingId) =>
      '/traveler/bookings/$bookingId/complaint';
  static String partialRefundProposal(int complaintId) =>
      '/traveler/complaints/$complaintId/partial-refund-proposal';

  static String bookingRefund(String bookingId) =>
      '/bookings/$bookingId/refund';

  static const traveler = '/traveler';
  static const supportChat = '/traveler/support-chat';
  static const operatorSupportChat = '/operator/support-chat';
  static const tourRecommendations = '/traveler/tours/recommendations';
  static const travelerSettings = '/traveler/settings';
  static const inAppInbox = '/traveler/notifications';
  static const travelerProfile = '/traveler/profile';
  static const travelerPreferences = '/traveler/preferences';
  static const travelerFavoritePois = '/traveler/favorites';
  static const travelerChangePassword = '/traveler/change-password';
  static const createItinerary = '/traveler/itineraries/create';
  static const itineraryResult = '/traveler/itineraries/result';
  static const itineraryDetail = '/traveler/itineraries/:itineraryId';
  static const createTravelGroup = '/traveler/groups/create';
  static const joinTravelGroup = '/traveler/groups/join';
  static const travelerTravelGroups = '/traveler/groups';
  static const travelGroupDetails = '/traveler/groups/:groupId';
  static const inviteGroupMembers = '/traveler/groups/:groupId/invitation';
  static const travelGroupMembers = '/traveler/groups/:groupId/members';
  static const travelGroupChat = '/traveler/groups/:groupId/chat';
  static const travelerMessages = '/traveler/messages';
  static const operatorMessages = '/operator/messages';
  static const groupLocationSharing =
      '/traveler/groups/:groupId/location-sharing';
  static const activeTripLivePattern = '/traveler/trips/:itineraryId/live';
  static const offlinePackagePattern = '/traveler/trips/:itineraryId/offline';
  static const offlinePackages = '/traveler/offline-packages';
  static const offlineSync = '/traveler/offline-sync';
  static const offlineItineraryPattern =
      '/traveler/trips/:itineraryId/offline/view';
  static const offlineMapPattern = '/traveler/trips/:itineraryId/offline/map';
  static const tripHistory = '/traveler/trips';
  static const eTicketPattern = '/traveler/tickets/:ticketId';
  static const bookingETicketPattern = '/traveler/bookings/:bookingId/ticket';
  static const bookingInvoicePattern = '/traveler/bookings/:bookingId/invoice';
  static const travelerEmergencyPattern =
      '/traveler/bookings/:bookingId/emergency';
  static String travelerEmergency(int bookingId) =>
      '/traveler/bookings/$bookingId/emergency';
  static const tripReviewPattern = '/traveler/trips/:tripId/review';
  static const canonicalTripReviewPattern = '/traveler/reviews/:kind/:id';
  static const operator = '/operator';
  static const operatorInbox = '/operator/notifications';
  static const operatorSettlementHistory = '/operator/finance/settlements';
  static const operatorRefunds = '/operator/refunds';
  static const operatorPostTripComplaints = '/operator/post-trip-complaints';
  static const operatorApplication = '/operator/application';
  static const operatorContract = '/operator/contract';
  static const operatorProfileEdit = '/operator/profile/edit';
  static String operatorProfileEditPath({bool isDemo = false}) =>
      isDemo ? '$operatorProfileEdit?demo=true' : operatorProfileEdit;
  static const operatorApplicationResubmit = '/operator/application/resubmit';
  static const operatorCoupons = '/operator/coupons';
  static const createCoupon = '/operator/coupons/create';
  static const editCouponPattern = '/operator/coupons/:couponId/edit';
  static String editCoupon(int couponId) => '/operator/coupons/$couponId/edit';
  static const operatorPaymentSettings = '/operator/payment-settings';
  static const operatorChangePassword = '/operator/change-password';
  static const createTourPackage = '/operator/tours/create';
  static const operatorTours = '/operator/tours';
  static const operatorBooking = '/operator/bookings/:bookingId';
  static const operatorCheckIn = '/operator/check-in';
  static const operatorSafetyReviews = '/operator/weather-safety-reviews';
  static const operatorSafetyReview =
      '/operator/weather-safety-reviews/:reviewId';
  static const operatorEmergencyDecision =
      '/operator/tours/:tourId/schedules/:scheduleId/emergency';
  static String operatorSafetyReviewPath(int reviewId) =>
      '/operator/weather-safety-reviews/$reviewId';
  static String operatorEmergencyDecisionPath({
    required int tourId,
    required int scheduleId,
  }) => '/operator/tours/$tourId/schedules/$scheduleId/emergency';
  static String operatorCheckInPath({int? scheduleId, bool isDemo = false}) {
    final params = <String, String>{};
    if (scheduleId != null) params['scheduleId'] = scheduleId.toString();
    if (isDemo) params['demo'] = 'true';
    return Uri(
      path: operatorCheckIn,
      queryParameters: params.isEmpty ? null : params,
    ).toString();
  }

  static String operatorBookingPath(String bookingId, {bool isDemo = false}) =>
      '/operator/bookings/$bookingId${isDemo ? '?demo=true' : ''}';
  static const editTourPackage = '/operator/tours/:tourId/edit';
  static String editTourPackagePath(int tourId) =>
      '/operator/tours/$tourId/edit';

  static String itineraryDetailPath(int itineraryId) =>
      '/traveler/itineraries/$itineraryId';
  static String activeTripLive(int itineraryId) =>
      '/traveler/trips/$itineraryId/live';
  static String offlinePackage(int itineraryId) =>
      '/traveler/trips/$itineraryId/offline';
  static String offlineItinerary(int itineraryId) =>
      '/traveler/trips/$itineraryId/offline/view';

  /// [guidance] starts UC-13 offline guidance as soon as the map opens.
  static String offlineMap(int itineraryId, {bool guidance = false}) =>
      '/traveler/trips/$itineraryId/offline/map${guidance ? '?guidance=1' : ''}';

  /// UC-29: the e-ticket linked from Trip History (`actions.ticketId`).
  static String eTicket(int ticketId) => '/traveler/tickets/$ticketId';

  /// UC-29: the e-ticket of a booking, opened after a successful payment.
  static String bookingETicket(int bookingId) =>
      '/traveler/bookings/$bookingId/ticket';
  static String bookingInvoice(int bookingId) =>
      '/traveler/bookings/$bookingId/invoice';
  static String tripHistoryPath({bool isDemo = false}) =>
      isDemo ? '/traveler/trips?demo=true' : '/traveler/trips';
  static String tripReview(String tripId, {bool isDemo = false}) => isDemo
      ? '/traveler/trips/$tripId/review?demo=true'
      : '/traveler/trips/$tripId/review';
  static String canonicalTripReview(String kind, int id) =>
      '/traveler/reviews/$kind/$id';
  static String groupLocationSharingPath(int groupId) =>
      '/traveler/groups/$groupId/location-sharing';
  static String conversationLocationPath(String kind, int conversationId) =>
      '/traveler/messages/$kind/$conversationId/location';
  static const conversationLocationPattern =
      '/traveler/messages/:kind/:conversationId/location';
  static String travelGroupChatPath(int groupId) =>
      '/traveler/groups/$groupId/chat';

  /// [navigate] reopens live guidance once the POI loads (after a guest
  /// signed in from "Bắt đầu dẫn đường").
  static String poiDetail(int id, {int? itineraryId, bool navigate = false}) =>
      Uri(
        path: '/explore/poi/$id',
        queryParameters: itineraryId == null && !navigate
            ? null
            : {
                if (itineraryId != null) 'itineraryId': '$itineraryId',
                if (navigate) 'navigate': '1',
              },
      ).toString();

  /// Live guidance to one POI, outside any itinerary (Traveler only).
  static const poiNavigationPattern = '/traveler/pois/:id/navigate';
  static String poiNavigation(int id, {String? mode}) => Uri(
    path: '/traveler/pois/$id/navigate',
    queryParameters: mode == null ? null : {'mode': mode},
  ).toString();
  static String commercialBooking(
    int poiId, {
    int? itineraryId,
    int? serviceId,
  }) => Uri(
    path: '/traveler/commercial-services/$poiId/book',
    queryParameters: itineraryId == null && serviceId == null
        ? null
        : {
            if (itineraryId != null) 'itineraryId': '$itineraryId',
            if (serviceId != null) 'serviceId': '$serviceId',
          },
  ).toString();
  static String stayCatalog({int? itineraryId}) =>
      _withItinerary(stays, itineraryId);
  static String stayDetail(int poiId, {int? itineraryId}) =>
      _withItinerary('$stays/$poiId', itineraryId);
  static String stayRequests({int? itineraryId}) =>
      _withItinerary(stayRequestsPath, itineraryId);
  static String serviceRequests({int? itineraryId}) =>
      _withItinerary(commercialBookingRequests, itineraryId);
  static String commercialServiceDetail(int serviceId, {int? itineraryId}) =>
      _withItinerary('/traveler/commercial-services/$serviceId', itineraryId);
  static String stayInquiry(int inquiryId, {int? itineraryId}) =>
      _withItinerary('$stayRequestsPath/$inquiryId', itineraryId);
  static String serviceCatalog({String? tab, int? itineraryId}) => Uri(
    path: commercialServicesHub,
    queryParameters: tab == null && itineraryId == null
        ? null
        : {'tab': ?tab, if (itineraryId != null) 'itineraryId': '$itineraryId'},
  ).toString();

  static String planFromStay(int poiId) => Uri(
    path: createItinerary,
    queryParameters: {'stayPoiId': '$poiId'},
  ).toString();

  static String _withItinerary(String path, int? itineraryId) => Uri(
    path: path,
    queryParameters: itineraryId == null
        ? null
        : {'itineraryId': '$itineraryId'},
  ).toString();

  static String tourDetail(
    String tourId, {
    bool demo = false,
    String? heroTag,
  }) {
    final query = <String, String>{};
    if (demo) query['demo'] = 'true';
    if (heroTag != null && heroTag.isNotEmpty) query['heroTag'] = heroTag;
    if (query.isEmpty) return '/explore/tours/$tourId';
    return Uri(
      path: '/explore/tours/$tourId',
      queryParameters: query,
    ).toString();
  }

  static String bookTour(
    String tourId,
    String scheduleId, {
    int? adults,
    int? children,
    int? infants,
  }) {
    final parameters = <String, String>{'scheduleId': scheduleId};
    if (adults != null) parameters['adults'] = adults.toString();
    if (children != null) parameters['children'] = children.toString();
    if (infants != null) parameters['infants'] = infants.toString();
    return Uri(
      path: '/explore/tours/$tourId/book',
      queryParameters: parameters,
    ).toString();
  }

  /// Appends the `from` return target used by the sign-in, registration and
  /// email-verification routes. A missing or blank target leaves [path] as is.
  static String withReturnTarget(String path, String? returnTo) {
    if (returnTo == null || returnTo.trim().isEmpty) return path;
    return Uri(path: path, queryParameters: {'from': returnTo}).toString();
  }

  static const authPrefix = '/auth';
  static const travelerPrefix = '/traveler';
  static const operatorPrefix = '/operator';
}

abstract final class AppRouteNames {
  static const splash = 'splash';
  static const login = 'login';
  static const forgotPassword = 'forgot-password';
  static const travelerRegistration = 'traveler-registration';
  static const verifyEmail = 'verify-email';
  static const operatorRegistration = 'operator-registration';
  static const operatorEmailRecovery = 'operator-email-recovery';
  static const explore = 'explore';
  static const guestHome = 'guest-home';
  static const poiDetail = 'poi-detail';
  static const poiNavigation = 'poi-navigation';
  static const tourSearch = 'tour-search';
  static const tourDetail = 'tour-detail';
  static const bookTour = 'book-tour';
  static const payment = 'payment';
  static const bookingRefund = 'booking-refund';
  static const partialRefundProposal = 'partial-refund-proposal';
  static const postTripComplaint = 'post-trip-complaint';
  static const myPostTripComplaints = 'my-post-trip-complaints';
  static const traveler = 'traveler';
  static const tourRecommendations = 'tour-recommendations';
  static const travelerSettings = 'traveler-settings';
  static const inAppInbox = 'in-app-inbox';
  static const travelerProfile = 'traveler-profile';
  static const travelerPreferences = 'traveler-preferences';
  static const travelerFavoritePois = 'traveler-favorite-pois';
  static const travelerChangePassword = 'traveler-change-password';
  static const createItinerary = 'create-itinerary';
  static const itineraryResult = 'itinerary-result';
  static const itineraryDetail = 'itinerary-detail';
  static const createTravelGroup = 'create-travel-group';
  static const joinTravelGroup = 'join-travel-group';
  static const travelGroupDetails = 'travel-group-details';
  static const inviteGroupMembers = 'invite-group-members';
  static const travelGroupMembers = 'travel-group-members';
  static const travelGroupChat = 'travel-group-chat';
  static const travelerMessages = 'traveler-messages';
  static const operatorMessages = 'operator-messages';
  static const groupLocationSharing = 'group-location-sharing';
  static const conversationLocation = 'conversation-location';
  static const activeTripLive = 'active-trip-live';
  static const offlinePackage = 'offline-package';
  static const offlinePackages = 'offline-packages';
  static const offlineSync = 'offline-sync';
  static const offlineItinerary = 'offline-itinerary';
  static const offlineMap = 'offline-map';
  static const tripHistory = 'trip-history';
  static const eTicket = 'e-ticket';
  static const bookingETicket = 'booking-e-ticket';
  static const bookingInvoice = 'booking-invoice';
  static const travelerEmergency = 'traveler-emergency';
  static const tripReview = 'trip-review';
  static const operator = 'operator';
  static const operatorInbox = 'operator-inbox';
  static const operatorApplication = 'operator-application';
  static const operatorContract = 'operator-contract';
  static const operatorProfileEdit = 'operator-profile-edit';
  static const operatorApplicationResubmit = 'operator-application-resubmit';
  static const operatorCoupons = 'operator-coupons';
  static const createCoupon = 'create-coupon';
  static const editCoupon = 'edit-coupon';
  static const operatorChangePassword = 'operator-change-password';
  static const createTourPackage = 'create-tour-package';
  static const operatorTours = 'operator-tours';
  static const operatorBooking = 'operator-booking';
  static const operatorCheckIn = 'operator-check-in';
  static const operatorSafetyReviews = 'operator-safety-reviews';
  static const operatorSafetyReview = 'operator-safety-review';
  static const operatorEmergencyDecision = 'operator-emergency-decision';
  static const editTourPackage = 'edit-tour-package';
  static const operatorPaymentSettings = 'operator-payment-settings';
}
