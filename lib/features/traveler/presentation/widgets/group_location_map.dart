import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/trip_map.dart';

/// Mapbox map showing live member locations as labelled circle pins.
///
/// Each [GroupLocation] becomes a [TripMapMarker] with the member's display
/// name as the label below the pin. The camera auto-fits to show all members.
/// When [locations] is empty a placeholder is shown instead of a blank map.
final class GroupLocationMap extends StatelessWidget {
  const GroupLocationMap({
    super.key,
    required this.locations,
    required this.memberNames,
    this.height = 300,
  });

  final List<GroupLocation> locations;
  final Map<int, String> memberNames;
  final double height;

  static const _colors = [
    Color(0xFF174B4A),
    Color(0xFF7C3AED),
    Color(0xFFD97706),
    Color(0xFF0EA5E9),
    Color(0xFFE11D48),
    Color(0xFF16A34A),
  ];

  @override
  Widget build(BuildContext context) {
    if (locations.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.location_off_outlined,
                size: 40,
                color: AppColors.muted,
              ),
              const SizedBox(height: 8),
              Text(
                'Chưa có vị trí thành viên nào.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final markers = <TripMapMarker>[
      for (var i = 0; i < locations.length; i++)
        TripMapMarker(
          id: locations[i].userId,
          coordinate: NavigationCoordinate(
            latitude: locations[i].latitude,
            longitude: locations[i].longitude,
          ),
          label: memberNames[locations[i].userId] ?? 'Thành viên',
          color: _colors[i % _colors.length],
          radius: 10,
        ),
    ];

    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: TripMap(
          key: const ValueKey('group-location-map'),
          markers: markers,
          lines: const [],
          camera: TripMapCamera.fitMarkers,
          showUserLocation: true,
          fitPadding: const EdgeInsets.all(72),
        ),
      ),
    );
  }
}
