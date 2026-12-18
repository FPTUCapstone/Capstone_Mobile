import 'package:trip_mate_mobile/features/poi/domain/entities/poi_category_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';

final class PoiCityOptionModel {
  const PoiCityOptionModel({
    required this.city,
    required this.poiCount,
    required this.centerLatitude,
    required this.centerLongitude,
  });

  factory PoiCityOptionModel.fromJson(Map<String, Object?> json) {
    final city = json['city'];
    final poiCount = json['poiCount'];
    final lat = json['centerLatitude'];
    final lng = json['centerLongitude'];
    if (city is! String || city.trim().isEmpty) {
      throw const FormatException('city must be a non-empty string.');
    }
    if (poiCount is! num) {
      throw const FormatException('poiCount must be a number.');
    }
    if (lat is! num || lng is! num) {
      throw const FormatException(
        'centerLatitude and centerLongitude must be numbers.',
      );
    }
    return PoiCityOptionModel(
      city: city.trim(),
      poiCount: poiCount.toInt(),
      centerLatitude: lat.toDouble(),
      centerLongitude: lng.toDouble(),
    );
  }

  final String city;
  final int poiCount;
  final double centerLatitude;
  final double centerLongitude;

  PoiCityOption toEntity() => PoiCityOption(
    city: city,
    poiCount: poiCount,
    centerLatitude: centerLatitude,
    centerLongitude: centerLongitude,
  );
}

final class PoiCategoryOptionModel {
  const PoiCategoryOptionModel({
    required this.id,
    required this.name,
    required this.poiCount,
  });

  factory PoiCategoryOptionModel.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final name = json['name'];
    final poiCount = json['poiCount'];
    if (id is! num) {
      throw const FormatException('id must be a number.');
    }
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('name must be a non-empty string.');
    }
    return PoiCategoryOptionModel(
      id: id.toInt(),
      name: name.trim(),
      poiCount: poiCount is num ? poiCount.toInt() : 0,
    );
  }

  final int id;
  final String name;
  final int poiCount;

  PoiCategoryOption toEntity() =>
      PoiCategoryOption(id: id, name: name, poiCount: poiCount);
}
