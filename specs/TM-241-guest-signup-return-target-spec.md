# TM-241 — Guest đăng ký mới khi đặt tour được quay lại đúng tour sau khi xác minh email

- Jira: [TM-241](https://tripmate-capstone.atlassian.net/browse/TM-241)
- Actor / nền tảng: Guest → Traveler / Mobile (Android)
- Use case: UC-01 Register Traveler, UC-04 Sign In, UC-26 View Tour Details, UC-27 Book Tour (BR-54: Guest xem tour công khai, phải đăng nhập trước khi tạo booking)
- Trạng thái: người dùng duyệt ngày 09/12/2026 (bỏ bước duyệt plan riêng)

## Hiện trạng (develop @ `3151757`)

Đạt:
- Guest mở App vào Guest Home; xem danh sách, chi tiết tour và POI mà không cần đăng nhập (BE `ToursController`, `PublicPointsOfInterestController` là `[AllowAnonymous]`).
- Đặt tour → hộp thoại Đăng nhập → `/auth/login?from=<booking>` → đăng nhập xong `RouteGuards` trả về màn đặt tour.

Lỗi:
- Guest chưa có tài khoản chọn "Tạo tài khoản" → "Tài khoản Du khách": `from` bị bỏ.
- Đăng ký xong → `/auth/verify-email` không có `from`.
- Xác minh xong: `VerifyEmailPage` và `RouteGuards` (mọi route `/auth/*`) luôn đưa về `/traveler`, nên Guest mất tour đang đặt.

## Phạm vi

1. `LoginPage` nhận `returnTo` (từ `from`) và mang sang `/auth/register/traveler?from=…`.
2. `TravelerRegistrationPage` nhận `returnTo`. Khi đăng ký thành công, chuyển tới `/auth/verify-email?from=…` (giữ `extra` là email). Nút "Đăng nhập" quay lại cũng giữ `from`.
3. `VerifyEmailPage` nhận `returnTo`. Sau khi xác minh, về `from` nếu hợp lệ, nếu không thì về `/traveler`. Nút "Quay lại đăng nhập" giữ `from`.
4. `RouteGuards`: `/auth/verify-email` áp dụng cùng quy tắc trả về như `/auth/login`. Quy tắc này được đưa ra thành hàm public `returnTargetAfterSignIn` để trang xác minh dùng lại, không viết thêm quy tắc mới. Traveler chỉ được về `/traveler/*`, `/explore/*` và route hoàn tiền; đường dẫn có scheme hoặc authority bị từ chối.
5. `AppRoutes.withReturnTarget(path, returnTo)` tạo URL có `from`; không có `returnTo` thì giữ nguyên đường dẫn.

Không đổi API.

## Ngoài phạm vi

Đăng ký Tour Operator, đăng nhập Google, Web.

## Tiêu chí nghiệm thu

- Guard: Traveler đã xác thực ở `/auth/verify-email?from=<booking>` → về màn đặt tour; `from` ngoài app → `/traveler`; Guest chưa xác thực ở lại trang xác minh.
- Trang: Đăng nhập → Đăng ký giữ `from`; Đăng ký thành công → Xác minh giữ `from`; Xác minh xong về `from`, `from` ngoài app → Traveler; các lối "Đăng nhập" / "Quay lại đăng nhập" giữ `from`; không có `from` thì hành vi như cũ.
- `flutter pub get`, `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` PASS.
