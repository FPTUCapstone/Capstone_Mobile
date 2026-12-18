import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';

void main() {
  final leaves = DateTime.utc(2026, 12, 20, 1);

  test('BUG-02: minutes on a leg on top of the drive', () {
    expect(
      legBufferMinutes(leaves, leaves.add(const Duration(minutes: 37)), 22),
      15,
    );
    expect(
      legBufferMinutes(leaves, leaves.add(const Duration(minutes: 22)), 22),
      0,
    );
    expect(
      legBufferMinutes(leaves, leaves.add(const Duration(minutes: 5)), 22),
      0,
    );
    expect(legBufferMinutes(null, leaves, 22), 0);
    expect(legBufferMinutes(leaves, null, 22), 0);
  });

  test('BUG-02: names a wait only when it is longer than the usual buffer', () {
    expect(legBufferLabel(0), isNull);
    expect(legBufferLabel(15), '15 phút dự phòng');
    expect(legBufferLabel(80), '1 giờ 20 phút dự phòng và chờ');
  });

  test('BUG-20: counts places to visit, and names the rests apart', () {
    expect(stopCountLabel(visits: 3, rests: 0), '3 điểm tham quan');
    expect(
      stopCountLabel(visits: 3, rests: 1),
      '3 điểm tham quan · 1 chặng nghỉ',
    );
  });

  test('BUG-22: cost on a trip card', () {
    expect(formatTripCost(350000), 'Dự kiến 350.000 VNĐ');
    expect(formatTripCost(0), 'Miễn phí');
    expect(formatTripCost(null), isNull);
  });
}
