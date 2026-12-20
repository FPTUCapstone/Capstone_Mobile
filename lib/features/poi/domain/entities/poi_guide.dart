import 'package:equatable/equatable.dart';

/// Sourced visit guide of a POI, already reduced to what may be shown: every
/// line has a live source, prices are in VND and not expired.
final class PoiGuide extends Equatable {
  const PoiGuide({
    required this.sections,
    required this.sources,
    required this.contentCheckedAtUtc,
  });

  final List<PoiGuideSection> sections;
  final List<PoiGuideSource> sources;
  final DateTime? contentCheckedAtUtc;

  @override
  List<Object?> get props => [sections, sources, contentCheckedAtUtc];
}

final class PoiGuideSection extends Equatable {
  const PoiGuideSection({
    required this.id,
    required this.heading,
    required this.lines,
  });

  final String id;
  final String heading;
  final List<String> lines;

  @override
  List<Object?> get props => [id, heading, lines];
}

final class PoiGuideSource extends Equatable {
  const PoiGuideSource({required this.publisher, required this.url});

  final String publisher;
  final String url;

  @override
  List<Object?> get props => [publisher, url];
}
