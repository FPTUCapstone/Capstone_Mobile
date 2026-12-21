import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

// Wording of the "Khoảng cách đến đây" box. Kept in line with the web
// (`PoiDirectionsPanel.tsx`) and Report 3 messages.

/// Rows of the box: the vehicle route (motorbikes share the car road graph)
/// first, as it is the one drawn by default.
const poiTravelModes = [TransportMode.motorbike, TransportMode.walking];

String poiTravelModeLabel(TransportMode mode) => switch (mode) {
  TransportMode.walking => 'Đi bộ',
  TransportMode.motorbike ||
  TransportMode.car ||
  TransportMode.publicTransit => 'Xe máy / Ô tô',
};

const poiDistanceFootnote =
    'Thời gian do Mapbox ước tính, chưa tính tắc đường. Vị trí của bạn chỉ '
    'dùng để tính khoảng cách trên máy này, không được lưu lại.';

/// "HH:mm" in Vietnam time, [seconds] after [from].
String poiArrivalClock(DateTime from, double seconds) {
  final arrival = from.toUtc().add(
    Duration(hours: 7, seconds: seconds.round()),
  );
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(arrival.hour)}:${twoDigits(arrival.minute)}';
}

/// MSG46.
const poiLocationPermissionMessage =
    'TripMate cần quyền truy cập vị trí cho chức năng này. '
    'Vui lòng bật quyền trong cài đặt thiết bị.';

const poiLocationServiceOffMessage =
    'Dịch vụ vị trí đang tắt. Hãy bật định vị rồi thử lại.';

/// MSG36.
const poiLocationUnavailableMessage =
    'Không xác định được vị trí hiện tại. '
    'Hãy thử lại ở nơi có tín hiệu tốt hơn.';

/// MSG47.
const poiMapServiceUnavailableMessage =
    'Dịch vụ bản đồ tạm thời không khả dụng. Vui lòng thử lại.';

const poiDirectionsUnavailableMessage =
    'Tính khoảng cách chưa được cấu hình trên bản cài này.';

String poiRouteFailureMessage(Failure? failure) => switch (failure) {
  NetworkFailure() =>
    'Không kết nối được dịch vụ chỉ đường. '
        'Vui lòng kiểm tra mạng rồi thử lại.',
  RoutingProviderFailure(:final message) => message,
  _ => poiMapServiceUnavailableMessage,
};
