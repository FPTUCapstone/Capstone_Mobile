# Plan: tính năng offline trên iOS

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (hoặc
> superpowers:subagent-driven-development). Bước dùng ô `- [ ]` để theo dõi.

**Goal:** iOS tải và dùng được bản đồ offline như Android, giữ được dữ liệu đồng bộ offline,
và mở được cài đặt thông báo.

**Architecture:** Plugin nội bộ `packages/tripmate_native` (chỉ iOS) trả lời hai kênh mà
`MainActivity.kt` đang trả lời trên Android. Logic thuần (khóa thao tác, kiểm tra đầu vào,
thư mục lưu) nằm trong `Core/`, chỉ import Foundation, test bằng XCTest.

**Tech Stack:** Swift 5.9, Swift Package Manager, `mapbox-maps-ios` 11.33.0, Flutter 3.47.9 (CI).

**Spec:** `specs/ios-offline-parity-spec.md`

## Khác với spec (cần duyệt cùng plan)

1. **Làm plugin nội bộ ngay từ đầu**, không thử nhét vào target `Runner` trước. Lý do: thêm file
   Swift vào `Runner` phải sửa tay `project.pbxproj` trên Windows. `AppDelegate.swift` không đổi,
   kênh đăng ký qua plugin registrar.
2. Trigger `pull_request` có thêm `packages/tripmate_native/**`, vì code Swift nằm ở đó.
3. Trong lúc phát triển, thêm tạm trigger `push` cho nhánh này (chưa có PR thì `pull_request`
   không chạy). Gỡ ở Task 6.

## Global Constraints

- iOS 15 trở lên; không thêm entitlement; không đổi hành vi Android/Web; không đổi backend.
- Kênh `com.tripmate.trip_mate_mobile/offline_map` và `.../device`: tên lệnh, tham số, khóa kết
  quả, mã lỗi **giống hệt** `android/app/src/main/kotlin/com/tripmate/trip_mate_mobile/`.
- Style `mapbox://styles/mapbox/standard`, zoom 10–16, `maxBytes` trong `1...150_000_000`,
  `regionId` khớp `[A-Za-z0-9_-]{1,128}`, vùng `Polygon` hoặc `MultiPolygon`.
- Thư mục dưới Application Support: `offline-trips/{packages,tiles,styles}` và `offline-sync`;
  `offline-trips` và `offline-sync` đặt `isExcludedFromBackup = true`.
- `freeBytes` là `Int64` từ `volumeAvailableCapacityForImportantUsageKey`, fallback
  `volumeAvailableCapacityKey`.
- Mọi `FlutterResult` và `invokeMethod` gọi trên main thread.
- Workflow dùng `pull_request`, không dùng `pull_request_target`; `permissions: contents: read`.
- Commit theo Conventional Commits. Push lên `feature/ios-offline-parity` sau mỗi task để CI chạy.
  Không mở PR, không merge khi chưa được yêu cầu.
- `flutter pub get` bản local có thể làm đổi `pubspec.lock` ngoài ý muốn: chỉ commit phần của
  `tripmate_native`.

## Review Focus

1. App bị đưa xuống nền hoặc bị đóng khi đang tải: không được hiện gói là "đã tải"; lần sau tải
   lại được. (Member kiểm tra, Task 6.)
2. Bấm hủy khi đang kiểm tra trước lúc tải: không tải tiếp, **không xóa** vùng đã có sẵn.
   (Test gate, Task 2.)
3. Callback đến muộn của thao tác đã hủy không được mở khóa thao tác mới. (Test gate, Task 2.)
4. Mất mạng giữa chừng: báo lỗi, dọn vùng tải dở. (Member kiểm tra, Task 6.)
5. `regionId` chứa `/` hoặc `..`, `maxBytes` bằng 0 hoặc quá 150 MB: bị từ chối. (Test, Task 3.)

## File Structure

```
lib/core/platform/offline_map_support.dart                      (mới)
packages/tripmate_native/pubspec.yaml                           (mới)
packages/tripmate_native/ios/tripmate_native/Package.swift      (mới)
packages/tripmate_native/ios/tripmate_native/Sources/tripmate_native/
    TripmateNativePlugin.swift      đăng ký hai kênh
    DeviceChannel.swift             kênh device
    OfflineMapChannel.swift         kênh offline_map (Mapbox)
    Core/OfflineMapOperationGate.swift
    Core/OfflineMapRules.swift
    Core/StorageLocations.swift
packages/tripmate_native/core_tests/Package.swift               (mới, chỉ để test Core)
packages/tripmate_native/core_tests/Tests/TripMateOfflineCoreTests/*.swift
```

`core_tests/Sources/` không commit (thêm vào `.gitignore`): CI chép `Core/` vào đó rồi test,
để test không phải build Flutter hay Mapbox.

---

### Task 1: Bật bản đồ offline cho iOS ở phần Dart

**Files:** Create `lib/core/platform/offline_map_support.dart`,
`test/core/platform/offline_map_support_test.dart`. Modify `lib/app/bootstrap.dart:50`,
`lib/core/di/service_locator.dart:347-350`.

**Interfaces — Produces:**
`bool supportsOfflineMaps({bool isWeb = kIsWeb, TargetPlatform? platform})`
`bool isOfflineMapConfigured({required String? token, bool isWeb = kIsWeb, TargetPlatform? platform})`

- [ ] **Step 1:** Commit spec và plan đã duyệt: `docs: spec and plan for iOS offline parity`.
- [ ] **Step 2:** Viết test:
  - `true` với `android` và `iOS` khi `isWeb: false`.
  - `false` với `macOS`, `windows`, `linux`, `fuchsia`.
  - `false` với `isWeb: true` kể cả `platform: iOS`.
  - `isOfflineMapConfigured`: `true` khi `iOS` và `token: 'pk.test'`; `false` khi `token: null`.
- [ ] **Step 3:** `flutter test test/core/platform/offline_map_support_test.dart` → FAIL (chưa có file).
- [ ] **Step 4:** Viết hai hàm; `bootstrap.dart` dùng `supportsOfflineMaps`,
  `isMapConfigured` dùng `isOfflineMapConfigured`.
- [ ] **Step 5:** Test lại → PASS; `flutter analyze`; chạy `test/` phần offline → PASS.
- [ ] **Step 6:** Commit `feat(offline): enable offline maps on iOS`.

*Chưa push task này riêng: iOS sẽ gọi kênh chưa tồn tại cho đến Task 5.*

### Task 2: Khóa thao tác (port từ `OfflineMapOperationGate.kt`) và job XCTest

**Files:** Create `core_tests/Package.swift`,
`core_tests/Tests/TripMateOfflineCoreTests/OfflineMapOperationGateTests.swift`,
`Core/OfflineMapOperationGate.swift`. Modify `.github/workflows/ios.yml`, `.gitignore`.

**Interfaces — Produces:**
```swift
final class OfflineMapOperationGate {
  enum Kind { case download, estimate, removal }
  final class Lease { let id: String; let kind: Kind }
  static let shared: OfflineMapOperationGate
  func beginDownload(_ id: String) -> Lease?
  func beginEstimate(_ id: String) -> Lease?
  func beginRemoval(_ id: String) -> Lease?
  func claimNewRegion(_ lease: Lease) -> Bool
  func beginCleanup(_ lease: Lease) -> Bool
  func shouldRemoveRegion(_ lease: Lease) -> Bool
  func finish(_ lease: Lease)
  var isBusy: Bool { get }
}
```

- [ ] **Step 1:** `core_tests/Package.swift`: package, library và target đều tên
  `TripMateOfflineCore`, test target `TripMateOfflineCoreTests`, `.iOS("15.0")`, không dependency.
- [ ] **Step 2:** Port đủ 5 test trong `OfflineMapOperationGateTest.kt`, giữ tên và assertion.
- [ ] **Step 3:** Thêm job `core-tests` (`macos-latest`) vào `ios.yml`: chép
  `ios/tripmate_native/Sources/tripmate_native/Core` thành
  `core_tests/Sources/TripMateOfflineCore`; chọn một iPhone simulator có sẵn qua
  `xcrun simctl list devices available`; chạy trong `core_tests`:
  `xcodebuild test -scheme TripMateOfflineCore -destination "id=$UDID" CODE_SIGNING_ALLOWED=NO`.
  Thêm trigger `push` tạm cho `feature/ios-offline-parity`. `build-ipa` khai báo
  `needs: core-tests`.
- [ ] **Step 4:** Tạo file gate **rỗng chỉ có khai báo** (mọi hàm trả `nil`/`false`), commit,
  push → job `core-tests` FAIL ở assertion.
- [ ] **Step 5:** Cài đặt gate (dùng `NSLock`, so lease bằng `===`).
- [ ] **Step 6:** Commit `feat(ios): add offline map operation gate`, push → 5 test PASS.

### Task 3: Luật đầu vào và thư mục lưu

**Files:** Create `Core/OfflineMapRules.swift`, `Core/StorageLocations.swift`,
`core_tests/Tests/TripMateOfflineCoreTests/{OfflineMapRulesTests,StorageLocationsTests}.swift`.

**Interfaces — Produces:**
```swift
enum OfflineMapRules {
  static let maxBytes: Int64            // 150_000_000
  static func isValidRegionId(_ id: String) -> Bool
  static func isValidLimit(_ bytes: Int64) -> Bool
  static func isSupportedGeometryType(_ type: String?) -> Bool
  static func freeBytes(important: Int64?, fallback: Int?) -> Int64?
}
enum StorageLocations {
  static func applicationSupport() throws -> URL
  /// Tạo `base/name` nếu chưa có và loại khỏi backup.
  static func excludedDirectory(named name: String, in base: URL) throws -> URL
}
```

- [ ] **Step 1:** Test:
  - `isValidRegionId`: `"a-Z_9"` và chuỗi 128 ký tự → true; `""`, 129 ký tự, `"a/b"`, `".."`,
    `"a b"`, `"đ"` → false.
  - `isValidLimit`: `1` và `150_000_000` → true; `0`, `-1`, `150_000_001` → false.
  - `isSupportedGeometryType`: `"Polygon"`, `"MultiPolygon"` → true; `"Point"`, `nil` → false.
  - `freeBytes`: `(500, 100)` → 500; `(nil, 100)` → 100; `(0, 100)` → 100; `(nil, nil)` → nil.
  - `excludedDirectory` trên thư mục tạm: thư mục tồn tại, `isExcludedFromBackup == true`,
    gọi lần hai không lỗi và giữ nguyên file bên trong.
- [ ] **Step 2:** Push với khai báo rỗng → `core-tests` FAIL.
- [ ] **Step 3:** Cài đặt, commit `feat(ios): add offline map rules and storage locations`,
  push → PASS.

### Task 4: Plugin nội bộ và kênh `device`

**Files:** Create `packages/tripmate_native/pubspec.yaml`, `Package.swift`,
`TripmateNativePlugin.swift`, `DeviceChannel.swift`. Modify `pubspec.yaml`, `pubspec.lock`.

**Interfaces — Consumes:** `StorageLocations`.
**Produces:** `TripmateNativePlugin: NSObject, FlutterPlugin`.

- [ ] **Step 1:** `pubspec.yaml` của plugin: `name: tripmate_native`, `publish_to: none`, chỉ
  khai báo `ios: pluginClass: TripmateNativePlugin`. App thêm
  `tripmate_native: {path: packages/tripmate_native}`.
- [ ] **Step 2:** `Package.swift`: product `tripmate-native`, target `tripmate_native`,
  `.iOS("15.0")`, dependency `mapbox-maps-ios` **exact 11.33.0** (trùng
  `mapbox_maps_flutter_mobile` 3.33.0), product `MapboxMaps`. Nếu CI báo không import được
  `Flutter`, thêm dependency `FlutterFramework` theo mẫu plugin SPM của Flutter.
- [ ] **Step 3:** `DeviceChannel`:
  - `getOfflineSyncPath` → đường dẫn `excludedDirectory(named: "offline-sync", ...)`.
  - `openNotificationSettings` → mở `UIApplication.openSettingsURLString`, trả `Bool`.
  - `clearNotifications` → `removeAllDeliveredNotifications()`.
  - `setSecure` → `nil`. Lệnh khác → `FlutterMethodNotImplemented`.
- [ ] **Step 4:** Local: `flutter pub get && flutter analyze && flutter test` và
  `flutter build apk --debug` → PASS (Android không bị ảnh hưởng).
- [ ] **Step 5:** Commit `feat(ios): add native plugin with device channel`, push →
  `build-ipa` PASS (xác nhận đóng gói SPM đúng trước khi viết phần Mapbox).

### Task 5: Kênh `offline_map`

**Files:** Create `OfflineMapChannel.swift`. Modify `TripmateNativePlugin.swift`.

**Interfaces — Consumes:** `OfflineMapOperationGate.shared`, `OfflineMapRules`,
`StorageLocations`.

Bản chuẩn để port là `OfflineMapChannel.kt`: giữ **cùng thứ tự bước, cùng mã lỗi, cùng điều
kiện dọn dẹp**. Mỗi callback kiểm tra `job.finished` trước khi làm tiếp.

- [ ] **Step 1:** `initialize`: tạo `offline-trips/{tiles,styles}`, `TileStore.shared(for: tilesURL)`,
  gán `MapboxMapsOptions.tileStore` và `MapboxMapsOptions.dataPath` (kiểu `URL`).
  `storage` → `["path": .../offline-trips/packages, "freeBytes": Int64]`.
- [ ] **Step 2:** `download` / `estimate` / `cancel`. Khác Kotlin ở đơn vị: tham số timeout
  của `TileRegionEstimateOptions` trên iOS tính bằng **giây** (5 và 10), không phải 5000/10000.
  `cancel` giữ lại hai `Cancelable` (style, tile).
- [ ] **Step 3:** `verify` / `regions` / `remove` và `cleanup` (chỉ gỡ style khi không còn vùng nào).
  "Không tồn tại" là `TileRegionError.doesNotExist` và `StylePackError.doesNotExist`.
- [ ] **Step 4:** Rà đối chiếu từng nhánh với Kotlin, liệt kê mã lỗi hai bên:
  `busy`, `region_exists_or_unavailable`, `style_incomplete`, `tiles_incomplete`, `size_limit`,
  `cancelled`, `cleanup_failed`, `cleanup_pending`, `incomplete`, `regions_unavailable`,
  `offline_map_failed`.
- [ ] **Step 5:** Commit `feat(ios): add offline map channel`, push → `core-tests` và
  `build-ipa` PASS.

### Task 6: Kiểm tra, bàn giao và chuẩn bị PR

**Files:** Modify `.github/workflows/ios.yml`.

- [ ] **Step 1:** `flutter pub get && dart format --set-exit-if-changed . && flutter analyze && flutter test`,
  `flutter build apk --debug`.
- [ ] **Step 2:** Rà toàn nhánh (diff với `ci/ios-build`), sửa lỗi Critical.
- [ ] **Step 3:** Tải `.ipa` từ lần build cuối vào `_apk_out/`, gửi member checklist 5 mục
  trong spec, thêm 2 mục: đưa app xuống nền khi đang tải; ngắt mạng giữa chừng.
  Nhắc member **đồng bộ hết dữ liệu offline trước khi cài bản mới**.
- [ ] **Step 4:** Chờ member báo kết quả (sửa lỗi nếu có) và chờ PR #135 merge.
  Cập nhật nhánh lên `develop`.
- [ ] **Step 5:** Ngay trước khi mở PR: thêm `pull_request` (nhánh `develop`, `main`) với
  `paths`: `ios/**`, `packages/tripmate_native/**`, `.github/workflows/ios.yml`; gỡ trigger
  `push` tạm. Commit `ci(ios): build ipa on pull requests`.
- [ ] **Step 6:** **Hỏi** trước khi mở PR.
