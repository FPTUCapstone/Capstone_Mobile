# TM-244 — Traveler Home mời chọn sở thích du lịch khi chưa có

- Jira: [TM-244](https://tripmate-capstone.atlassian.net/browse/TM-244)
- Actor / nền tảng: Traveler / Mobile (Android)
- Use case: UC-09 Update Travel Preferences, UC-25 Receive Tour Recommendations (MSG183)
- Trạng thái: người dùng cho phép làm tuần tự theo đề xuất ngày 09/12/2026

## Hiện trạng (develop @ `3151757`)

- Màn Gợi ý tour đã có nút "Thiết lập sở thích" khi Traveler chưa có sở thích.
- Màn Home (`TravelerHomeDashboardView`) không mời chọn sở thích. Trên Web, khối onboarding đã có từ TM-232.

## Phạm vi

- `TravelPreferencesPromptCubit` (state `bool`) gọi `TravelPreferencesRepository.getPreferences()`. Kết quả:
  - Hiện thẻ khi `interests` rỗng.
  - Ẩn thẻ khi tải lỗi, hoặc khi Traveler đã chọn "Để sau" trên thiết bị này. Trường hợp "Để sau" không gọi API.
- `dismiss()` ẩn thẻ và lưu cờ `AppConstants.travelPreferencesPromptDismissedKey` vào `PreferencesService` (SharedPreferences). Cờ chỉ là lựa chọn hiển thị, không chứa dữ liệu nhạy cảm.
- `TravelPreferencesPromptCard` đặt dưới lời chào trên Home:
  - Tiêu đề "Chọn sở thích du lịch" và một câu mô tả.
  - Nút "Chọn sở thích" đẩy `/traveler/preferences`; khi quay lại thì tải lại để thẻ tự ẩn nếu đã chọn.
  - Nút "Để sau".
- Home tải lại thẻ khi mở màn, khi quay lại tab Home và khi kéo để làm mới. Cubit được đăng ký trong DI và lấy theo `isRegistered`, giống `TourSearchCubit`.
- Không đổi API.

## Ngoài phạm vi

- Giải thích trước khi xin quyền thông báo. App đã có `NotificationPermissionNotice` khi người dùng từ chối; muốn đổi thứ tự xin quyền phải sửa `PushDeviceCoordinator`, là phần hạ tầng dùng chung.
- Tour Operator, Web.
- Cờ "Để sau" lưu theo thiết bị, không theo tài khoản (session Mobile không giữ `userId`). Ghi nhận như giới hạn đã biết.

## Tiêu chí nghiệm thu

- Test Cubit: ẩn lúc khởi tạo; không có `interests` → hiện; có → ẩn; lỗi → ẩn; đã chọn "Để sau" → ẩn và không gọi API; `dismiss` lưu cờ.
- Test widget: hiện/ẩn đúng; "Chọn sở thích" mở trang sở thích và kiểm tra lại khi quay về; "Để sau" ẩn thẻ và lưu cờ.
- `flutter pub get`, `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` PASS.
