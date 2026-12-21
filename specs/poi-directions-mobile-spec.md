# Spec: Xem tuyến và dẫn đường riêng tới POI — Mobile Phần B (POI-DIRECTIONS-MOBILE) — v1.0, ĐÃ DUYỆT 21/12/2026

Repo: Capstone_Mobile. Branch `feature/poi-directions-navigation`, tách từ Phần A (`feature/poi-detail-content` @ `21367eb`,
PR #196 chưa merge). Phần A: `specs/poi-detail-content-mobile-spec.md`.

## 0. Nguồn và quyết định

- Report 3 non-V2 bản Drive: UC-12 (Guest, Traveler) chi tiết POI, Traveler đã đăng nhập được hỗ trợ "route navigation";
  MSG36 (không xác định được vị trí), MSG46 (thiếu quyền thiết bị), MSG47 (dịch vụ bản đồ không khả dụng).
- Quyết định chủ đồ án 21/12/2026: QĐ-3 dẫn đường riêng tới một POI, không cần lịch trình; QĐ-4 bản đồ có vị trí hiện tại
  và tuyến tối ưu; QĐ-5 khách xem được tuyến, chỉ "Bắt đầu dẫn đường" cần đăng nhập; QĐ-6 xe máy dùng Mapbox kèm cảnh báo
  giờ cấm xe ở phố đi bộ.
- **Nhóm quyết 21/12/2026: gọi Mapbox Directions bằng HTTP như UC-13** (dùng lại `RouteDirectionsRepository`). Nhóm chấp
  nhận rủi ro Mapbox Product Terms §2.9.1. Không lưu tuyến xuống máy (§2.10.1): tuyến chỉ nằm trong bộ nhớ của màn hình.
- Chủ đồ án chọn vị trí nút: khung "Chỉ đường đến đây" trong thẻ Vị trí + nút tắt "Chỉ đường" gần đầu trang (giống web).
- Không phải UC-13: không tạo phiên dẫn đường, không gọi BE, không đổi lịch trình.
- Lệch nguồn cần người duyệt SRS xác nhận: mục 3.3.3 UC-12 chưa có nút chỉ đường.

## 1. Phạm vi

B1. Khung "Chỉ đường đến đây" trong thẻ Vị trí: chọn phương tiện (Đi bộ / Xe máy / Ô tô, mặc định Xe máy), nút
    "Xem tuyến từ vị trí của tôi" cho mọi người. Tuyến vẽ trên bản đồ nhỏ kèm quãng đường và thời gian.
    Mở trang: nếu quyền vị trí **đã** được cấp và cách POI ≤ 50 km thì tự vẽ tuyến; > 50 km chỉ ghi khoảng cách;
    chưa cấp quyền thì không tự xin. Bấm nút thì mới xin quyền.
B2. Nút tắt "Chỉ đường" dưới dòng giá vé (mọi người): cuộn tới thẻ Vị trí và xem tuyến.
B3. "Bắt đầu dẫn đường": Traveler → màn dẫn đường; khách → đăng nhập với `from=/explore/poi/{id}?navigate=1`, sau đăng nhập
    mở lại chi tiết POI và tự mở màn dẫn đường (Back về chi tiết POI); Tour Operator không thấy nút.
B4. Màn dẫn đường `/traveler/pois/:id/navigate` (guard Traveler sẵn có): xin quyền (từ chối → MSG46 + mở cài đặt; tắt dịch vụ
    vị trí → mở cài đặt vị trí); bản đồ có chấm vị trí và tuyến (dùng `MapboxNavigationMap` của UC-13); banner chỉ dẫn
    tiếng Việt; quãng còn lại, thời gian còn lại, giờ đến dự kiến; đổi phương tiện; lệch tuyến > 60 m 3 lần liên tiếp (bỏ
    qua khi sai số > 50 m) → tính lại, cách nhau ≥ 30 giây; đến nơi khi cách ≤ 50 m và sai số ≤ 30 m → "Bạn đã đến {tên}",
    dừng GPS; lỗi luồng vị trí hoặc 20 giây không có vị trí → MSG36, tự tiếp tục khi có lại; lỗi mạng/Mapbox → MSG47 kèm
    "Thử lại"; tính lại lỗi → giữ tuyến cũ. "Kết thúc" và Back dừng GPS.
B5. Ghi chú xe máy và cảnh báo phố đi bộ (cùng câu chữ với web) ở cả khung chỉ đường và màn dẫn đường.

Ngưỡng giống web FE#352 (`poiNavigationProgress.ts`) để hai nền tảng cư xử như nhau.

OUT: giọng nói; giữ màn hình sáng (cần thêm package); chạy nền khi rời màn; nhiều điểm dừng; tuyến thay thế; chọn điểm
xuất phát; lưu vị trí lên BE; dẫn đường offline; Google Maps; sửa UC-13/UC-16.

## 2. Thiết kế

- Domain `features/poi`: `PoiGuidanceRules` (đến nơi, giám sát lệch tuyến, ngưỡng 50 km) thuần Dart;
  `PoiRouteOriginService` (đọc vị trí khi đã có quyền, không hỏi; hoặc xin quyền rồi đọc).
- Dùng lại từ `features/traveler`: `RouteDirectionsRepository`, `NavigationLocationTracker`, `RouteProgressTracker`,
  `distanceMeters`, `MapboxNavigationMap` (POI đưa vào dưới dạng một `NavigationSessionItem` tổng hợp, không gửi BE).
- Presentation: `PoiRoutePreviewCubit` (khung chỉ đường), `PoiNavigationCubit` (màn dẫn đường), `PoiDirectionsSection`,
  `PoiNavigationPage`. Bản đồ nhỏ vẽ tuyến + vị trí người dùng.
- Cubit gọi repository trực tiếp như `ActiveTripCubit`/`ItineraryRouteCubit` đang làm với `RouteDirectionsRepository`.

## 3. Tiêu chí nghiệm thu

1. Khách thấy "Xem tuyến từ vị trí của tôi" và "Bắt đầu dẫn đường"; bấm dẫn đường → đăng nhập → quay lại POI, màn dẫn đường mở.
2. Đã cấp quyền và ở gần: mở trang là có tuyến; ở xa: chỉ có khoảng cách; chưa cấp quyền: không có hộp thoại xin quyền.
3. Đổi phương tiện thì tính lại tuyến; xe máy có ghi chú; Chùa Cầu (356) có cảnh báo phố đi bộ khi chọn xe.
4. Màn dẫn đường: banner đổi theo vị trí, lệch tuyến tính lại, đến nơi báo, Kết thúc dừng GPS; từ chối quyền → MSG46.
5. Tour Operator không thấy "Bắt đầu dẫn đường".
6. Test UC-13 (active trip, navigation) vẫn xanh; `dart format`, `flutter analyze`, `flutter test` đạt; thử trên Android thật.
