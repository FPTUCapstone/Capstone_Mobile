# Spec và plan: bản build iOS để sideload

## Mục tiêu

Tạo file `.ipa` cài được lên iPhone thật bằng Apple ID miễn phí (Sideloadly hoặc AltStore),
build trên máy macOS của GitHub Actions.

## Phạm vi

1. `ios/Runner.xcodeproj/project.pbxproj`: nâng `IPHONEOS_DEPLOYMENT_TARGET` từ 14.0 lên 15.0
   (`firebase_core` 4.x yêu cầu iOS 15). *Đã sửa, chưa commit.*
2. `.github/workflows/ios.yml`: build `--release --no-codesign`, đóng gói `.ipa`, upload artifact.
   Dùng `vars.API_BASE_URL` và `secrets.MAPBOX_ACCESS_TOKEN` có sẵn. *Đã viết, chưa commit.*
3. `lib/firebase_options.dart`: thêm cấu hình `ios`, chọn theo `defaultTargetPlatform`.
   Android và Web giữ nguyên hành vi.
4. `ios/Runner/Info.plist`: thêm `GIDClientID` và URL scheme (`REVERSED_CLIENT_ID`) cho Google Sign-In.
5. Test cho việc chọn `FirebaseOptions` theo nền tảng (viết trước khi sửa mục 3).

## Ngoài phạm vi

- Push notification trên iOS (Apple ID miễn phí không hỗ trợ).
- Ký chính thức, TestFlight, App Store.
- Offline map trên iOS (code hiện chỉ bật cho Android).
- Đổi tên hiển thị, icon.

## Phụ thuộc

`GoogleService-Info.plist` của app iOS bundle ID `com.tripmate.tripMateMobile`
trong Firebase project `tripmate-82be3`. Mục 3, 4, 5 chờ file này.

## Tiêu chí hoàn thành

- `dart format`, `flutter analyze`, `flutter test` đạt.
- Job `iOS build` xanh và có artifact `.ipa`.
- Trên iPhone thật: app qua được màn hình khởi động, đăng nhập và tải dữ liệu từ Railway.
  Người dùng tự kiểm tra bước này.

## Thứ tự thực hiện

1. Commit mục 1, 2 và push nhánh `ci/ios-build` để phát hiện lỗi biên dịch iOS sớm.
   Bản này **chưa chạy được ổn định** vì Firebase còn dùng cấu hình Android.
2. Sau khi có plist: viết test, làm mục 3 và 4, chạy kiểm tra, push lại.
3. Tải `.ipa`, hướng dẫn cài bằng Sideloadly.
4. Hỏi trước khi mở PR vào `develop`.
