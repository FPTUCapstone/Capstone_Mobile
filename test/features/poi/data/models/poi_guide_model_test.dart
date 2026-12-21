import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_detail_model.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_guide_model.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_guide.dart';

Map<String, Object?> fixture(String name) =>
    jsonDecode(File('test/fixtures/poi/$name').readAsStringSync())
        as Map<String, Object?>;

final now = DateTime.utc(2026, 12, 21);

Map<String, Object?> source(String fieldPath, {String until = '2027-12-19'}) =>
    {
      'fieldPath': fieldPath,
      'url': 'https://example.vn/$fieldPath',
      'publisher': 'Nguồn $fieldPath',
      'checkedAtUtc': '2026-12-19T00:00:00+00:00',
      'validUntil': '${until}T00:00:00+00:00',
    };

void main() {
  group('PoiDetailModel with production content (20/12/2026)', () {
    test('reads tips, contact and the sourced guide of the Chăm museum', () {
      final detail = PoiDetailModel.fromJson(
        fixture('poi_1_production_20261220.json'),
        now: now,
      ).toEntity();

      expect(detail.visitTips, startsWith('Mở cửa 07:00–17:00 mỗi ngày'));
      expect(detail.phoneNumber, '0236 3574 801');
      expect(detail.websiteUrl, 'https://chammuseum.vn/');
      final guide = detail.guide!;
      expect(guide.sections.map((s) => s.heading), [
        'Điểm nổi bật',
        'Trải nghiệm',
        'Chi phí tham khảo',
        'Quy định',
        'Câu hỏi thường gặp',
      ]);
      final prices = guide.sections.firstWhere((s) => s.id == 'prices');
      expect(prices.lines.first, 'Vé thông thường · 60.000 đ/người');
      expect(guide.contentCheckedAtUtc, DateTime.utc(2026, 12, 19));
      expect(guide.sources, isNotEmpty);
      expect(
        guide.sources.map((s) => s.url).toSet().length,
        guide.sources.length,
        reason: 'sources are listed once each',
      );
    });

    test('Chùa Cầu has tips and a guide but no contact', () {
      final detail = PoiDetailModel.fromJson(
        fixture('poi_356_production_20261220.json'),
        now: now,
      ).toEntity();

      expect(detail.visitTips, isNotEmpty);
      expect(detail.phoneNumber, isNull);
      expect(detail.websiteUrl, isNull);
      expect(detail.guide!.sections.first.lines, hasLength(3));
    });

    test('hides guide prices once they expire (18/1/2027)', () {
      final detail = PoiDetailModel.fromJson(
        fixture('poi_356_production_20261220.json'),
        now: DateTime.utc(2027, 1, 19),
      ).toEntity();

      expect(
        detail.guide!.sections.map((s) => s.id),
        isNot(contains('prices')),
      );
    });
  });

  group('parsePoiGuide', () {
    test('keeps only lines whose own source is still valid', () {
      final guide = parsePoiGuide({
        'schemaVersion': 1,
        'highlights': ['Có nguồn', 'Không có nguồn', 'Nguồn hết hạn'],
        'sources': [
          source('highlights[0]'),
          source('highlights[2]', until: '2026-12-01'),
        ],
      }, now)!;

      expect(guide.sections.single.lines, ['Có nguồn']);
      expect(guide.sources, [
        const PoiGuideSource(
          publisher: 'Nguồn highlights[0]',
          url: 'https://example.vn/highlights[0]',
        ),
      ]);
    });

    test('formats activities, price ranges and FAQ like the web', () {
      final guide = parsePoiGuide({
        'schemaVersion': 1,
        'activities': [
          {'title': 'Đi bộ quanh hồ', 'minutes': 30, 'notes': 'Nên đi sáng'},
        ],
        'prices': [
          {
            'label': 'Vé người lớn',
            'amountMin': 70000,
            'amountMax': 120000,
            'unit': 'người',
            'currency': 'VND',
            'validUntil': '2027-01-18T00:00:00+00:00',
          },
          {
            'label': 'Vé ngoại tệ',
            'amountMin': 5,
            'unit': 'người',
            'currency': 'USD',
            'validUntil': '2027-01-18T00:00:00+00:00',
          },
        ],
        'faq': [
          {'question': 'Có gửi xe không?', 'answer': 'Có, ở cổng chính.'},
        ],
        'sources': [
          source('activities[0]'),
          source('prices[0]'),
          source('prices[1]'),
          source('faq[0]'),
        ],
      }, now)!;

      expect(guide.sections.map((s) => s.lines.single), [
        'Đi bộ quanh hồ · 30 phút · Nên đi sáng',
        'Vé người lớn · 70.000–120.000 đ/người',
        'Có gửi xe không? — Có, ở cổng chính.',
      ]);
    });

    test(
      'rejects an unknown schema, missing sources or a non-https source',
      () {
        expect(parsePoiGuide(null, now), isNull);
        expect(parsePoiGuide({'schemaVersion': 2, 'sources': []}, now), isNull);
        expect(
          parsePoiGuide({
            'schemaVersion': 1,
            'highlights': ['Một dòng'],
            'sources': [
              {...source('highlights[0]'), 'url': 'http://example.vn/x'},
            ],
          }, now),
          isNull,
        );
      },
    );
  });

  test('an unusable contact or empty tips are left out', () {
    final json = fixture('poi_1_production_20261220.json')
      ..['visitTips'] = '   '
      ..['phoneNumber'] = ''
      ..['websiteUrl'] = 'javascript:alert(1)';

    final detail = PoiDetailModel.fromJson(json, now: now).toEntity();

    expect(detail.visitTips, isNull);
    expect(detail.phoneNumber, isNull);
    expect(detail.websiteUrl, isNull);
  });
}
