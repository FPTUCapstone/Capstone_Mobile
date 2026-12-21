/// The four values reviewed before booking. The API compares the same
/// per-vehicle snapshot even when the traveler rents several vehicles.
final class VehicleBookingTerms {
  VehicleBookingTerms(num? deposit, Map<String, Object?> attributes)
    : security = deposit ?? 0,
      perHour = _amount(attributes['lateFeePerHour']),
      graceMinutes = _amount(attributes['lateGraceMinutes']),
      cap = _amount(attributes['lateFeeCap']);

  final num security, perHour, graceMinutes, cap;
  static const keys = {'lateFeePerHour', 'lateGraceMinutes', 'lateFeeCap'};

  static num _amount(Object? value) => value is num ? value : 0;
  String get code => [security, perHour, graceMinutes, cap]
      .map((n) => n == n.truncate() ? n.truncate().toString() : n.toString())
      .join('-');
}
