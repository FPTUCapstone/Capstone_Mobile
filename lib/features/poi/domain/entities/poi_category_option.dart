import 'package:equatable/equatable.dart';

final class PoiCategoryOption extends Equatable {
  const PoiCategoryOption({
    required this.id,
    required this.name,
    required this.poiCount,
  });

  final int id;
  final String name;
  final int poiCount;

  @override
  List<Object?> get props => [id, name, poiCount];
}
