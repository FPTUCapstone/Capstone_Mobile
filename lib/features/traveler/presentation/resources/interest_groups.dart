import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preference_options.dart';

enum InterestGroupId { culture, nature, activities, other }

final class InterestGroupMeta {
  const InterestGroupMeta({
    required this.id,
    required this.label,
    required this.icon,
  });

  final InterestGroupId id;
  final String label;
  final IconData icon;
}

final class InterestOptionWithLabel {
  const InterestOptionWithLabel({required this.option, required this.label});

  final InterestOption option;
  final String label;
}

final class InterestGroupSection {
  const InterestGroupSection({required this.meta, required this.items});

  final InterestGroupMeta meta;
  final List<InterestOptionWithLabel> items;

  InterestGroupId get id => meta.id;
  String get label => meta.label;
  IconData get icon => meta.icon;
}

const List<InterestGroupMeta> kInterestGroupOrder = [
  InterestGroupMeta(
    id: InterestGroupId.culture,
    label: 'Văn hóa & Di sản',
    icon: Icons.museum_outlined,
  ),
  InterestGroupMeta(
    id: InterestGroupId.nature,
    label: 'Thiên nhiên & Biển',
    icon: Icons.landscape_outlined,
  ),
  InterestGroupMeta(
    id: InterestGroupId.activities,
    label: 'Ẩm thực & Trải nghiệm',
    icon: Icons.explore_outlined,
  ),
  InterestGroupMeta(
    id: InterestGroupId.other,
    label: 'Chủ đề khác',
    icon: Icons.sell_outlined,
  ),
];

const Map<InterestGroupId, List<String>> _groupTokens = {
  InterestGroupId.culture: [
    'culture',
    'heritage',
    'history',
    'museum',
    'architecture',
    'van hoa',
    'di san',
    'lich su',
    'bao tang',
    'kien truc',
    'tam linh',
    'nghe thuat',
    'thu cong',
    'am nhac',
    'dia phuong',
  ],
  InterestGroupId.nature: [
    'beach',
    'nature',
    'bien',
    'bai bien',
    'thien nhien',
    'ngam canh',
    'ngam binh minh',
    'ngam hoang hon',
    'ngoai troi',
    'da ngoai',
    'di bo',
  ],
  InterestGroupId.activities: [
    'culinary',
    'am thuc',
    'adventure',
    'photography',
    'shopping',
    'relaxation',
    'phieu luu',
    'chup anh',
    'mua sam',
    'thu gian',
    'giai tri',
    'kham pha',
    'tham quan',
    'cheo sup',
    'hoat dong duoi nuoc',
    'the thao',
    've dem',
    'trong nha',
    'noi bat',
    'hai san',
    'banh mi',
    'banh xeo',
    'bun',
    'pho',
    'mi quang',
    'cao lau',
    'com',
    'nem lui',
    'an vat',
    'an chay',
    'an trua',
    'an toi',
    'do ngot',
    'do uong',
    'ca phe',
    'tra sua',
    'nhau',
    'duong pho',
  ],
};

final Map<String, InterestGroupId> _tokenToGroup = () {
  final map = <String, InterestGroupId>{};
  for (final entry in _groupTokens.entries) {
    for (final token in entry.value) {
      map[token] = entry.key;
    }
  }
  return map;
}();

const Map<String, String> _vietnameseCharMap = {
  'à': 'a',
  'á': 'a',
  'ạ': 'a',
  'ả': 'a',
  'ã': 'a',
  'â': 'a',
  'ầ': 'a',
  'ấ': 'a',
  'ậ': 'a',
  'ẩ': 'a',
  'ẫ': 'a',
  'ă': 'a',
  'ằ': 'a',
  'ắ': 'a',
  'ặ': 'a',
  'ẳ': 'a',
  'ẵ': 'a',
  'è': 'e',
  'é': 'e',
  'ẹ': 'e',
  'ẻ': 'e',
  'ẽ': 'e',
  'ê': 'e',
  'ề': 'e',
  'ế': 'e',
  'ệ': 'e',
  'ể': 'e',
  'ễ': 'e',
  'ì': 'i',
  'í': 'i',
  'ị': 'i',
  'ỉ': 'i',
  'ĩ': 'i',
  'ò': 'o',
  'ó': 'o',
  'ọ': 'o',
  'ỏ': 'o',
  'õ': 'o',
  'ô': 'o',
  'ồ': 'o',
  'ố': 'o',
  'ộ': 'o',
  'ổ': 'o',
  'ỗ': 'o',
  'ơ': 'o',
  'ờ': 'o',
  'ớ': 'o',
  'ợ': 'o',
  'ở': 'o',
  'ỡ': 'o',
  'ù': 'u',
  'ú': 'u',
  'ụ': 'u',
  'ủ': 'u',
  'ũ': 'u',
  'ư': 'u',
  'ừ': 'u',
  'ứ': 'u',
  'ự': 'u',
  'ử': 'u',
  'ữ': 'u',
  'ỳ': 'y',
  'ý': 'y',
  'ỵ': 'y',
  'ỷ': 'y',
  'ỹ': 'y',
  'đ': 'd',
};

/// Folds Vietnamese text to lowercase ASCII for diacritic-insensitive matching.
String foldVietnamese(String value) {
  final lower = value.trim().toLowerCase();
  if (lower.isEmpty) return '';
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    buffer.write(_vietnameseCharMap[ch] ?? ch);
  }
  return buffer.toString();
}

InterestGroupId getInterestGroupId(InterestOption option, String displayLabel) {
  return _tokenToGroup[foldVietnamese(option.key)] ??
      _tokenToGroup[foldVietnamese(displayLabel)] ??
      InterestGroupId.other;
}

bool matchesInterestQuery(
  InterestOption option,
  String displayLabel,
  String query,
) {
  final folded = foldVietnamese(query);
  if (folded.isEmpty) return true;
  return foldVietnamese(displayLabel).contains(folded) ||
      foldVietnamese(option.key).contains(folded);
}

List<InterestGroupSection> groupInterestOptions(
  List<InterestOption> options,
  String Function(InterestOption) getLabel,
) {
  final buckets = <InterestGroupId, List<InterestOptionWithLabel>>{
    for (final meta in kInterestGroupOrder)
      meta.id: <InterestOptionWithLabel>[],
  };

  for (final option in options) {
    final label = getLabel(option);
    final groupId = getInterestGroupId(option, label);
    buckets[groupId]!.add(
      InterestOptionWithLabel(option: option, label: label),
    );
  }

  final sections = <InterestGroupSection>[];
  for (final meta in kInterestGroupOrder) {
    final items = buckets[meta.id]!;
    if (items.isEmpty) continue;
    items.sort(
      (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
    );
    sections.add(InterestGroupSection(meta: meta, items: items));
  }
  return sections;
}
