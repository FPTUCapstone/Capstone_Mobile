/// Builds a Mapbox Static Images API URL for a lightweight mini-map preview
/// inside a chat message bubble without embedding a native MapWidget.
Uri? buildMapboxStaticMapUrl({
  required double latitude,
  required double longitude,
  required String? accessToken,
  int width = 480,
  int height = 220,
  double zoom = 15,
}) {
  final token = accessToken?.trim();
  if (token == null || token.isEmpty || !token.startsWith('pk.')) return null;
  if (!latitude.isFinite ||
      !longitude.isFinite ||
      latitude.abs() > 90 ||
      longitude.abs() > 180) {
    return null;
  }
  final lat = latitude.toStringAsFixed(6);
  final lng = longitude.toStringAsFixed(6);
  final z = zoom.toStringAsFixed(1);
  return Uri.https(
    'api.mapbox.com',
    '/styles/v1/mapbox/streets-v12/static/pin-s+174b4a($lng,$lat)/$lng,$lat,$z,0/${width}x$height@2x',
    {'access_token': token, 'attribution': 'false', 'logo': 'false'},
  );
}
