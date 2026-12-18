import 'package:equatable/equatable.dart';

final class PoiCityOption extends Equatable {
  const PoiCityOption({
    required this.city,
    required this.poiCount,
    required this.centerLatitude,
    required this.centerLongitude,
  });

  final String city;
  final int poiCount;
  final double centerLatitude;
  final double centerLongitude;

  @override
  List<Object?> get props => [city, poiCount, centerLatitude, centerLongitude];
}
