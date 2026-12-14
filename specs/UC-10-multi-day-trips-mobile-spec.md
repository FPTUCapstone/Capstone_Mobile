# UC-10 Chuyến nhiều ngày (2–4 ngày) — Spec Mobile

- **Trạng thái:** Đã duyệt bởi developer (14/12/2026) kèm 8 điểm bổ sung khi duyệt.
- **Mốc mã nguồn tham chiếu:**
  - `Capstone_Mobile` `origin/develop`: `8bc4aec`
  - `Capstone_BE` `origin/develop`: `71f47587` (đã merge #330, không đổi API)
- **Nguồn hợp đồng API:** `Capstone_BE/docs/UC-10-multi-day-trips-api-contract.md` và `Capstone_BE/specs/UC-10-multi-day-trips-spec.md` (mục 5, 7, 8, 10, 11).
- **Phạm vi vai trò:** Chỉ **Traveler** (`lib/features/traveler/`, `lib/features/poi/`, `lib/features/messaging/`, `lib/app/config/`, `lib/app/router/`, `lib/core/error/`, `lib/core/di/`). Không thêm route/tính năng Admin hay Operator. Không sửa `Capstone_BE`.
- **Nhánh & worktree:** `feature/uc10-multi-day-trips-mobile` tại `D:/Capstone_Project_Production/_wt/Capstone_Mobile_uc10_multiday` (tách từ `origin/develop`).

---

## 1. Hiện trạng liên quan

- **Form lập lịch 1 ngày (`CreateItineraryPage`, `CreateItineraryCubit`, `PlanningPoiSelection`):**
  - Gọi `POST /api/v1/scheduling-requests` với `receiveTimeout: 120s`.
  - `PlanningPoiSelection` hiện cố định tối đa 6 điểm bắt buộc.
  - `CreateItineraryDraftStore` lưu nháp trong secure storage theo phiên đăng nhập.
- **Màn chi tiết lịch (`ItineraryDetailPage`, `ItineraryDetailCubit`):**
  - Đã có sẵn toàn bộ luồng xem/sửa/xếp lại/gợi ý (`Fill`, `Food`, `Replace`), cảnh báo vượt giờ bản nháp, thời tiết, pre-trip check, tải offline và dẫn đường theo từng `itineraryId`.
  - Khi chuyển sang ngày khác của chuyến bằng `pushReplacement` sang `/traveler/itineraries/:id`, mỗi ngày có vòng đời `ItineraryDetailPage` và `ItineraryDetailCubit` độc lập; chỉ cần bổ sung header chuyến + thanh tab Ngày 1…N vào màn hiện có mà **không cần tái cấu trúc lớn tách `ItineraryDayBody`**.
- **Danh sách lịch (`ItineraryListRepository.listMine`):**
  - `MyTripsCubit` (dùng cho `MyTripsPage` và `TravelerHomeDashboardView`) → gọi `groupTrips: true`.
  - `ItineraryShareCubit` (`ItinerarySharePicker`) và `AddPoiToItineraryUseCase` (`AddPoiToItineraryDialog`) thao tác theo từng ngày → giữ mặc định `groupTrips: false`.
- **Nơi ở (`lodgingPoiId`):**
  - `StayRepository.catalog` (`GET /api/v1/stays`) lọc đúng các POI lưu trú đang `Active` thuộc `PlanningPoiEligibility.AccommodationPoiIds`.

---

## 2. Cờ bật/tắt tính năng

- Thêm cờ build-time trong `AppConfig`:
  - `--dart-define=MULTI_DAY_TRIPS_ENABLED` (`bool.fromEnvironment('MULTI_DAY_TRIPS_ENABLED', defaultValue: false)`), mặc định **`false`**.
- **Khi cờ = `false`:**
  - Form `CreateItineraryPage` ẩn hoàn toàn lựa chọn 2–4 ngày và các trường riêng của chuyến nhiều ngày; giữ nguyên 100% giao diện và hành vi lập lịch 1 ngày.
  - **Màn xem chuyến** (header chuyến + tab Ngày 1…N trong `/traveler/itineraries/:itineraryId` khi `tripId != null`) và **danh sách `groupTrips=true`** **luôn bật**.
- **Khi cờ = `true`:**
  - Hiện lựa chọn 1–4 ngày trên `CreateItineraryPage`.
  - Nếu BE vẫn đang tắt `Trips__Enabled` (`POST /api/v1/trips` trả `404`), hiển thị thông báo tiếng Việt rõ ràng: *"Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống."*

---

## 3. Hành vi & Giao diện chi tiết

### 3.1. Domain & Data Layer (`lib/features/traveler/`)

1. **Mở rộng thực thể/model hiện có (tương thích ngược, nullable):**
   - `ItinerarySummary` & `ItinerarySummaryPageModel`: thêm `tripId` (`int?`), `dayNo` (`int?`), `dayCount` (`int?`).
   - `ItineraryDetail` & `ItineraryDetailModel`: thêm `tripId` (`int?`), `dayNo` (`int?`), `dayCount` (`int?`), giữ nguyên `withItems(...)` và `props`.
   - `ItineraryListRepository.listMine({int page = 1, int pageSize = 20, bool groupTrips = false})`: chỉ gửi query `groupTrips: true` khi `groupTrips == true`.
2. **Thực thể, model & repository mới cho chuyến nhiều ngày:**
   - Domain entities (`lib/features/traveler/domain/entities/multi_day_trip.dart`):
     - `MultiDayTrip`: `tripId`, `title`, `startDate`, `dayCount`, `timeZoneId`, `budgetVnd`, `lodging` (`TripPlace?`), `days` (`List<TripDaySummary>`), `unplacedPlaces` (`List<TripPlace>`).
     - `TripDaySummary`: `dayNo`, `date`, `itineraryId`, `schedulingRequestId`, `status`, `validFrom`, `validTo`, `lateMinutes`, `totalEstimatedCost`, `stopCount`.
     - `TripPlace`: `poiId`, `name`.
     - `CreateTripRequest` & `TripDayHours` (`startTime`, `endTime` định dạng `"HH:mm"`).
   - Domain contract `TripRepository`:
     - `Future<MultiDayTrip> createTrip({required CreateTripRequest request, required String idempotencyKey})`
     - `Future<MultiDayTrip> getTrip(int tripId)`
   - Data implementation (triển khai trong `ItineraryRepositoryImpl` và đăng ký `TripRepository` qua `service_locator.dart`, dùng chung `DioClient`):
     - `POST /api/v1/trips`: gửi header `Idempotency-Key: <uuid>`, `receiveTimeout: const Duration(seconds: 120)`.
     - `GET /api/v1/trips/{tripId}`: parse `TripResponse` qua `MultiDayTripModel` → entity `MultiDayTrip`.

### 3.2. Form tạo chuyến (`CreateItineraryPage` + `CreateItineraryCubit`)

- Khi `multiDayTripsEnabled == true`, hiển thị bộ chọn số ngày **`1 ngày` / `2 ngày` / `3 ngày` / `4 ngày`** (mặc định `1 ngày`).
- **Chế độ `1 ngày`:** Giữ nguyên 100% hành vi, validation, preview feasibility + `InfeasibleScheduleDialog` khi `422`, và gọi `POST /api/v1/scheduling-requests`.
- **Giảm số ngày (4→3, 4→2, 3→2, về 1):**
  - Nếu số lượng điểm bắt buộc (`mandatoryPois`) vượt quá `6 × số ngày` mới → **cắt bớt** xuống đúng giới hạn mới, **ưu tiên giữ điểm khám phá chính (`explorationPoi`)**, và **báo cho khách** (thông báo rõ số điểm giữ lại / bị bỏ bớt).
- **Chế độ `2–4 ngày`:**
  - **Tiêu đề chuyến** (tùy chọn, tối đa 200 ký tự).
  - **Ngày bắt đầu (`startDate`):** `YYYY-MM-DD`; Ngày 1 theo `startTime` của Ngày 1 không ở quá khứ tính theo múi giờ `Asia/Ho_Chi_Minh`.
  - **Giờ từng ngày (`days`, 2–4 mục):** mặc định mỗi ngày `08:00–20:00`, chỉnh riêng được từng ngày; mỗi ngày từ **1 đến 16 giờ** và **kết thúc trong cùng ngày** (`endTime > startTime`).
  - **Nơi ở (`lodgingPoiId`, tùy chọn):** chọn 1 cơ sở lưu trú qua bottom sheet tìm từ `StayRepository.catalog` (có nút bỏ chọn; chặn trùng với `mandatoryPoiIds`; nếu mở form từ `initialStay` thì gợi ý điền sẵn làm nơi ở khi chuyển sang 2–4 ngày). Hiển thị dòng mô tả ngắn quy tắc đi/về: Ngày 1 từ Điểm xuất phát → Nơi ở; ngày giữa Nơi ở → Nơi ở; ngày cuối Nơi ở → Điểm kết thúc (hoặc Điểm xuất phát).
  - **Điểm nhất định ghé (`mandatoryPoiIds`):** giới hạn động **`6 × số ngày`** (12 / 18 / 24 điểm), distinct, không chứa `lodgingPoiId`. Mở rộng `PlanningPoiSelection` nhận `maxMandatoryPois` (mặc định `6`).
  - **Ngân sách (`budgetVnd`, tùy chọn):** nhãn/gợi ý ghi rõ là **ngân sách cho cả chuyến**.
  - **Các tùy chọn khác:** phương tiện (`transportMode`), nhịp độ nghỉ (`restPreference`), nghỉ trưa (`lunchBreak`), bán kính (`searchRadiusKm`), điểm kết thúc ngày cuối (`endPoiId`, tùy chọn — để trống thì ngày cuối quay về điểm xuất phát) giữ nhất quán như hiện có.
  - **`Idempotency-Key` & Retry:**
    - Sinh UUID v4 gắn theo payload `CreateTripRequest`.
    - Khi lỗi `503` (`routing_provider_unavailable`, `generation_temporarily_unavailable`, `generation_timeout`, `generation_rate_limiter_unavailable`), `409 planning.generation_contended` hoặc lỗi mạng/timeout → **giữ nguyên key** nếu người dùng bấm thử lại mà không sửa form.
    - Khi payload thay đổi hoặc gặp `409 planning.idempotency_key_payload_mismatch` → **tạo key mới**.
  - **Lỗi `422` của chuyến nhiều ngày:** không gọi `/preview` và **không mở `InfeasibleScheduleDialog`**; hiển thị thông báo lỗi tiếng Việt trực tiếp trên form (nêu rõ `Ngày n` nếu có `dayNo`).
  - **Rate limit `429`:** đọc `Retry-After` (header) hoặc `retryAfterSeconds` (body), hiện thông báo tiếng Việt có số giây chờ và đếm ngược khóa nút gửi trong thời gian chờ.
  - **Lưu nháp (`CreateItineraryDraftStore`):** mở rộng schema lưu nháp an toàn, tương thích ngược với dữ liệu nháp 1 ngày cũ.
  - **Sau khi tạo thành công (`201`):** điều hướng tới `AppRoutes.itineraryDetailPath(trip.days.first.itineraryId)` kèm `MultiDayTrip` qua `ItineraryDetailRouteExtra`.

### 3.3. Màn xem chuyến nhiều ngày trên `/traveler/itineraries/:itineraryId` (`ItineraryDetailPage`)

- **Không thêm route `/traveler/trips/:tripId` và không tạo `TripDetailPage`.** Mọi lối vào đều đi qua `/traveler/itineraries/:itineraryId`.
- **Truyền `extra` an toàn (`ItineraryDetailRouteExtra`):**
  - `extra` hiện đang được dùng cho `PendingExplanation`. Đóng gói trong `ItineraryDetailRouteExtra({PendingExplanation? pendingExplanation, MultiDayTrip? initialTrip})` và giữ tương thích ngược khi caller truyền trực tiếp `PendingExplanation` hoặc `MultiDayTrip`.
  - Trên `GoRoute` của `AppRoutes.itineraryDetail`, gắn `key: ValueKey('itinerary-detail-$itineraryId')` cho `BlocProvider` để đảm bảo mỗi `itineraryId` luôn có `ItineraryDetailCubit` và `State` mới sạch.
- **Khi `detail.tripId == null` (lịch 1 ngày):**
  - Không gọi `GET /api/v1/trips/{tripId}`. Giao diện và hành vi giữ nguyên 100%, kể cả nút `"Tạo nhóm du lịch"`.
- **Khi `detail.tripId != null` (thuộc chuyến nhiều ngày):**
  - Tự động tải `GET /api/v1/trips/{tripId}` nếu chưa có `initialTrip` hợp lệ từ `extra` (hoặc tải lại sau khi chấp nhận / sửa / tạo lại ngày).
  - **Fallback an toàn khi tải chuyến lỗi:**
    - Nếu `403 trip.access_denied` hoặc `404 trip.not_found` (VD: thành viên nhóm chỉ được xem 1 ngày): không làm hỏng màn chi tiết ngày; ẩn header/tab chuyến.
    - Nếu lỗi mạng/server tạm thời: hiện banner nhẹ có nút `"Thử lại"` để tải lại thông tin chuyến.
  - **Header chuyến & Thanh tab Ngày 1…N (chèn ngay đầu danh sách của `ItineraryDetailPage`):**
    - Tiêu đề chuyến, khoảng ngày (`dd/MM – dd/MM`), số ngày, tên nơi ở (nếu có), ngân sách cả chuyến / tổng chi phí ước tính.
    - **Banner `unplacedPlaces`:** khi danh sách khác rỗng, liệt kê rõ tên từng địa điểm khách đã chọn nhưng chưa xếp được.
    - **Tab Ngày 1…N:** đánh dấu ngày đang xem (`day.dayNo == detail.dayNo` hoặc `day.itineraryId == detail.itineraryId`), hiện ngày ngắn (`dd/MM`), trạng thái gọn, và chỉ báo cảnh báo khi `day.lateMinutes > 0`.
  - **Chuyển ngày:**
    - **Không** gọi `ItineraryDetailCubit.load(day.itineraryId)` trên cùng màn (tránh trường hợp `load()` đổi `_itineraryId` ngay khi bắt đầu tải nhưng vẫn giữ `detail` cũ nếu tải lỗi).
    - **Không** dùng `context.replace` (giữ nguyên `State`).
    - Dùng **`context.pushReplacement(AppRoutes.itineraryDetailPath(day.itineraryId), extra: ItineraryDetailRouteExtra(initialTrip: _trip))`** để tạo màn mới sạch cho ngày được chọn trong khi nút Back vẫn quay thẳng về màn trước đó.
  - **Nút `"Tạo nhóm du lịch"`:** **Ẩn** hoàn toàn khi `detail.tripId != null`.
  - **Cảnh báo vượt giờ theo ngày:** ngày đang xem có `lateMinutes > 0` hiển thị rõ cảnh báo vượt giờ như hiện có (kèm chỉ báo trên tab ngày).
  - **Chấp nhận cả chuyến:**
    - Hiện nút **`Chấp nhận cả chuyến`** khi `detail.canManage && !detail.isFinished` và **hoặc** ngày đang xem là `Draft`, **hoặc** ngày đang xem đã `Active` nhưng chuyến vẫn còn ít nhất một ngày khác ở trạng thái `Draft` (`_trip.days.any((d) => d.status == 'Draft')`).
    - Khi `detail.tripId != null` mà chuyến **chưa tải xong hoặc tải lỗi** (`_tripLoading || _trip == null`), **khóa nút Chấp nhận** (`onPressed: null`).
    - Trước khi gọi `accept()`: nếu chuyến có **ngày nháp khác bị vượt giờ** (`day.dayNo != detail.dayNo && day.status == 'Draft' && day.lateMinutes > 0`), mở hộp thoại **liệt kê rõ các ngày đó kèm số phút vượt giờ** và hỏi xác nhận trước khi gọi `accept()`.
    - Gọi `POST /api/v1/itineraries/{id}/accept`; sau khi thành công, tải lại `GET /api/v1/trips/{tripId}` để cập nhật trạng thái toàn bộ các ngày.
  - **Sửa điểm & Tạo lại (`regenerate`) một ngày:**
    - Khi ngày là `Completed` hoặc `Cancelled`: `detail.canEdit == false`, không hiển thị nút tạo lại / chỉnh sửa.
    - Khi gọi tạo lại hoặc chấp nhận một ngày đã đi xong tuyến đường (`already travelled`, BE trả `422 itinerary.invalid_state`): hiển thị thông báo từ `ErrorMapper` và tự tải lại chi tiết ngày + chuyến để đồng bộ trạng thái, không để khách bấm vào ngõ cụt.
    - Sau khi `updateStops` hoặc `regenerate` thành công trên ngày thuộc chuyến: tải lại `GET /api/v1/trips/{tripId}` để cập nhật `itineraryId` mới (version mới), `lateMinutes`, `stopCount`, `totalEstimatedCost` và `unplacedPlaces`.
  - **Offline & Dẫn đường:** giữ nguyên theo từng ngày (`AppRoutes.offlinePackage(detail.itineraryId)` và `AppRoutes.activeTripLive(detail.itineraryId)`).

### 3.4. Danh sách lịch trình & Màn chọn lịch

- **`MyTripsCubit`:** gọi `listMine(..., groupTrips: true)` trong cả `load()` và `loadMore()`.
- **`MyTripsPage` & `TravelerHomeDashboardView`:**
  - Dòng thuộc chuyến nhiều ngày có `dayCount > 1`:
    - Nếu `validFrom` và `validTo` **khác ngày** (nhiều ngày thực sự): hiện badge **`N ngày`**, khoảng ngày (`dd/MM – dd/MM`), tổng số điểm dừng, trạng thái gộp.
    - Nếu `validFrom` và `validTo` **cùng một ngày** (thành viên nhóm chỉ mở được 1 ngày trong chuyến): hiện badge **`Ngày k/N`** (ví dụ `Ngày 2/4`), **không hiện `"N ngày"`**, giữ khung giờ trong ngày.
  - Bấm vào thẻ mở `AppRoutes.itineraryDetailPath(trip.itineraryId)` (cùng route cho cả lịch 1 ngày và chuyến nhiều ngày).
- **Màn chọn lịch khi thêm POI (`AddPoiToItineraryDialog`) và khi chia sẻ lịch (`ItinerarySharePicker`):**
  - Giữ `groupTrips: false` ở cả hai luồng.
  - Dòng thuộc chuyến (`tripId != null && dayNo != null && dayCount != null`) hiển thị thêm **`(Ngày k/N)`** vào tiêu đề dòng.

### 3.5. Xử lý lỗi mới (Tiếng Việt)

| HTTP | `errorCode` | Xử lý trên Mobile |
| --- | --- | --- |
| `422` | `trip.place_used_on_another_day` (`poiId`, `dayNo`) | `TripPlaceUsedOnAnotherDayFailure(poiId, dayNo)`. Hiện `"<Tên điểm> đã có trong Ngày <dayNo> của chuyến đi này."` (fallback: `"Địa điểm này đã có trong Ngày <dayNo> của chuyến đi này."`). Không lưu thay đổi. |
| `422` | `planning.constraints_infeasible` (kèm `dayNo` nếu có) | Trích `dayNo` từ root hoặc `extensions`; nếu có `dayNo`, nêu rõ `"Ngày <dayNo>"` không xếp được kèm hướng dẫn điều chỉnh. Không mở `InfeasibleScheduleDialog` cho chuyến nhiều ngày. |
| `422` | `trip.lodging_unavailable` | `"Nơi ở đã chọn không còn khả dụng hoặc trùng với điểm tham quan. Vui lòng chọn nơi ở khác."` |
| `422` | `itinerary.invalid_state` | **Giữ nguyên câu hiện có trong `ErrorMapper`**: `"Lịch trình này đã kết thúc hoặc bị hủy và không thể chỉnh sửa thêm."` (vì lịch 1 ngày cũng dùng mã này). |
| `429` | `planning.generation_rate_limited`, `planning.generation_cooldown` | Đọc `Retry-After` (header) hoặc `retryAfterSeconds` (body) vào `RateLimitFailure(retryAfterSeconds: ...)`. Hiện số giây chờ bằng tiếng Việt và đếm ngược khóa nút gửi. |
| `409` | `planning.generation_contended` | Giữ nguyên `Idempotency-Key`, báo `"Hệ thống đang bận, vui lòng thử lại sau giây lát."` |
| `409` | `planning.idempotency_key_payload_mismatch` | Tạo mới `Idempotency-Key`, báo xung đột dữ liệu và mời thử lại. |
| `503` | `planning.routing_provider_unavailable`, `planning.generation_temporarily_unavailable`, `planning.generation_timeout`, `planning.generation_rate_limiter_unavailable` | Giữ nguyên `Idempotency-Key` để bấm thử lại gửi đúng key đó; hiện thông báo tiếng Việt thân thiện. |
| `404` | *(trống, trên `POST /api/v1/trips`)* | `"Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống."` |
| `403` / `404` | `trip.access_denied`, `trip.not_found` | Trên `GET /trips/{id}`: fallback êm trên màn chi tiết ngày khi thành viên chỉ xem được 1 ngày. |

---

## 4. Ngoài phạm vi (Không làm)

- Nhóm du lịch cho cả chuyến (chờ BE 4).
- Chuyển điểm giữa các ngày, thêm hoặc bớt ngày sau khi tạo, xóa cả chuyến.
- Gợi ý khách sạn, chia sẻ hoặc đánh giá cả chuyến.
- Route `/traveler/trips/:tripId` và `TripDetailPage` riêng.
- Đổi hành vi lịch 1 ngày hoặc sửa code `Capstone_BE`.

---

## 5. Tiêu chí nghiệm thu & Kiểm tra bắt buộc

- Unit / Bloc / Widget tests viết theo TDD từng task với dữ liệu giả bám sát hợp đồng API, bao phủ toàn bộ quy tắc mục 2–3 và regression lịch 1 ngày.
- Trước khi báo hoàn thành phải pass đầy đủ:
  - `flutter pub get`
  - `dart format --set-exit-if-changed .`
  - `flutter analyze`
  - `flutter test`
