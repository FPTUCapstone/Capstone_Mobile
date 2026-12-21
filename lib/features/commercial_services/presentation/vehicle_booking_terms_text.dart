import 'package:trip_mate_mobile/features/commercial_services/domain/vehicle_booking_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_payment_text.dart';

String? vehicleLateNotice(VehicleBookingTerms terms) {
  if (terms.perHour <= 0) return null;
  final limit = terms.cap > 0
      ? ', tối đa ${formatServiceVnd(terms.cap)} mỗi xe'
      : '';
  return 'Trả trễ được miễn ${terms.graceMinutes} phút. Sau đó tính ${formatServiceVnd(terms.perHour)} cho mỗi giờ bắt đầu trên mỗi xe$limit.';
}
