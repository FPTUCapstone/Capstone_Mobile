enum TripType {
  tour,
  commercialService,
  itinerary;

  String get label => switch (this) {
    TripType.tour => 'Tour',
    TripType.commercialService => 'Dịch vụ thương mại',
    TripType.itinerary => 'Lịch trình',
  };
}

enum TripStatus {
  upcoming,
  completed,
  cancelled;

  String get label => switch (this) {
    TripStatus.upcoming => 'Sắp tới',
    TripStatus.completed => 'Đã hoàn tất',
    TripStatus.cancelled => 'Đã hủy',
  };
}
