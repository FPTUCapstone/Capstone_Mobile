final class InterestOptionDto {
  const InterestOptionDto({
    required this.key,
    required this.source,
    this.label,
  });

  factory InterestOptionDto.fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    final source = json['source'];
    final label = json['label'];
    if (key is! String ||
        key.trim().isEmpty ||
        source is! String ||
        (source != 'Category' && source != 'Tag') ||
        (label != null && (label is! String || label.trim().isEmpty))) {
      throw const FormatException('Invalid interest option.');
    }
    return InterestOptionDto(key: key, source: source, label: label as String?);
  }

  final String key;
  final String source;
  final String? label;
}

/// `GET /api/v1/traveler/preferences/options` response (UC-09). Returned
/// directly by the controller with no `{ success, data }` envelope.
final class TravelPreferenceOptionsDto {
  const TravelPreferenceOptionsDto({
    required this.interests,
    required this.preferredTransportModes,
    required this.travelPaces,
    required this.foodPreferences,
    required this.riskTolerances,
  });

  factory TravelPreferenceOptionsDto.fromJson(Map<String, dynamic> json) {
    final interests = json['interests'];
    if (interests is! List) {
      throw const FormatException('Invalid preference options response.');
    }

    return TravelPreferenceOptionsDto(
      interests: interests
          .map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException(
                'Invalid preference options response.',
              );
            }
            return InterestOptionDto.fromJson(item);
          })
          .toList(growable: false),
      preferredTransportModes: _stringList(json['preferredTransportModes']),
      travelPaces: _stringList(json['travelPaces']),
      foodPreferences: _stringList(json['foodPreferences']),
      riskTolerances: _stringList(json['riskTolerances']),
    );
  }

  final List<InterestOptionDto> interests;
  final List<String> preferredTransportModes;
  final List<String> travelPaces;
  final List<String> foodPreferences;
  final List<String> riskTolerances;
}

List<String> _stringList(Object? value) {
  if (value is! List) {
    throw const FormatException('Invalid preference options response.');
  }
  if (value.any((item) => item is! String || item.trim().isEmpty)) {
    throw const FormatException('Invalid preference options response.');
  }
  return value.cast<String>().toList(growable: false);
}
