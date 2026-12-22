/// TM-253 service terms (Backend spec TM-253-service-terms-and-deadlines-spec.md).
/// They mirror server rules so the app can explain them before sending; the
/// server stays authoritative and refuses anything else.
library;

/// A request must start at least this long after it is sent.
const minimumRequestLead = Duration(hours: 1);

/// The provider answers at the latest this long before the start.
const responseLeadBeforeStart = Duration(minutes: 30);

const _responseWindow = Duration(hours: 24);

/// Which platform cancellation table applies to a booking.
enum ServiceCancellationRule {
  /// Prepaid: 100 % from 48 h before the start, 50 % from 24 h, then nothing.
  tiered('Tiered48h24h'),

  /// Pay at the venue: nothing is paid online, so cancelling before the start is free.
  free('FreeBeforeStart');

  const ServiceCancellationRule(this.code);

  final String code;

  static ServiceCancellationRule? fromCode(Object? code) {
    for (final rule in values) {
      if (rule.code == code) return rule;
    }
    return null;
  }
}

/// min(sent + 24 h, start − 30 min): the deadline a request sent now would get.
DateTime responseDeadlineFor(DateTime startsAt, {DateTime? now}) {
  final sent = (now ?? DateTime.now()).toUtc();
  final dayLater = sent.add(_responseWindow);
  final beforeStart = startsAt.toUtc().subtract(responseLeadBeforeStart);
  return dayLater.isBefore(beforeStart) ? dayLater : beforeStart;
}

bool isRequestableStart(DateTime startsAt, {DateTime? now}) =>
    startsAt.toUtc().difference((now ?? DateTime.now()).toUtc()) >=
    minimumRequestLead;

ServiceCancellationRule cancellationRuleFor({required bool prepaid}) =>
    prepaid ? ServiceCancellationRule.tiered : ServiceCancellationRule.free;

List<String> cancellationRuleLines(
  ServiceCancellationRule rule,
) => switch (rule) {
  ServiceCancellationRule.tiered => const [
    'Hủy từ 48 giờ trở lên trước giờ bắt đầu: hoàn 100% số tiền đã thanh toán.',
    'Hủy từ 24 đến dưới 48 giờ trước giờ bắt đầu: hoàn 50%.',
    'Hủy dưới 24 giờ trước giờ bắt đầu: không hoàn tiền.',
    'Đối tác hủy: hoàn 100%. Không hủy được khi đã bắt đầu sử dụng hoặc đang có tranh chấp.',
  ],
  ServiceCancellationRule.free => const [
    'Hủy miễn phí trước giờ bắt đầu, vì bạn chưa thanh toán trực tuyến.',
    'Nếu không đến, đối tác ghi nhận khách không đến; bạn có thể phản đối qua TripMate.',
  ],
};
