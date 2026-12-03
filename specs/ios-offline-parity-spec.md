# Thiết kế: đưa tính năng offline trên iOS ngang với Android

## Mục đích

Để member test bản iOS sát với thực tế: tải bản đồ chuyến đi và dùng khi mất mạng
(UC-13, UC-16), dữ liệu đồng bộ offline (UC-70) không bị hệ điều hành xóa.

## Mục tiêu

1. Tải, ước tính, hủy, kiểm tra, liệt kê và xóa bản đồ offline trên iOS.
2. Lưu dữ liệu đồng bộ offline ở nơi lâu dài.
3. Nút mở cài đặt thông báo hoạt động.

## Ngoài phạm vi

- Push notification trên iOS (cần Apple Developer trả phí; test push trên Android).
- Chặn chụp màn hình (`setSecure`) trên iOS.
- Tiếp tục tải khi app chạy nền.
- Đổi giao diện, đổi hành vi Android, đổi backend.

## Ràng buộc

- iOS 15 trở lên, Apple ID miễn phí, không thêm entitlement.
- Thư viện iOS lấy qua Swift Package Manager (Mapbox đi theo `mapbox_maps_flutter` 3.33.0).
- Máy phát triển là Windows: Swift chỉ biên dịch và test được trên CI macOS.

## Các cách đã cân nhắc

| Cách | Được | Mất |
|---|---|---|
| **A. Viết cầu nối Swift tương đương bản Kotlin (đã chọn)** | Phần Dart gọi kênh giữ nguyên; hành vi giống Android | Nhiều code; phải giữ hai bản native đồng bộ |
| B. Dùng API offline của plugin Mapbox từ Dart | Không viết Swift cho bản đồ | Không thấy API hủy tải; iOS đi đường code khác Android |

Chọn A vì mục đích là test sát thực tế.

## Thiết kế

### Bản đồ offline: kênh `com.tripmate.trip_mate_mobile/offline_map`

Hợp đồng lấy nguyên từ `OfflineMapChannel.kt` và `OfflineMapOperationGate.kt`:

- Lệnh: `initialize`, `storage`, `estimate`, `download`, `cancel`, `verify`, `regions`, `remove`;
  gọi ngược `progress`.
- Tên tham số, khóa kết quả và mã lỗi giống hệt Android.
- Style `mapbox://styles/mapbox/standard`, zoom 10–16, tối đa 150.000.000 byte,
  `regionId` khớp `[A-Za-z0-9_-]{1,128}`, vùng là `Polygon` hoặc `MultiPolygon`.
- Mỗi lúc chỉ một thao tác. Tải lỗi, bị hủy hoặc quá dung lượng thì dọn vùng vừa tạo.
  Style dùng chung chỉ bị gỡ khi không còn vùng nào.
- `storage` trả `path` (`.../Application Support/offline-trips/packages`) và `freeBytes`
  (dung lượng khả dụng của ổ đĩa).
- `initialize` đặt `tileStore` và `dataPath` của Mapbox trước khi tạo bản đồ.
- Thư mục `offline-trips` không đưa vào iCloud backup.

### Kênh `com.tripmate.trip_mate_mobile/device`

- `getOfflineSyncPath`: trả `.../Application Support/offline-sync`, không đưa vào backup.
  Dữ liệu cũ đang nằm trong thư mục tạm của bản test trước không được chuyển sang.
- `openNotificationSettings`: mở trang Cài đặt của app, trả `true` nếu mở được.
- `clearNotifications`: xóa thông báo đã hiển thị của app.
- `setSecure`: không làm gì (giữ hành vi hiện tại trên iOS).

### Phần Dart

Chỉ đổi điều kiện "chỉ Android" thành "Android hoặc iOS" ở:
- `lib/app/bootstrap.dart` (khởi tạo kho bản đồ offline).
- `lib/core/di/service_locator.dart` (`isMapConfigured`).

Web và desktop giữ nguyên là không hỗ trợ.

## Kiểm tra

- Test Dart (viết trước): `isMapConfigured` đúng trên Android và iOS, sai trên nền tảng khác
  hoặc khi thiếu token.
- XCTest cho phần khóa thao tác (tương ứng `OfflineMapOperationGateTest.kt`), chạy trên
  simulator trong CI.
- CI: `dart format`, `flutter analyze`, `flutter test`, build APK, build `.ipa`.
- Member test trên iPhone thật (CI không kiểm tra được):
  1. Tải gói offline của một chuyến, thấy tiến độ, tải xong.
  2. Hủy giữa chừng rồi tải lại được.
  3. Bật chế độ máy bay, đóng hẳn app, mở lại: bản đồ và chỉ đường offline hiển thị.
  4. Xóa gói offline.
  5. Thao tác offline, đóng app, mở lại, có mạng thì đồng bộ.

## Giao hàng

- Nhánh `feature/ios-offline-parity` tách từ `ci/ios-build` (PR #135).
  PR riêng, mở vào `develop` sau khi #135 được merge.
- Workflow `iOS build` thêm trigger `pull_request` cho thay đổi trong `ios/**` và
  chính file workflow, để PR này tạo được `.ipa`.

## Người làm tự quyết

- Cách chia file Swift.
- Nếu target `Runner` không import được Mapbox trực tiếp qua Swift Package Manager,
  tách cầu nối thành plugin nội bộ trong repo. Tên kênh và hợp đồng không đổi.
  Phiên bản Mapbox phải theo phiên bản plugin đang dùng.
