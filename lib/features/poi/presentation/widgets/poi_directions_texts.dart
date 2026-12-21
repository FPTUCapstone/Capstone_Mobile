import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

// Wording shared by the directions box and the guidance screen. Kept in line
// with the web (`PoiDirectionsPanel.tsx`) and Report 3 messages.

const poiTravelModes = [
  TransportMode.walking,
  TransportMode.motorbike,
  TransportMode.car,
];

String poiTravelModeLabel(TransportMode mode) => switch (mode) {
  TransportMode.walking => 'Đi bộ',
  TransportMode.motorbike => 'Xe máy',
  TransportMode.car || TransportMode.publicTransit => 'Ô tô',
};

const poiMotorbikeNote =
    'Tuyến xe máy được ước tính theo đường ô tô, có thể khác đường thực tế.';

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

const poiSignalLostMessage =
    'Không xác định được vị trí hiện tại. Đang thử lại…';

/// MSG47.
const poiMapServiceUnavailableMessage =
    'Dịch vụ bản đồ tạm thời không khả dụng. Vui lòng thử lại.';

const poiDirectionsUnavailableMessage =
    'Chỉ đường chưa được cấu hình trên bản cài này.';

String poiRouteFailureMessage(Failure? failure) => switch (failure) {
  NetworkFailure() =>
    'Không kết nối được dịch vụ chỉ đường. '
        'Vui lòng kiểm tra mạng rồi thử lại.',
  RoutingProviderFailure(:final message) => message,
  _ => poiMapServiceUnavailableMessage,
};
