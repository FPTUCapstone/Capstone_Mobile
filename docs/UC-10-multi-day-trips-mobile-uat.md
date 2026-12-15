# Kịch bản UAT — UC-10 Chuyến nhiều ngày (2–4 ngày) trên TripMate Mobile

## 1. Mục tiêu & Phạm vi
- Kiểm thử luồng Traveler cho tính năng lập và quản lý chuyến nhiều ngày (2–4 ngày) trên ứng dụng TripMate Mobile.
- Kiểm tra tính tương thích ngược 100% với lịch trình 1 ngày và hành vi bật/tắt cờ `--dart-define=MULTI_DAY_TRIPS_ENABLED`.
- Không thuộc phạm vi UAT: tạo nhóm du lịch cho cả chuyến, chuyển điểm giữa các ngày, thêm/bớt ngày sau khi tạo, xóa cả chuyến.

## 2. Điều kiện chuẩn bị
- Tài khoản kiểm thử: tài khoản Traveler có dữ liệu chuyến nhiều ngày đã seed trên môi trường staging/dev (VD: `tr05`, mật khẩu lấy từ tài liệu nội bộ — không lưu trong repo).
- Chạy bản debug với 2 cấu hình build:
  1. **Cờ TẮT (mặc định):** `flutter run --dart-define=MULTI_DAY_TRIPS_ENABLED=false`
  2. **Cờ BẬT:** `flutter run --dart-define=MULTI_DAY_TRIPS_ENABLED=true`
- Khi kiểm thử gọi API tạo chuyến (`POST /api/v1/trips`), cần BE bật `Trips__Enabled=true` trên môi trường local/staging tương ứng; nếu BE đang tắt, xác minh thông báo 404 theo TC-02.

## 3. Danh sách kịch bản kiểm thử

### Nhóm A — Cờ bật/tắt tính năng (`MULTI_DAY_TRIPS_ENABLED`)

| Mã | Kịch bản | Bước thực hiện | Kết quả mong đợi |
| --- | --- | --- | --- |
| **TC-01** | Cờ TẮT: ẩn hoàn toàn tạo 2–4 ngày, giữ xem chuyến & danh sách gộp | 1. Build/chạy app với `MULTI_DAY_TRIPS_ENABLED=false`.<br>2. Mở màn **Tạo lịch trình**.<br>3. Mở **Lịch trình của tôi** (`MyTrips`) và bấm vào một chuyến nhiều ngày có sẵn. | - Màn **Tạo lịch trình** không hiển thị bộ chọn `1–4 ngày`, không hiện ô tiêu đề chuyến, giờ từng ngày hay chọn nơi ở.<br>- Nếu trước đó đã lưu nháp nhiều ngày, bản nháp tự đưa về chế độ **1 ngày**.<br>- **Lịch trình của tôi** vẫn gọi `groupTrips=true` và hiển thị dòng gộp chuyến nhiều ngày.<br>- Bấm vào chuyến vẫn mở `/traveler/itineraries/:id` kèm đầy đủ header chuyến và tab `Ngày 1…N`. |
| **TC-02** | Cờ BẬT nhưng BE đang tắt `Trips__Enabled` (404) | 1. Build/chạy app với `MULTI_DAY_TRIPS_ENABLED=true` trỏ vào BE tắt `Trips__Enabled`.<br>2. Chọn `2 ngày` và bấm tạo chuyến. | - Hiện thông báo tiếng Việt rõ ràng: *"Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống."*<br>- Không crash, không mở `InfeasibleScheduleDialog`. |

### Nhóm B — Form tạo chuyến nhiều ngày (`CreateItineraryPage`)

| Mã | Kịch bản | Bước thực hiện | Kết quả mong đợi |
| --- | --- | --- | --- |
| **TC-03** | Tạo chuyến 2–4 ngày thành công (có nơi ở & giờ riêng từng ngày) | 1. Mở **Tạo lịch trình** (cờ BẬT), chọn `3 ngày`.<br>2. Nhập tiêu đề chuyến, chọn ngày bắt đầu hợp lệ, chỉnh giờ riêng cho Ngày 2 (VD `09:00–18:00`).<br>3. Bấm chọn **Nơi ở** từ bottom sheet lưu trú.<br>4. Chọn điểm bắt buộc, nhập ngân sách cả chuyến và gửi. | - Gửi `POST /api/v1/trips` kèm header `Idempotency-Key` (UUID v4).<br>- Khi thành công (201), mở ngay `/traveler/itineraries/<day1ItineraryId>` hiển thị Ngày 1 cùng header chuyến và thanh tab `Ngày 1…3`. |
| **TC-04** | Chặn trùng nơi ở & điểm bắt buộc | 1. Chọn một nơi ở trong mục **Nơi ở**.<br>2. Thử chọn lại đúng địa điểm đó ở mục điểm bắt buộc (hoặc ngược lại). | - Không cho phép chọn trùng; hiển thị giải thích rõ cho khách. |
| **TC-05** | Giảm số ngày tự cắt điểm bắt buộc vượt giới hạn `6 × số ngày` | 1. Chọn `2 ngày` và thêm 8 điểm bắt buộc (trong đó có 1 điểm khám phá chính).<br>2. Chuyển về `1 ngày`. | - Danh sách điểm bắt buộc tự cắt còn 6 điểm, ưu tiên giữ lại điểm khám phá chính.<br>- Hiện thông báo rõ cho khách biết số điểm đã được rút gọn. |
| **TC-06** | Validation giờ từng ngày & ngày bắt đầu | 1. Đặt giờ kết thúc <= giờ bắt đầu hoặc tổng thời lượng < 1 giờ / > 16 giờ.<br>2. Chọn ngày bắt đầu ở quá khứ theo `Asia/Ho_Chi_Minh`. | - Báo lỗi tiếng Việt ngay trên form, chặn gửi request. |
| **TC-07** | Lưu & khôi phục bản nháp nhiều ngày | 1. Chọn `3 ngày`, nhập tiêu đề, chỉnh giờ Ngày 2, chọn nơi ở.<br>2. Thoát màn và mở lại **Tạo lịch trình**. | - Khôi phục đầy đủ `dayCount`, tiêu đề, giờ từng ngày, nơi ở.<br>- Mở lại khi cờ TẮT sẽ tự đưa về `1 ngày`. |
| **TC-08** | Xử lý lỗi 422 / 429 / 503 / 409 khi tạo chuyến | 1. Tạo chuyến không khả thi (422 `planning.constraints_infeasible` kèm `dayNo`).<br>2. Gửi liên tiếp vượt giới hạn (429).<br>3. Lỗi tạm thời 503 hoặc 409 `generation_contended` rồi bấm thử lại. | - 422: Hiện thông báo tiếng Việt có nêu `Ngày <n>`, **không** gọi `/preview` và **không** mở `InfeasibleScheduleDialog`.<br>- 429: Hiện số giây chờ và khóa nút gửi đếm ngược theo `Retry-After` / `retryAfterSeconds`.<br>- 503 / 409 contended: Bấm thử lại giữ nguyên `Idempotency-Key`; sửa form sẽ tạo key mới. |

### Nhóm C — Xem chuyến nhiều ngày trên `/traveler/itineraries/:id` (`ItineraryDetailPage`)

| Mã | Kịch bản | Bước thực hiện | Kết quả mong đợi |
| --- | --- | --- | --- |
| **TC-09** | Hiển thị header chuyến, `unplacedPlaces`, tab `Ngày 1…N` và ẩn nút Tạo nhóm | 1. Mở chuyến nhiều ngày có `lodging`, `unplacedPlaces` và 1 ngày có `lateMinutes > 0`. | - Hiện tiêu đề chuyến, khoảng ngày, số ngày, tên nơi ở, ngân sách/chi phí dự kiến.<br>- Hiện banner liệt kê tên các địa điểm chưa xếp được.<br>- Thanh tab `Ngày 1…N` đánh dấu đúng ngày đang xem và hiện badge `Vượt <X>p` ở ngày vượt giờ.<br>- Ẩn hoàn toàn nút **Tạo nhóm du lịch**. |
| **TC-10** | Chuyển tab ngày dùng `pushReplacement` & tải tươi `GET /trips/{id}` | 1. Từ **Lịch trình của tôi**, mở Ngày 1.<br>2. Bấm tab `Ngày 2`, rồi bấm tab `Ngày 3`.<br>3. Bấm nút **Back**. | - Mỗi lần đổi tab đều gọi lại `GET /api/v1/trips/{tripId}` để lấy dữ liệu mới nhất; nút **Chấp nhận cả chuyến** bị khóa cho đến khi tải xong.<br>- Bấm **Back** quay thẳng về **Lịch trình của tôi** (không xếp chồng Ngày 2 → Ngày 1). |
| **TC-11** | Chấp nhận cả chuyến khi có ngày nháp khác vượt giờ | 1. Đứng ở Ngày 1 (`Draft`, không vượt giờ), trong khi Ngày 2 (`Draft`, `lateMinutes > 0`).<br>2. Bấm **Chấp nhận cả chuyến**. | - Hiện hộp thoại xác nhận liệt kê `Ngày 2: vượt giờ <X> phút`.<br>- Bấm **Hủy** không gọi API.<br>- Bấm **Vẫn chấp nhận cả chuyến** gọi `POST /accept` và tải lại `GET /trips/{id}`, cập nhật trạng thái tất cả các tab. |
| **TC-12** | Nút Chấp nhận vẫn hiện khi ngày đang xem `Active` nhưng ngày khác còn `Draft` | 1. Mở chuyến có Ngày 1 `Active`, Ngày 2 `Draft` (trường hợp đã đi/chấp nhận từng phần hoặc dữ liệu seed). | - Thanh dưới vẫn hiển thị nút **Chấp nhận cả chuyến** bên cạnh nút dẫn đường.<br>- Bấm chấp nhận xong tự reload `GET /trips/{id}`. |
| **TC-13** | Lỗi tải lại chuyến: giữ header/tab cũ, hiện nút Thử lại, khóa nút Chấp nhận | 1. Mở chuyến thành công, sau đó ngắt mạng / giả lập lỗi 500 cho `GET /trips/{id}` khi chuyển ngày hoặc reload. | - Header và tab từ dữ liệu trước vẫn giữ nguyên.<br>- Hiện banner lỗi nhẹ kèm nút **Thử lại**.<br>- Nút **Chấp nhận cả chuyến** bị khóa (`disabled`) cho tới khi bấm **Thử lại** thành công. |
| **TC-14** | Fallback 403/404 cho thành viên chỉ xem 1 ngày | 1. Đăng nhập tài khoản thành viên chỉ có quyền xem 1 ngày của chuyến (`GET /trips/{id}` trả 403).<br>2. Mở `/traveler/itineraries/:id`. | - Hiển thị bình thường nội dung ngày đó, không hiện header/tab chuyến, không hiện banner lỗi. |
| **TC-15** | Sửa điểm trùng ngày khác (`trip.place_used_on_another_day`) | 1. Thêm một địa điểm đã nằm ở Ngày 2 vào Ngày 1. | - Hiện SnackBar: *"<Tên điểm> đã có trong Ngày 2 của chuyến đi này."*<br>- Không lưu thay đổi. |
| **TC-16** | Lỗi `itinerary.invalid_state` khi thao tác trên ngày đã kết thúc/hủy | 1. Thử chấp nhận / tạo lại một ngày đã `Completed` hoặc `Cancelled` ở server. | - Hiện đúng thông báo *"Lịch trình này đã kết thúc hoặc bị hủy và không thể chỉnh sửa thêm."*<br>- Tự động tải lại chi tiết ngày và chuyến, ẩn các nút chỉnh sửa/chấp nhận không còn hợp lệ. |
| **TC-17** | Tải ngoại tuyến & Dẫn đường theo từng ngày | 1. Đứng ở Ngày 2, bấm biểu tượng **Tải về xem ngoại tuyến** và **Bắt đầu dẫn đường** (khi `Active`). | - Mở đúng `itineraryId` của Ngày 2. |

### Nhóm D — Danh sách lịch, Trang chủ & Bộ chọn lịch

| Mã | Kịch bản | Bước thực hiện | Kết quả mong đợi |
| --- | --- | --- | --- |
| **TC-18** | Danh sách `MyTrips` & Home gộp theo chuyến (`groupTrips=true`) | 1. Mở **Lịch trình của tôi** và **Trang chủ Traveler**. | - Chuyến nhiều ngày chỉ hiện 1 dòng đại diện với badge `N ngày`, khoảng ngày `dd/MM – dd/MM`, tổng số điểm và trạng thái gộp.<br>- Nếu thành viên nhóm chỉ mở được 1 ngày (`dayCount > 1` nhưng `validFrom` và `validTo` cùng 1 ngày), hiện badge `Ngày k/N` (không hiện `N ngày`).<br>- Bấm thẻ mở đúng ngày đại diện BE trả về kèm đủ tab `Ngày 1…N`. |
| **TC-19** | Bộ chọn lịch khi thêm POI & chia sẻ lịch trong chat | 1. Vào chi tiết một POI → bấm **Thêm vào lịch trình**.<br>2. Vào chat → bấm chia sẻ lịch trình. | - Cả hai màn vẫn gọi `groupTrips=false` (liệt kê từng ngày riêng lẻ).<br>- Các ngày thuộc chuyến nhiều ngày ghi rõ hậu tố `(Ngày k/N)`. |

### Nhóm E — Kiểm tra hồi quy lịch 1 ngày

| Mã | Kịch bản | Bước thực hiện | Kết quả mong đợi |
| --- | --- | --- | --- |
| **TC-20** | Tạo, xem, chỉnh sửa, chấp nhận, tạo nhóm du lịch trên lịch 1 ngày | 1. Tạo lịch 1 ngày mới.<br>2. Xem chi tiết, chỉnh sửa điểm, kiểm tra nút **Tạo nhóm du lịch** và **Chấp nhận lịch trình**. | - Không gọi `GET /api/v1/trips/{id}`.<br>- Tiêu đề AppBar là *Chi tiết lịch trình*, nút **Tạo nhóm du lịch** vẫn hiển thị bình thường.<br>- Khi 422 vẫn gọi `/preview` và mở `InfeasibleScheduleDialog` như trước. |
