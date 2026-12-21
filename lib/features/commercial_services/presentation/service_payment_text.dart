/// Wording shared by the screens that tell a traveler how a service is paid
/// (TM-231). The refund tiers are the backend's (48 and 24 hours of notice).
const prepaidNotice =
    'Nhà cung cấp trả lời trước giờ bắt đầu ít nhất 30 phút. Sau khi được xác nhận, bạn thanh toán trực tuyến toàn bộ số tiền qua payOS trước hạn để giữ chỗ.';

const serviceRefundPolicyNotice =
    'Hủy sau khi thanh toán: trước giờ bắt đầu từ 48 giờ hoàn 100%, từ 24 đến dưới 48 giờ hoàn 50%, dưới 24 giờ không hoàn. Nhà cung cấp hủy thì hoàn 100%.';

const contactOnlyNotice =
    'Dịch vụ này cần thanh toán trực tuyến nhưng nhà cung cấp chưa sẵn sàng nhận thanh toán trên TripMate. Vui lòng liên hệ trực tiếp nhà cung cấp.';

/// `1.200.000 ₫`; the API sends whole VND amounts as decimals (`1200000.00`).
String formatServiceVnd(num amount) {
  final digits = amount.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '$buffer ₫';
}
