/// Walking-street zones where motorbikes and cars are restricted at set hours.
///
/// The hours come from local guides (no official notice found, research note
/// of 21/12/2026); they change with the season and holidays, so the wording
/// always says "thường" (usually). Keep in sync with the web copy
/// (`src/features/public/pois/utils/pedestrianZones.ts`).
final class PedestrianZone {
  const PedestrianZone({
    required this.id,
    required this.name,
    required this.polygon,
    required this.restrictedMinutes,
  });

  final String id;
  final String name;

  /// Closed ring of (latitude, longitude) points.
  final List<(double, double)> polygon;

  /// Restricted periods in minutes after midnight, Vietnam time; end exclusive.
  final List<(int, int)> restrictedMinutes;

  /// Vietnam has no daylight saving time: UTC+7 all year.
  bool isRestrictedAt(DateTime at) {
    final vietnam = at.toUtc().add(const Duration(hours: 7));
    final minutes = vietnam.hour * 60 + vietnam.minute;
    return restrictedMinutes.any(
      (period) => minutes >= period.$1 && minutes < period.$2,
    );
  }

  String get notice {
    final periods = restrictedMinutes
        .map((period) => '${_clock(period.$1)}–${_clock(period.$2)}')
        .join(' và ');
    return '$name hạn chế xe máy và ô tô theo khung giờ, thường $periods. '
        'Nên gửi xe bên ngoài rồi đi bộ vào.';
  }

  static String _clock(int minutes) =>
      '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
}

const pedestrianZones = [
  PedestrianZone(
    id: 'hoi-an-old-town',
    name: 'Phố cổ Hội An',
    // Core between Phan Châu Trinh, Hoàng Văn Thụ, the Bạch Đằng riverside
    // and the Japanese Bridge (Chùa Cầu).
    polygon: [
      (15.8805, 108.3245),
      (15.8805, 108.3345),
      (15.8758, 108.3345),
      (15.8752, 108.3245),
      (15.8805, 108.3245),
    ],
    restrictedMinutes: [(9 * 60, 11 * 60), (15 * 60, 21 * 60 + 30)],
  ),
];

PedestrianZone? findPedestrianZone(double latitude, double longitude) {
  if (!latitude.isFinite || !longitude.isFinite) return null;
  for (final zone in pedestrianZones) {
    if (_inside(latitude, longitude, zone.polygon)) return zone;
  }
  return null;
}

bool _inside(double lat, double lng, List<(double, double)> polygon) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final (yi, xi) = polygon[i];
    final (yj, xj) = polygon[j];
    if ((yi > lat) != (yj > lat) &&
        lng < (xj - xi) * (lat - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}
