import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/domain/services/pedestrian_zones.dart';

/// A UTC instant for the given Vietnam (UTC+7) wall-clock time on 21/12/2026.
DateTime vietnamTime(int hour, [int minute = 0]) =>
    DateTime.utc(2026, 12, 21, hour - 7, minute);

void main() {
  group('findPedestrianZone', () {
    // Production coordinates (20/12/2026).
    const oldTown = {
      'Phố cổ Hội An (355)': (15.8774, 108.3282),
      'Chùa Cầu (356)': (15.877, 108.3277),
      'Hội quán Phúc Kiến (357)': (15.8788, 108.3283),
      'Nhà cổ Tấn Ký (358)': (15.8775, 108.3278),
    };
    const outside = {
      'Làng gốm Thanh Hà (360)': (15.886, 108.31),
      'Rừng dừa Bảy Mẫu (359)': (15.8653, 108.3585),
      'Cầu Rồng (13)': (16.061104, 108.227693),
    };

    for (final entry in oldTown.entries) {
      test('finds the Hội An old-town core for ${entry.key}', () {
        final (lat, lng) = entry.value;
        expect(findPedestrianZone(lat, lng)?.name, 'Phố cổ Hội An');
      });
    }
    for (final entry in outside.entries) {
      test('finds no zone for ${entry.key}', () {
        final (lat, lng) = entry.value;
        expect(findPedestrianZone(lat, lng), isNull);
      });
    }
  });

  group('PedestrianZone.isRestrictedAt (9:00–11:00, 15:00–21:30)', () {
    final zone = findPedestrianZone(15.877, 108.3277)!;

    test('is restricted inside the periods', () {
      for (final (h, m) in [(9, 0), (10, 59), (15, 0), (21, 29)]) {
        expect(zone.isRestrictedAt(vietnamTime(h, m)), isTrue, reason: '$h:$m');
      }
    });

    test('is open to vehicles outside them', () {
      for (final (h, m) in [(8, 59), (11, 0), (14, 59), (21, 30), (23, 0)]) {
        expect(
          zone.isRestrictedAt(vietnamTime(h, m)),
          isFalse,
          reason: '$h:$m',
        );
      }
    });
  });

  test('notice names the usual hours and suggests parking outside', () {
    final zone = findPedestrianZone(15.877, 108.3277)!;

    expect(
      zone.notice,
      'Phố cổ Hội An hạn chế xe máy và ô tô theo khung giờ, thường '
      '9:00–11:00 và 15:00–21:30. Nên gửi xe bên ngoài rồi đi bộ vào.',
    );
  });
}
