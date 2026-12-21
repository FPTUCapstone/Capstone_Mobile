import 'package:trip_mate_mobile/features/poi/domain/entities/poi_guide.dart';
import 'package:trip_mate_mobile/shared/formatters/visit_price_format.dart';

/// Reads the `guide` of `GET /api/v1/pois/{id}` with the same rules as the web
/// (`src/features/public/pois/services/guide.ts`): schema 1 only, every line
/// needs its own live https source, prices must be VND and not expired.
/// Returns null when nothing can be shown.
PoiGuide? parsePoiGuide(Object? raw, DateTime now) {
  if (raw is! Map || raw['schemaVersion'] != 1 || raw['sources'] is! List) {
    return null;
  }
  final liveSources = <({String fieldPath, String publisher, String url})>[];
  for (final item in raw['sources'] as List) {
    if (item is! Map) continue;
    final url = _httpsUrl(item['url']);
    final publisher = _text(item['publisher']);
    final fieldPath = _text(item['fieldPath']);
    if (url == null || publisher == null || fieldPath == null) continue;
    if (!_live(item['validUntil'], now)) continue;
    liveSources.add((fieldPath: fieldPath, publisher: publisher, url: url));
  }

  final sections = <PoiGuideSection>[];
  final shown = <String, PoiGuideSource>{};
  for (final MapEntry(key: id, value: heading) in _headings.entries) {
    final rows = raw[id];
    if (rows is! List) continue;
    final lines = <String>[];
    for (var i = 0; i < rows.length; i++) {
      final path = '$id[$i]';
      final matches = liveSources.where(
        (s) => s.fieldPath == path || s.fieldPath.startsWith('$path.'),
      );
      if (matches.isEmpty) continue;
      final line = _format(id, rows[i], now);
      if (line == null) continue;
      lines.add(line);
      for (final match in matches) {
        shown.putIfAbsent(
          match.url,
          () => PoiGuideSource(publisher: match.publisher, url: match.url),
        );
      }
    }
    if (lines.isNotEmpty) {
      sections.add(PoiGuideSection(id: id, heading: heading, lines: lines));
    }
  }
  if (sections.isEmpty) return null;
  return PoiGuide(
    sections: sections,
    sources: shown.values.toList(growable: false),
    contentCheckedAtUtc: _date(raw['contentCheckedAtUtc']),
  );
}

const _headings = {
  'highlights': 'Điểm nổi bật',
  'activities': 'Trải nghiệm',
  'bestTimes': 'Thời điểm nên đi',
  'amenities': 'Tiện ích',
  'audiences': 'Phù hợp với',
  'prices': 'Chi phí tham khảo',
  'access': 'Cách đến',
  'rules': 'Quy định',
  'faq': 'Câu hỏi thường gặp',
};

const _amenities = {
  'parking': 'Đỗ xe',
  'shower': 'Tắm tráng',
  'shade': 'Bóng râm',
  'restroom': 'Nhà vệ sinh',
  'wheelchairAccess': 'Lối đi cho xe lăn',
};

const _amenityStates = {'yes': 'Có', 'no': 'Không', 'unknown': 'Chưa rõ'};

const _plainLists = {'highlights', 'bestTimes', 'audiences', 'access', 'rules'};

String? _format(String id, Object? item, DateTime now) {
  if (item is! Map) {
    return _plainLists.contains(id) ? _text(item) : null;
  }
  switch (id) {
    case 'activities':
      final title = _text(item['title']);
      if (title == null) return null;
      final minutes = item['minutes'];
      return [
        title,
        if (minutes is num && minutes > 0) '${minutes.toInt()} phút',
        ?_text(item['notes']),
      ].join(' · ');
    case 'faq':
      final question = _text(item['question']);
      final answer = _text(item['answer']);
      return question == null || answer == null ? null : '$question — $answer';
    case 'amenities':
      final code = _amenities[item['code']];
      final state = _amenityStates[item['state']];
      return code == null || state == null ? null : '$code · $state';
    case 'prices':
      final label = _text(item['label']);
      final unit = _text(item['unit']);
      final min = item['amountMin'];
      final max = item['amountMax'];
      if (label == null ||
          unit == null ||
          item['currency'] != 'VND' ||
          !_live(item['validUntil'], now) ||
          min is! num ||
          !min.isFinite ||
          min < 0 ||
          (max != null && (max is! num || !max.isFinite || max < min))) {
        return null;
      }
      final range = max is num
          ? '${formatViInt(min.round())}–${formatViInt(max.round())}'
          : formatViInt(min.round());
      return '$label · $range đ/$unit';
  }
  return null;
}

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

bool _live(Object? value, DateTime now) {
  final date = _date(value);
  return date != null && date.isAfter(now);
}

/// Only plain https links without credentials leave the app.
String? _httpsUrl(Object? value) {
  final text = _text(value);
  final uri = text == null ? null : Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  if (uri.userInfo.isNotEmpty) return null;
  return text;
}

/// Shared with the detail model: a website must be an http(s) link.
String? parseWebsiteUrl(Object? value) {
  final text = _text(value);
  final uri = text == null ? null : Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  return uri.scheme == 'https' || uri.scheme == 'http' ? text : null;
}

String? parseOptionalText(Object? value) => _text(value);
