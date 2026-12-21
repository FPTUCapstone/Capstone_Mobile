# Spec: Nội dung và chỉ đường trên chi tiết POI — Mobile (POI-DETAIL-MOBILE) — v0.2, ĐÃ DUYỆT 21/12/2026 (Phần A)

Repo: Capstone_Mobile, base `develop` @ `fb16c2d`. Branch: `feature/poi-detail-content` (Phần A). Phần B làm ở nhánh khác sau khi nhóm quyết điều khoản Mapbox.
Checkout `trip_mate_mobile/` hiện ở `fix/mobile-launcher-icon` và có thay đổi chưa commit ở router → không đụng.
Nghiên cứu nguồn ngoài lưu ở workspace bàn giao (`work/research-20261221/README.md`).

## 0. Nguồn và quyết định

- Report 3 non-V2 bản Drive (SHA-256 `7aa4f361…`):
  - UC-12 (Guest, Traveler; Flutter và Next.js): chi tiết POI có ảnh, mô tả, địa chỉ, toạ độ, giờ mở cửa, đánh giá;
    nút [Add to Itinerary], [Show on Map], [View Commercial Service]. Bảng UC: Traveler đã đăng nhập được hỗ trợ "route navigation".
  - UC-13: dẫn đường theo lịch trình Active (BR-28); BR-35 chỉ dẫn từng bước lấy từ dịch vụ bản đồ.
- Quyết định chủ đồ án 21/12/2026: QĐ-1 khách xem chi tiết POI; QĐ-2 không dùng Google Maps/app ngoài; QĐ-3 dẫn đường riêng
  tới một POI không cần lịch trình; QĐ-4 bản đồ có vị trí hiện tại + tuyến tối ưu; QĐ-5 khách xem được tuyến, chỉ
  "Bắt đầu dẫn đường" cần đăng nhập; QĐ-6 xe máy dùng Mapbox kèm cảnh báo giờ cấm xe ở phố đi bộ.
- Lệch nguồn cần người duyệt SRS xác nhận: mục 3.3.3 UC-12 chưa có nút chỉ đường. Dẫn đường riêng **không phải UC-13**.
- **Chặn Phần B**: Mapbox Product Terms (21/7/2026) §2.9.1 bắt app di động truy cập dịch vụ Mapbox chỉ qua Mobile SDK;
  §2.10.1 cấm lưu kết quả Navigation API. Mọi việc gọi Mapbox Directions từ app (kể cả chỉ xem tuyến) nằm ở Phần B và
  chờ nhóm quyết cách làm.

## 1. Hiện trạng (develop `fb16c2d`)

- `poi_detail_page.dart` (820 dòng): ảnh, thẻ loại, địa chỉ, "Đặc tính tham quan", "Giới thiệu", "Điểm nổi bật" (đang là tag),
  "Giờ mở cửa"; yêu thích và thêm vào lịch trình cho Traveler. **Không có bản đồ, không có chỉ đường.**
- `PoiDetail` / `poi_detail_model.dart` chưa đọc `visitTips`, `guide`, `phoneNumber`, `websiteUrl` → nội dung seed 25 POI
  (đã có trên production từ 20/12) chưa hiện trên app.
- Route `/explore/poi/:id` công khai; `isTraveler` lấy từ session; đăng nhập `/auth/login?from=` (`AppRoutes.withReturnTarget`).
- Có sẵn từ UC-13: `RouteDirectionsRepository` (gọi `/directions/v5` bằng Dio, `steps=true`, `language=vi`, xe máy dùng
  `mapbox/driving`), `NavigationLocationTracker`, `MapboxNavigationMap` (nhận `NavigationSessionItem`), `ArrivalDetector`
  (50 m, độ chính xác 30 m, dừng 20 giây), ngưỡng lệch tuyến trong `ActiveTripCubit` (60 m, 3 lần, chờ 30 giây).

## 2. Phạm vi

### Phần A — Nội dung chi tiết POI (mọi người xem; không gọi Mapbox Directions)

A1. Model đọc thêm `visitTips`, `phoneNumber`, `websiteUrl`, `guide` (`highlights`, `activities`, `bestTimes`, `prices`,
    `rules`, `access`, `amenities`, `audiences`, `faq`, `sources`, `contentCheckedAtUtc`). Trường thiếu, rỗng hoặc lạ
    không làm lỗi màn hình.
A2. Thẻ "Mẹo tham quan" khi có `visitTips`.
A3. Thẻ "Thông tin tham quan" từ `guide`: chỉ hiện nhóm có dữ liệu (Điểm nổi bật, Hoạt động, Thời điểm nên đi, Giá vé
    với khoảng giá + đơn vị, Quy định, Đường đi, Tiện ích, Phù hợp với, Hỏi đáp). Cuối thẻ: "Nguồn" (tên nguồn, bấm mở link)
    và "Kiểm tra ngày {contentCheckedAtUtc}". App hiện đúng những gì API trả (BE đã tự ẩn giá/thời điểm hết hạn).
    Mục tag hiện tại đổi tên từ "Điểm nổi bật" thành "Từ khoá".
A4. Liên hệ: số điện thoại (bấm để gọi, `tel:`), website (mở trình duyệt).
A5. Bản đồ nhỏ (Mapbox Maps SDK) có marker POI; nút "Xem trên bản đồ" mở bản đồ toàn màn hình ([Show on Map] của UC-12);
    nút "Sao chép địa chỉ" (gửi cho tài xế Grab/taxi).
A6. Cảnh báo phố đi bộ gần địa chỉ cho POI trong `pedestrianZones` (cùng câu chữ và vùng với spec web).

### Phần B — Xem tuyến và dẫn đường riêng tới POI (CHỜ NHÓM QUYẾT, xem mục 0)

B1. "Xem tuyến từ vị trí của tôi" cho mọi người (khách cũng được); bản đồ nhỏ tự hiện tuyến khi quyền vị trí đã cấp và
    cách ≤ 50 km; > 50 km chỉ hiện khoảng cách; chưa cấp quyền thì không tự xin.
B2. "Bắt đầu dẫn đường": khách → `/auth/login?from=/explore/poi/{id}?navigate=1`; Tour Operator không có nút.
B3. Màn dẫn đường toàn màn hình (route dưới `/traveler/…`, guard Traveler): xin quyền (từ chối → MSG46 + mở cài đặt),
    tuyến tối ưu theo phương tiện, banner chỉ dẫn tiếng Việt, quãng còn lại, giờ đến; lệch tuyến 60 m × 3 lần → tính lại
    (≤ 1 lần / 30 giây); đến nơi theo `ArrivalDetector`; mất GPS → MSG36; không mạng → MSG47; cảnh báo xe máy và phố đi bộ.
B4. Không tạo phiên dẫn đường, không đổi lịch trình, không cần lịch trình Active; hành vi UC-13 giữ nguyên.
B5. Cách gọi Mapbox (HTTP như UC-13 hay Navigation SDK qua plugin) chốt theo quyết định của nhóm, ghi lại trong plan.

OUT: giọng nói; chạy nền khi tắt màn hình; nhiều điểm dừng; tuyến thay thế; chọn điểm xuất phát; lưu vị trí lên BE;
dẫn đường offline; Google Maps; sửa UC-13/UC-16 hiện có.

## 3. Thiết kế

- Phần A: entity `PoiDetail` + model + widget thẻ mới trong `features/poi/presentation/widgets/`; fixture test lấy từ JSON
  production của POI 356 và 366 (`work/poi-seed-verify-20261220/prod/`). Bản đồ nhỏ chỉ dùng `mapbox_maps_flutter`.
- Phần B: `PoiDirectionsCubit` mới (feature `poi`), không dùng `ActiveTripCubit` (1.794 dòng, gắn chặt lịch trình).
  Dùng lại `NavigationLocationTracker`, `ArrivalDetector`, phần vẽ tuyến/puck của `MapboxNavigationMap`.

## 4. Tiêu chí nghiệm thu

Phần A

1. POI 356, 366: thấy Mẹo tham quan, Thông tin tham quan (giá vé, điểm nổi bật, nguồn), liên hệ đúng dữ liệu production.
2. POI chưa có guide: màn hình không lỗi, không hiện thẻ rỗng.
3. Bản đồ nhỏ có marker; "Xem trên bản đồ" mở bản đồ lớn; "Sao chép địa chỉ" chép đúng địa chỉ.
4. Chùa Cầu (356) có cảnh báo phố đi bộ.
5. `flutter analyze`, `flutter test` đạt; thử trên máy Android thật.

Phần B (khi được mở khoá)

6. Khách xem được tuyến; "Bắt đầu dẫn đường" bắt đăng nhập rồi quay lại đúng POI.
7. Màn dẫn đường: banner đổi theo vị trí, lệch tuyến tính lại, đến nơi báo, Kết thúc dừng GPS; từ chối quyền → MSG46.
8. Test UC-13 (active trip, navigation) vẫn xanh.

## 5. Rủi ro

- Mapbox không có profile xe máy; khu phố cổ Hội An hạn chế xe theo giờ (nguồn không chính thức).
- Pin và GPS khi theo dõi liên tục; dừng ngay khi rời màn hoặc đến nơi.
- Điều khoản Mapbox §2.9.1/§2.10.1 (mục 0) — cũng ảnh hưởng UC-13/UC-16 hiện có, ngoài phạm vi spec này.

## 6. Câu hỏi còn lại

1. Làm Phần A trước, Phần B sau, hai PR riêng (đề xuất).
2. Đổi tên mục tag "Điểm nổi bật" → "Từ khoá".
3. Cách gọi Mapbox cho Phần B (chờ nhóm).
