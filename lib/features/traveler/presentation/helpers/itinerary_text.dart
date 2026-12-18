import 'dart:convert';

import 'package:trip_mate_mobile/core/utils/trip_time_format.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';

const _cp1252Reverse = <int, int>{
  0x20AC: 0x80,
  0x201A: 0x82,
  0x0192: 0x83,
  0x201E: 0x84,
  0x2026: 0x85,
  0x2020: 0x86,
  0x2021: 0x87,
  0x02C6: 0x88,
  0x2030: 0x89,
  0x0160: 0x8A,
  0x2039: 0x8B,
  0x0152: 0x8C,
  0x017D: 0x8E,
  0x2018: 0x91,
  0x2019: 0x92,
  0x201C: 0x93,
  0x201D: 0x94,
  0x2022: 0x95,
  0x2013: 0x96,
  0x2014: 0x97,
  0x02DC: 0x98,
  0x2122: 0x99,
  0x0161: 0x9A,
  0x203A: 0x9B,
  0x0153: 0x9C,
  0x017E: 0x9E,
  0x0178: 0x9F,
};

final _mojibakeHintPattern = RegExp(r'(?:Ã|Ä|Æ|á»|áº|Â[^\s])');

/// Repairs legacy double-encoded UTF-8 text (stored as Latin-1 / Windows-1252)
/// into proper Vietnamese Unicode without altering already-valid text.
String repairVietnameseMojibake(String text) {
  if (!_mojibakeHintPattern.hasMatch(text)) return text;
  final bytes = <int>[];
  for (final code in text.runes) {
    if (code <= 0xFF) {
      bytes.add(code);
    } else if (_cp1252Reverse[code] case final mapped?) {
      bytes.add(mapped);
    } else {
      return text;
    }
  }
  try {
    return utf8.decode(bytes, allowMalformed: false);
  } on FormatException {
    return text;
  }
}

/// Vietnamese wording for itinerary titles, legs, and feasibility (Review 2).

final _genericGeneratedTitlePattern = RegExp(
  r'^Generated itinerary(?:\s*-\s*.+)?$',
  caseSensitive: false,
);

/// Replaces raw backend boilerplate (`Generated itinerary - 25 Nov 2026`) with
/// a scannable stop-based title while keeping custom titles verbatim.
String formatTripDisplayTitle({
  String? title,
  List<String> previewStopNames = const [],
  DateTime? validFrom,
  String fallback = 'Lịch trình chưa đặt tên',
}) {
  final trimmed = title == null ? null : repairVietnameseMojibake(title).trim();
  final isGeneric =
      trimmed != null && _genericGeneratedTitlePattern.hasMatch(trimmed);
  if (trimmed != null && trimmed.isNotEmpty && !isGeneric) {
    return trimmed;
  }

  final stops = previewStopNames
      .map((name) => repairVietnameseMojibake(name).trim())
      .where((name) => name.isNotEmpty)
      .take(3)
      .toList(growable: false);
  if (stops.length >= 2) {
    return '${stops[0]} – ${stops[1]}';
  }
  if (stops.length == 1) {
    return 'Hành trình ${stops[0]}';
  }

  if (validFrom != null) {
    final vn = tripLocalTime(validFrom);
    final dd = vn.day.toString().padLeft(2, '0');
    final mm = vn.month.toString().padLeft(2, '0');
    return 'Lịch trình $dd/$mm';
  }

  return fallback;
}

/// Formats `Stop A → Stop B → Stop C → +2 điểm`, or null if no stop names exist.
String? formatRoutePreview(List<String> previewStopNames, int stopCount) {
  final stops = previewStopNames
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .take(3)
      .toList(growable: false);
  if (stops.isEmpty) return null;
  final remaining = stopCount > stops.length
      ? ' → +${stopCount - stops.length} điểm'
      : '';
  return '${stops.join(' → ')}$remaining';
}

/// Compact weekday label for calendar stubs (`TH 2`..`CN`) in Vietnam time.
String vietnameseWeekdayStub(DateTime utc) {
  final vn = tripLocalTime(utc);
  return switch (vn.weekday) {
    DateTime.monday => 'TH 2',
    DateTime.tuesday => 'TH 3',
    DateTime.wednesday => 'TH 4',
    DateTime.thursday => 'TH 5',
    DateTime.friday => 'TH 6',
    DateTime.saturday => 'TH 7',
    DateTime.sunday => 'CN',
    _ => '',
  };
}

/// Compact Vietnamese date badge (`Thứ 4, 25/11`) in Vietnam time.
String vietnameseShortDate(DateTime utc) {
  final vn = tripLocalTime(utc);
  final weekday = switch (vn.weekday) {
    DateTime.monday => 'Thứ 2',
    DateTime.tuesday => 'Thứ 3',
    DateTime.wednesday => 'Thứ 4',
    DateTime.thursday => 'Thứ 5',
    DateTime.friday => 'Thứ 6',
    DateTime.saturday => 'Thứ 7',
    DateTime.sunday => 'CN',
    _ => '',
  };
  final dd = vn.day.toString().padLeft(2, '0');
  final mm = vn.month.toString().padLeft(2, '0');
  return '$weekday, $dd/$mm';
}

/// Compact Vietnamese duration (`7g 54p`, `8g`, `45p`).
String vietnameseCompactDuration(int minutes) {
  final value = minutes.abs();
  final hours = value ~/ 60;
  final rest = value % 60;
  if (hours == 0) return '${rest}p';
  if (rest == 0) return '${hours}g';
  return '${hours}g ${rest}p';
}

/// "45 phút", "1 giờ", "1 giờ 20 phút".
String vietnameseDuration(int minutes) {
  final value = minutes.abs();
  final hours = value ~/ 60;
  final rest = value % 60;
  if (hours == 0) return '$rest phút';
  if (rest == 0) return '$hours giờ';
  return '$hours giờ $rest phút';
}

/// "850 m" below 1 km, otherwise "9,4 km".
String formatLegDistance(int meters) {
  if (meters < 1000) return '$meters m';
  final km = (meters / 100).round() / 10;
  final text = km == km.roundToDouble()
      ? km.toStringAsFixed(0)
      : km.toStringAsFixed(1);
  return '${text.replaceAll('.', ',')} km';
}

/// The time planned between two stops on top of the drive: the buffer, and any
/// wait until the next place opens (BUG-02). 0 when a time is missing or there
/// are no spare minutes.
int legBufferMinutes(
  DateTime? leavesAt,
  DateTime? arrivesAt,
  int travelMinutes,
) {
  if (leavesAt == null || arrivesAt == null) return 0;
  final seconds = arrivesAt.difference(leavesAt).inSeconds;
  final minutes = (seconds / 60).round() - travelMinutes;
  return minutes > 0 ? minutes : 0;
}

/// The largest buffer the plan adds to one leg by default; anything longer also
/// holds a wait.
const _usualLegBufferMinutes = 15;

String? legBufferLabel(int minutes) {
  if (minutes <= 0) return null;
  final wait = minutes > _usualLegBufferMinutes ? ' và chờ' : '';
  return '${vietnameseDuration(minutes)} dự phòng$wait';
}

/// "3 điểm tham quan · 1 chặng nghỉ", the one way the number of stops is
/// written. Rests, the start and the end are never counted as places (BUG-20).
String stopCountLabel({required int visits, required int rests}) =>
    '$visits điểm tham quan${rests > 0 ? ' · $rests chặng nghỉ' : ''}';

/// "Dự kiến 350.000 VNĐ" on a trip card (BUG-22); null when the API sends no
/// cost.
String? formatTripCost(double? cost) {
  if (cost == null) return null;
  return cost > 0 ? 'Dự kiến ${formatVnd(cost)}' : 'Miễn phí';
}

String transportLabel(TransportMode mode) => switch (mode) {
  TransportMode.walking => 'Đi bộ',
  TransportMode.motorbike => 'Xe máy',
  TransportMode.car => 'Ô tô/taxi',
  TransportMode.publicTransit => 'Phương tiện công cộng',
};

String itineraryStatusLabel(String status) =>
    switch (status.trim().toLowerCase()) {
      'active' => 'Đang hoạt động',
      'draft' => 'Bản nháp',
      'completed' => 'Đã hoàn thành',
      'archived' => 'Đã lưu trữ',
      'cancelled' => 'Đã hủy',
      'interrupted' => 'Đã gián đoạn',
      _ => status,
    };

/// Average walking pace used for the "close enough to walk" hint.
const walkingMetersPerMinute = 80;

/// Minutes to walk [meters], at least one.
int walkingMinutes(int meters) {
  final minutes = (meters / walkingMetersPerMinute).ceil();
  return minutes < 1 ? 1 : minutes;
}

/// Why a stop does not fit, e.g. "vượt giờ kết thúc 1 giờ 20 phút".
String unfitReasonText(
  String? reason, {
  String? closesAt,
  int? overflowMinutes,
  double? overflowVnd,
}) => switch (reason) {
  'ClosedAtArrival' =>
    closesAt == null
        ? 'đã đóng cửa khi đến nơi'
        : 'đã đóng cửa khi đến nơi (đóng cửa lúc $closesAt)',
  'ExceedsEndTime' =>
    overflowMinutes == null
        ? 'vượt giờ kết thúc'
        : 'vượt giờ kết thúc ${vietnameseDuration(overflowMinutes)}',
  'ExceedsBudget' =>
    overflowVnd == null
        ? 'vượt ngân sách'
        : 'vượt ngân sách ${formatVnd(overflowVnd)}',
  'OutsideRadius' => 'nằm ngoài bán kính khám phá',
  'Inactive' => 'hiện không hoạt động',
  'NoOpeningHours' => 'chưa có giờ mở cửa',
  _ => 'không phù hợp với lịch trình',
};

/// Capitalises the first letter of a reason used on its own.
String capitalized(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

/// UC-10: the sentence a visit stop shows. The AI sentence
/// ([friendlyExplanation]) when it has text, else the recommendation reason;
/// never both. Whitespace-only text counts as empty, so a blank AI sentence
/// cannot hide the reason.
String? stopExplanationText({
  String? friendlyExplanation,
  String? recommendationReason,
}) {
  final friendly = friendlyExplanation == null
      ? null
      : repairVietnameseMojibake(friendlyExplanation).trim();
  if (friendly != null && friendly.isNotEmpty) return friendly;
  final reason = recommendationReason == null
      ? null
      : repairVietnameseMojibake(recommendationReason).trim();
  return reason == null || reason.isEmpty ? null : reason;
}

const _poiCategoryViMap = <String, String>{
  'nature': 'Thiên nhiên',
  'natural attraction': 'Thiên nhiên',
  'beach': 'Bãi biển',
  'culture': 'Văn hóa',
  'heritage': 'Di sản',
  'culture & museum': 'Bảo tàng & Văn hóa',
  'culture & heritage': 'Văn hóa & Di sản',
  'museum': 'Bảo tàng',
  'shopping': 'Mua sắm',
  'entertainment': 'Giải trí',
  'viewpoint': 'Điểm ngắm cảnh',
  'relaxation': 'Thư giãn',
  'architecture': 'Kiến trúc',
  'food & drink': 'Ẩm thực',
  'restaurant': 'Ẩm thực',
  'cafe': 'Cà phê',
  'theme park': 'Công viên giải trí',
  'water park': 'Công viên nước',
  'park': 'Công viên',
  'religious': 'Tâm linh',
  'landmark': 'Danh thắng',
  'nightlife': 'Giải trí đêm',
};

/// Maps common English POI category names to Vietnamese; keeps localized labels.
String? formatPoiCategoryVi(String? category) {
  final trimmed = category?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return _poiCategoryViMap[trimmed.toLowerCase()] ?? trimmed;
}

/// True when a grouped list row spans more than one calendar day.
bool isMultiDayGroupedSpan(ItinerarySummary trip) =>
    trip.dayCount != null &&
    trip.dayCount! > 1 &&
    trip.validFrom != null &&
    trip.validTo != null &&
    !sameTripDay(trip.validFrom!, trip.validTo!);

/// True when a list row belongs to a multi-day trip (`dayCount > 1`) but only
/// covers a single day (e.g. a group member who can only open one day).
bool isSingleDayTripSlice(ItinerarySummary trip) =>
    trip.dayCount != null &&
    trip.dayCount! > 1 &&
    trip.dayNo != null &&
    !isMultiDayGroupedSpan(trip);

/// Badge label on a trip list card: `N ngày` for a grouped multi-day trip,
/// `Ngày k/N` when the row only covers one day of a multi-day trip, else null.
String? tripDurationBadgeLabel(ItinerarySummary trip) {
  if (isMultiDayGroupedSpan(trip)) return '${trip.dayCount} ngày';
  if (isSingleDayTripSlice(trip)) return 'Ngày ${trip.dayNo}/${trip.dayCount}';
  return null;
}

/// Compact Vietnamese date span (`21/12 – 23/12`) in Vietnam time.
String formatTripDateRange(DateTime from, DateTime to) {
  final a = tripLocalTime(from);
  final b = tripLocalTime(to);
  String dm(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  return '${dm(a)} – ${dm(b)}';
}

/// Title shown in single-day itinerary pickers (add POI / share itinerary):
/// replaces boilerplate generated titles with scannable stop/date titles and
/// appends `(Ngày k/N)` for rows belonging to a multi-day trip.
String formatItineraryPickerTitle(ItinerarySummary item) {
  final base = formatTripDisplayTitle(
    title: item.title,
    previewStopNames: item.previewStopNames,
    validFrom: item.validFrom,
    fallback: 'Lịch trình #${item.itineraryId}',
  );
  if (item.isTripDay) {
    return '$base (Ngày ${item.dayNo}/${item.dayCount})';
  }
  return base;
}
