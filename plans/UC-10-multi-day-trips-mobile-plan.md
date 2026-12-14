# UC-10 Chuyến nhiều ngày (2–4 ngày) — Mobile Implementation Plan

**Goal:** Triển khai đầy đủ UC-10 chuyến nhiều ngày (2–4 ngày) trên `Capstone_Mobile` theo đúng hợp đồng API Backend (`origin/develop` `71f47587`) và Spec đã duyệt (`specs/UC-10-multi-day-trips-mobile-spec.md`).

**Architecture:** Clean Architecture theo feature (`lib/features/traveler/`), `flutter_bloc` (Cubit), `go_router`, `get_it`, `DioClient` chung. Không thêm route mới cho chuyến: `/traveler/itineraries/:itineraryId` (`ItineraryDetailPage`) tự hiển thị header chuyến + thanh tab Ngày 1…N khi `tripId != null`, chuyển ngày bằng `pushReplacement` kèm `ItineraryDetailRouteExtra`.

**Spec:** `specs/UC-10-multi-day-trips-mobile-spec.md`
**Branch / Worktree:** `feature/uc10-multi-day-trips-mobile` (`D:/Capstone_Project_Production/_wt/Capstone_Mobile_uc10_multiday`, tách từ `origin/develop` `8bc4aec`).

## Global Constraints
- Trước Task 1: chạy đủ `flutter test` toàn repo một lần trên baseline sạch.
- Cờ `--dart-define=MULTI_DAY_TRIPS_ENABLED` mặc định `false` (ẩn lối tạo 2–4 ngày); màn xem chuyến và `groupTrips=true` luôn bật.
- Lịch 1 ngày giữ nguyên 100% hành vi.
- Giữ nguyên câu lỗi `itinerary.invalid_state` hiện có trong `ErrorMapper`.
- Chuyển ngày dùng `context.pushReplacement` (không dùng `cubit.load(day.itineraryId)` và không dùng `context.replace`).
- `initialTrip` chỉ dùng để vẽ lần đầu; màn chi tiết mới **luôn tải lại `GET /trips/{tripId}`** và khóa nút chấp nhận cho tới khi xong.
- Khóa nút chấp nhận khi `_tripLoading || _trip == null || _tripError != null` (kể cả khi tải lại lỗi mà `_trip` cũ vẫn còn; vẫn giữ header/tab cũ và hiện nút thử lại).
- TDD từng task (Red → Green → Refactor), review giữa các task, commit từng task (không thêm dòng ghi công AI). Không push, không mở PR, không merge khi chưa được duyệt.
- Không sửa `Capstone_BE`. Không commit secrets hay `.env`.

## Review Focus (Điểm trọng yếu cần kiểm tra kỹ sau mỗi task)
1. **Task 1:** `itinerary.invalid_state` giữ nguyên nguyên văn; `429` đọc cả header `Retry-After` lẫn body `retryAfterSeconds`; `dayNo` và `poiId` đọc được cả root lẫn `extensions`.
2. **Task 3:** `POST /api/v1/trips` đặt `receiveTimeout: 120s`, gửi `Idempotency-Key`; `listMine` chỉ gửi `groupTrips=true` khi caller bật (không ảnh hưởng `ItineraryShareCubit` và `AddPoiToItineraryUseCase`).
3. **Task 4 & 7:** Giảm số ngày (4→3, 4→2, 3→2, →1) cắt bớt `mandatoryPois` khi vượt `6 × số ngày`, ưu tiên giữ `explorationPoi` và thông báo cho khách; `CreateItineraryPage` ghi và khôi phục `dayCount`, tiêu đề, giờ từng ngày, nơi ở; khi cờ tắt, bản nháp nhiều ngày phải về 1 ngày; lỗi `422` nhiều ngày không mở `InfeasibleScheduleDialog`.
4. **Task 6:** `ItineraryDetailRouteExtra` được tạo và nối vào `AppRouter` trước `CreateItineraryPage`, tương thích ngược với `PendingExplanation`.
5. **Task 8:** Dòng `dayCount > 1` cùng ngày (`sameTripDay(validFrom, validTo)`) hiện `Ngày k/N`, không hiện `N ngày`; màn chọn lịch thêm POI và chia sẻ lịch ghi thêm `(Ngày k/N)`.
6. **Task 9:** `initialTrip` chỉ vẽ lần đầu — màn mới luôn gọi `GET /trips/{tripId}` và khóa nút chấp nhận tới khi xong; tải lại lỗi khi `_trip` cũ còn vẫn khóa nút chấp nhận, giữ header/tab cũ và hiện nút thử lại; chuyển tab dùng `pushReplacement`; ẩn `"Tạo nhóm du lịch"` khi `tripId != null`; chấp nhận cả chuyến hỏi xác nhận khi ngày nháp khác có `lateMinutes > 0`, vẫn hiện nút khi ngày đang xem `Active` mà ngày khác còn `Draft`.

---

### Baseline Check (Trước Task 1)
- [ ] Chạy đầy đủ `flutter test` toàn repo trên baseline sạch (`origin/develop` `8bc4aec`), ghi nhận kết quả trước khi viết code Task 1.

---

### Task 1: Cờ `AppConfig.multiDayTripsEnabled` và ánh xạ lỗi mới (`Failure`, `ErrorMapper`)
**Files:**
- Modify `lib/app/config/app_config.dart`
- Modify `lib/core/error/failures.dart`
- Modify `lib/core/error/error_mapper.dart`
- Test: `test/app/config/app_config_test.dart`, `test/core/error/error_mapper_test.dart`

**Produces:**
- `AppConfig.multiDayTripsEnabled` (`bool`, mặc định `false`, đọc từ `bool.fromEnvironment('MULTI_DAY_TRIPS_ENABLED')`).
- `RateLimitFailure([String message, int? retryAfterSeconds])` (tương thích ngược).
- `TripPlaceUsedOnAnotherDayFailure({int? poiId, int? dayNo})`.
- `ConstraintFailure` hỗ trợ thêm `int? dayNo` và `bool isInvalidState` (constructor `const` tương thích ngược).
- `ErrorMapper`:
  - `429`: đọc header `Retry-After` hoặc `retryAfterSeconds` trong body/extensions → `RateLimitFailure` có `retryAfterSeconds` và thông báo tiếng Việt kèm số giây.
  - `422 trip.place_used_on_another_day`: trích `poiId`, `dayNo` (root hoặc `extensions`).
  - `422 planning.constraints_infeasible` / `itinerary.constraints_infeasible`: trích `dayNo` nếu có, tạo thông báo tiếng Việt nêu rõ `Ngày <dayNo>`.
  - `422 trip.lodging_unavailable`: thông báo tiếng Việt về nơi ở không khả dụng/trùng điểm tham quan.
  - `422 itinerary.invalid_state`: **giữ nguyên câu hiện có** (`'Lịch trình này đã kết thúc hoặc bị hủy và không thể chỉnh sửa thêm.'`) và gắn cờ `isInvalidState: true`.
  - `403 trip.access_denied`, `404 trip.not_found`, `409 planning.idempotency_key_payload_mismatch`, `503` các mã `planning.*`.

- [ ] Viết test trước cho `AppConfig.multiDayTripsEnabled` và tất cả mã lỗi mới + `Retry-After` + giữ nguyên `itinerary.invalid_state`. Chạy `flutter test` → FAIL.
- [ ] Cài đặt tối thiểu để test PASS.
- [ ] Chạy `flutter test test/app/config/app_config_test.dart test/core/error/error_mapper_test.dart` và `flutter analyze`. Commit Task 1.

---

### Task 2: Domain Entities & Data Models cho chuyến nhiều ngày và trường `tripId`/`dayNo`/`dayCount`
**Files:**
- Modify `lib/features/traveler/domain/entities/itinerary_summary.dart`
- Modify `lib/features/traveler/data/models/itinerary_summary_model.dart`
- Modify `lib/features/traveler/domain/entities/itinerary_detail.dart`
- Modify `lib/features/traveler/data/models/itinerary_detail_model.dart`
- Create `lib/features/traveler/domain/entities/multi_day_trip.dart`
- Create `lib/features/traveler/data/models/multi_day_trip_model.dart`
- Test: `test/features/traveler/data/models/itinerary_summary_model_test.dart`, `test/features/traveler/data/models/itinerary_detail_model_test.dart`, `test/features/traveler/data/models/multi_day_trip_model_test.dart`, `test/features/traveler/domain/entities/multi_day_trip_test.dart`

**Produces:**
- `ItinerarySummary` và `ItineraryDetail` có thêm `tripId`, `dayNo`, `dayCount` (nullable, trong `props` và `withItems`).
- `MultiDayTrip`, `TripDaySummary`, `TripPlace`, `TripDayHours`, `CreateTripRequest` (kèm `toJson()` đúng hợp đồng API: `startDate` dạng `YYYY-MM-DD`, `days` dạng `[{startTime, endTime}]`, `mandatoryPoiIds` normalized distinct, `startLocationName` trimmed ≤ 200, `title` trimmed ≤ 200).
- `MultiDayTripModel.fromJson` parse chặt chẽ `TripResponse` JSON.

- [ ] Viết unit tests cho parsing có/thiếu `tripId`/`dayNo`/`dayCount`, `MultiDayTripModel.fromJson`, và `CreateTripRequest.toJson()`. Chạy test → FAIL.
- [ ] Cài đặt entities & models. Chạy test → PASS. Commit Task 2.

---

### Task 3: `TripRepository`, `ItineraryListRepository(groupTrips)`, `ItineraryRepositoryImpl` & DI
**Files:**
- Create `lib/features/traveler/domain/repositories/trip_repository.dart`
- Modify `lib/features/traveler/domain/repositories/itinerary_list_repository.dart`
- Modify `lib/features/traveler/data/repositories/itinerary_repository_impl.dart`
- Modify `lib/core/di/service_locator.dart`
- Test: `test/features/traveler/data/repositories/itinerary_repository_impl_test.dart`

**Produces:**
- `TripRepository` contract (`createTrip`, `getTrip`).
- `ItineraryListRepository.listMine({int page = 1, int pageSize = 20, bool groupTrips = false})`.
- `ItineraryRepositoryImpl` triển khai `TripRepository`:
  - `POST /api/v1/trips` với `Idempotency-Key` và `receiveTimeout: Duration(seconds: 120)`.
  - `404` không có `errorCode` trên `POST /api/v1/trips` → `NotFoundFailure('Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống.')`.
  - `409 planning.generation_contended` → `RateLimitFailure('Hệ thống đang bận, vui lòng thử lại sau giây lát.')`.
  - `429` trên `POST /api/v1/trips` → đi qua `ErrorMapper.toFailure` giữ nguyên `retryAfterSeconds`.
  - `GET /api/v1/trips/{tripId}` → `MultiDayTrip`.
  - `listMine`: chỉ thêm `'groupTrips': true` khi `groupTrips == true`.
  - Lời gọi tạo lịch 1 ngày `generate(...)` giữ nguyên hành vi.
- Đăng ký `TripRepository` trong `service_locator.dart`.

- [ ] Viết test với mocked Dio adapter kiểm tra URL, headers, `receiveTimeout == 120s`, query `groupTrips`, mapping lỗi 404/409/422/429/503, và không đổi hành vi `generate()`. Chạy test → FAIL.
- [ ] Cài đặt và đăng ký DI. Chạy test → PASS. Commit Task 3.

---

### Task 4: Giới hạn điểm động + cắt bớt (`PlanningPoiSelection`) & Lưu nháp (`CreateItineraryDraftStore`)
**Files:**
- Modify `lib/features/traveler/presentation/helpers/planning_poi_selection.dart`
- Modify `lib/features/traveler/presentation/helpers/create_itinerary_draft_store.dart`
- Test: `test/features/traveler/presentation/helpers/planning_poi_selection_test.dart`, `test/features/traveler/presentation/helpers/create_itinerary_draft_store_test.dart`

**Produces:**
- `PlanningPoiSelection` nhận `int maxMandatoryPois = 6` (hỗ trợ 6 / 12 / 18 / 24 theo số ngày).
- `({PlanningPoiSelection selection, int droppedCount}) withMaxMandatoryPois(int newMax)`: khi giảm số ngày và `mandatoryPois.length > newMax`, cắt bớt xuống `newMax`, **ưu tiên giữ `explorationPoi`** (kể cả khi `explorationPoi` không nằm ở đầu danh sách), giữ nguyên thứ tự tương đối các điểm còn lại, và trả về `droppedCount`.
- `CreateItineraryDraftStore` hỗ trợ lưu/khôi phục thêm `dayCount`, `tripTitle`, `dayHours`, `lodgingPoi` với giá trị mặc định an toàn cho draft v1 cũ (1 ngày).

- [ ] Viết unit tests cho cắt bớt khi giảm 4→3, 4→2, 3→2, →1 (kiểm tra ưu tiên giữ `explorationPoi` và `droppedCount`), và tương thích ngược `CreateItineraryDraftStore`. Chạy test → FAIL.
- [ ] Cài đặt. Chạy test → PASS. Commit Task 4.

---

### Task 5: `CreateItineraryCubit` cho chuyến nhiều ngày (Idempotency Retry, 429 Countdown, 422 không preview)
**Files:**
- Modify `lib/features/traveler/presentation/cubit/create_itinerary_state.dart`
- Modify `lib/features/traveler/presentation/cubit/create_itinerary_cubit.dart`
- Test: `test/features/traveler/presentation/cubit/create_itinerary_cubit_test.dart`

**Produces:**
- `CreateItineraryState`: thêm `MultiDayTrip? tripResult`, `bool isMultiDayFailure = false`, `int? retryAfterSeconds`.
- `CreateItineraryCubit`:
  - Nhận thêm optional `TripRepository? tripRepository` (mặc định dùng `repository` nếu là `TripRepository`).
  - Thêm `Future<void> generateTrip(CreateTripRequest request)`:
    - Giữ nguyên `Idempotency-Key` khi retry cùng request sau `503`, `409 planning.generation_contended` hoặc `NetworkFailure`.
    - Đổi key mới khi request thay đổi hoặc gặp `409 planning.idempotency_key_payload_mismatch`.
    - Khi lỗi `422` (`ConstraintFailure`): **không gọi `previewPlan`**, emit failure với `isConstraintFailure: false` (`isMultiDayFailure: true`) để UI không mở `InfeasibleScheduleDialog`.
    - Khi lỗi `429` (`RateLimitFailure` có `retryAfterSeconds`): chạy bộ đếm ngược mỗi giây, emit `retryAfterSeconds` giảm dần về `0` và hủy timer trong `close()`.
  - `generate(ItineraryGenerationRequest)` (1 ngày) giữ nguyên 100%.

- [ ] Viết bloc/cubit tests (gồm `fakeAsync` cho đếm ngược `429`, retry `503`/`409 contended` giữ đúng key, đổi payload đổi key, `422` không gọi preview, single-day regression). Chạy test → FAIL.
- [ ] Cài đặt. Chạy test → PASS. Commit Task 5.

---

### Task 6: `ItineraryDetailRouteExtra` và nối `AppRouter` (trước Task 7)
**Files:**
- Create `lib/features/traveler/presentation/helpers/itinerary_detail_route_extra.dart`
- Modify `lib/features/traveler/presentation/pages/itinerary_detail_page.dart` (thêm constructor params tùy chọn `tripRepository`, `initialTrip` để `AppRouter` truyền được ngay, chưa đổi UI)
- Modify `lib/app/router/app_router.dart`
- Test: `test/features/traveler/presentation/helpers/itinerary_detail_route_extra_test.dart`

**Produces:**
- `ItineraryDetailRouteExtra({PendingExplanation? pendingExplanation, MultiDayTrip? initialTrip})` với các extractor tương thích ngược:
  - `pendingExplanationFrom(Object? extra, int itineraryId)` hỗ trợ cả `PendingExplanation` trực tiếp lẫn `ItineraryDetailRouteExtra`.
  - `initialTripFrom(Object? extra, int itineraryId)` hỗ trợ cả `MultiDayTrip` trực tiếp lẫn `ItineraryDetailRouteExtra` (chỉ nhận nếu `trip.days` chứa `itineraryId`).
- `app_router.dart`:
  - Trên `AppRoutes.itineraryDetail`: gắn `key: ValueKey('itinerary-detail-$itineraryId')` cho `BlocProvider`, trích `pendingExplanation` và `initialTrip` từ `ItineraryDetailRouteExtra`, truyền `tripRepository: locateOptional<TripRepository>()` và `initialTrip: initialTrip` cho `ItineraryDetailPage`.
  - Trên `_createItineraryPage`: truyền `tripRepository: locateOptional<TripRepository>()` cho `CreateItineraryCubit`, và `stayRepository: locateOptional<StayRepository>()` + `multiDayTripsEnabled: locateOptional<AppConfig>()?.multiDayTripsEnabled ?? false` cho `CreateItineraryPage` (giữ default an toàn cho tests hiện có).

- [ ] Viết unit tests cho `ItineraryDetailRouteExtra` (raw `PendingExplanation`, raw `MultiDayTrip`, wrapped extra, khác `itineraryId` bị bỏ qua). Chạy test → FAIL.
- [ ] Cài đặt & nối `AppRouter`. Chạy test → PASS. Commit Task 6.

---

### Task 7: Form tạo chuyến nhiều ngày & khôi phục bản nháp trên `CreateItineraryPage`
**Files:**
- Create `lib/features/traveler/presentation/widgets/lodging_picker_sheet.dart` (tìm & chọn nơi ở từ `StayRepository.catalog`)
- Create `lib/features/traveler/presentation/widgets/multi_day_schedule_section.dart` (chọn 1–4 ngày, tiêu đề tùy chọn, giờ từng ngày 08:00–20:00, kiểm tra 1–16 giờ trong cùng ngày)
- Modify `lib/features/traveler/presentation/pages/create_itinerary_page.dart`
- Test: `test/features/traveler/presentation/pages/create_itinerary_page_test.dart`

**Produces:**
- **Bản nháp form (`CreateItineraryDraftStore`):**
  - `CreateItineraryPage` ghi và khôi phục đầy đủ `dayCount`, `tripTitle`, `dayHours`, `lodgingPoi`.
  - **Khi `multiDayTripsEnabled == false`:** nếu bản nháp lưu trước đó có `dayCount > 1`, khôi phục về **1 ngày** (`dayCount = 1`, áp giới hạn 6 điểm bắt buộc, ẩn trường nhiều ngày) mà không làm vỡ form.
- Khi `multiDayTripsEnabled == false`: ẩn hoàn toàn bộ chọn số ngày & mọi trường nhiều ngày; hành vi 1 ngày y nguyên.
- Khi `multiDayTripsEnabled == true`:
  - Bộ chọn `1 ngày / 2 ngày / 3 ngày / 4 ngày`.
  - Giảm số ngày → gọi `withMaxMandatoryPois(6 * nextDays)`, nếu `droppedCount > 0` hiện SnackBar thông báo rõ cho khách.
  - Chế độ 2–4 ngày: tiêu đề (≤ 200 ký tự), ngày bắt đầu + giờ từng ngày (mặc định `08:00–20:00`, 1–16 giờ trong cùng ngày, Ngày 1 không ở quá khứ theo `Asia/Ho_Chi_Minh`), chọn/xóa nơi ở (loại trùng `mandatoryPoiIds`, điền sẵn từ `initialStay` nếu có), mô tả tuyến đi/về theo ngày, nhãn ngân sách cả chuyến, giới hạn `6 × số ngày` điểm bắt buộc.
  - Lỗi `422` của chuyến nhiều ngày chỉ hiện `AppAlert` trên form, **không mở `InfeasibleScheduleDialog`**.
  - `429` khóa nút tạo kèm đếm ngược giây.
  - Thành công (`201`) → `context.push(AppRoutes.itineraryDetailPath(trip.days.first.itineraryId), extra: ItineraryDetailRouteExtra(initialTrip: trip))`.

- [ ] Viết widget tests cho:
  - Cờ tắt (1 ngày nguyên vẹn) & **khôi phục bản nháp nhiều ngày khi cờ tắt phải về 1 ngày**.
  - Cờ bật: **ghi và khôi phục bản nháp nhiều ngày (`dayCount`, tiêu đề, giờ từng ngày, nơi ở)**; chọn 2–4 ngày, sửa giờ từng ngày, validate cùng ngày & 1–16h, chọn nơi ở, giảm số ngày cắt điểm ưu tiên điểm khám phá chính + hiện thông báo, lỗi 422 không mở `InfeasibleScheduleDialog`, đếm ngược 429, submit thành công điều hướng đúng với `ItineraryDetailRouteExtra`.
- [ ] Chạy test → FAIL. Cài đặt → PASS. Commit Task 7.

---

### Task 8: Danh sách `groupTrips=true` (`MyTripsPage`, Home) và nhãn `(Ngày k/N)` trên màn chọn lịch
**Files:**
- Modify `lib/features/traveler/presentation/helpers/itinerary_text.dart`
- Modify `lib/features/traveler/presentation/cubit/my_trips_cubit.dart`
- Modify `lib/features/traveler/presentation/pages/my_trips_page.dart`
- Modify `lib/features/traveler/presentation/widgets/traveler_home_dashboard_view.dart`
- Modify `lib/features/poi/presentation/widgets/add_poi_to_itinerary_dialog.dart`
- Modify `lib/features/messaging/presentation/widgets/itinerary_share_sheet.dart`
- Test: `test/features/traveler/presentation/helpers/itinerary_text_test.dart`, `test/features/traveler/presentation/cubit/my_trips_cubit_test.dart`, `test/features/traveler/presentation/pages/my_trips_page_test.dart`, `test/features/poi/presentation/widgets/add_poi_to_itinerary_dialog_test.dart`, `test/features/messaging/presentation/widgets/itinerary_share_sheet_test.dart`

**Produces:**
- Helpers thuần trong `itinerary_text.dart`:
  - `isMultiDayGroupedSpan(ItinerarySummary)` (`dayCount > 1` và `validFrom`/`validTo` khác ngày theo `sameTripDay`).
  - `isSingleDayTripSlice(ItinerarySummary)` (`dayCount > 1`, `dayNo != null`, và `validFrom`/`validTo` cùng ngày).
  - `formatTripDateRange(DateTime from, DateTime to)`.
  - `formatItineraryPickerTitle(ItinerarySummary)` → thêm ` (Ngày k/N)` khi `tripId != null && dayNo != null && dayCount != null`.
- `MyTripsCubit`: gọi `listMine(..., groupTrips: true)`.
- `MyTripsPage` & `TravelerHomeDashboardView`:
  - Chuyến nhiều ngày thực sự → badge `N ngày`, khoảng ngày `dd/MM – dd/MM`, tổng `stopCount` điểm.
  - Dòng `dayCount > 1` nhưng `validFrom`/`validTo` cùng một ngày → badge `Ngày k/N`, **không hiện `N ngày`**.
  - Chạm vào thẻ mở `AppRoutes.itineraryDetailPath(trip.itineraryId)`.
- `AddPoiToItineraryDialog` & `ItinerarySharePicker`: hiển thị thêm `(Ngày k/N)` cho dòng thuộc chuyến; giữ `groupTrips: false`.

- [ ] Viết unit/cubit/widget tests cho đủ 3 trường hợp danh sách + nhãn `(Ngày k/N)` ở dialog thêm POI và sheet chia sẻ lịch. Chạy test → FAIL.
- [ ] Cài đặt. Chạy test → PASS. Commit Task 8.

---

### Task 9: Xử lý lỗi nhiều ngày trong `ItineraryDetailCubit` + Header chuyến, Tab Ngày 1…N (`pushReplacement`), `unplacedPlaces`, `lateMinutes` & Chấp nhận cả chuyến trên `ItineraryDetailPage`
**Files:**
- Modify `lib/features/traveler/presentation/cubit/itinerary_detail_state.dart`
- Modify `lib/features/traveler/presentation/cubit/itinerary_detail_cubit.dart`
- Create `lib/features/traveler/presentation/widgets/trip_context_header.dart`
- Modify `lib/features/traveler/presentation/pages/itinerary_detail_page.dart`
- Test: `test/features/traveler/presentation/cubit/itinerary_detail_cubit_test.dart`, `test/features/traveler/presentation/pages/itinerary_detail_multi_day_test.dart`, regression `test/features/traveler/presentation/pages/itinerary_detail_page_test.dart` & `test/features/traveler/presentation/pages/itinerary_detail_draft_overflow_test.dart`

**Produces:**
- `ItineraryDetailCubit`:
  - Trong `updateStops`: khi gặp `TripPlaceUsedOnAnotherDayFailure`, tra tên điểm trong `newPlaceNames` hoặc `before.visitItems` → hiển thị `"<Tên điểm> đã có trong Ngày <dayNo> của chuyến đi này."` (fallback `"Địa điểm này đã có trong Ngày <dayNo> của chuyến đi này."`).
  - Khi `regenerate` hoặc `accept` gặp `422 itinerary.invalid_state`: giữ nguyên câu lỗi từ `ErrorMapper` và đánh dấu cần đồng bộ lại chi tiết ngày/chuyến.
  - Cho phép `accept()` khi ngày hiện tại `Active` (để chấp nhận các ngày nháp anh em trong chuyến).
- `TripContextHeader`: hiển thị tiêu đề chuyến, khoảng ngày, số ngày, nơi ở (nếu có), ngân sách/tổng chi phí, banner `unplacedPlaces`, dải tab `Ngày 1…N` có trạng thái và badge khi `day.lateMinutes > 0`, cùng banner lỗi nhẹ có nút `"Thử lại"` khi tải lại chuyến thất bại nhưng `_trip` cũ vẫn còn.
- `ItineraryDetailPage` (không tách lớn `ItineraryDayBody`):
  - **`initialTrip` chỉ dùng để vẽ lần đầu:** khi `detail.tripId != null`, màn **luôn gọi `GET /trips/{tripId}`** ngay khi tải xong ngày đầu tiên (kể cả khi đã nhận `initialTrip` từ `extra`), đặt `_tripLoading = true` và khóa nút chấp nhận cho tới khi bản mới trả về thành công.
  - **Chuyển tab ngày:** gọi `context.pushReplacement(AppRoutes.itineraryDetailPath(day.itineraryId), extra: ItineraryDetailRouteExtra(initialTrip: _trip))` (không gọi `cubit.load(day.itineraryId)`, không gọi `context.replace`).
  - **Ẩn nút `"Tạo nhóm du lịch"`** khi `detail.tripId != null` (giữ nguyên khi `tripId == null`).
  - **Nút `"Chấp nhận cả chuyến"`:**
    - Hiện khi `detail.canManage && !detail.isFinished` và (`detail.status == 'Draft'` hoặc `_trip` có ít nhất một ngày khác ở trạng thái `Draft`).
    - **Điều kiện khóa nút:** `_tripLoading || _trip == null || _tripError != null` (khi tải lại chuyến lỗi mà `_trip` cũ vẫn còn: giữ header/tab cũ, hiện nút `"Thử lại"`, và **khóa nút chấp nhận**).
    - Nếu có ngày nháp khác (`day.dayNo != detail.dayNo && day.status == 'Draft' && day.lateMinutes > 0`) → mở hộp thoại liệt kê các ngày vượt giờ đó và hỏi xác nhận trước khi gọi `cubit.accept()`.
    - Sau khi `accept()`, `regenerate()`, `updateStops()` thành công trên ngày thuộc chuyến → gọi lại `GET /api/v1/trips/{tripId}`.
  - Khi `GET /trips/{tripId}` trả `403`/`404`: fallback êm trên màn chi tiết ngày (không hiện lỗi màn hình).
  - Offline & dẫn đường giữ nguyên theo `detail.itineraryId` của ngày đang xem.
  - Lịch 1 ngày (`detail.tripId == null`) không đổi hành vi.

- [ ] Viết cubit & widget tests bao phủ đầy đủ:
  - `TripPlaceUsedOnAnotherDayFailure` (có/không tên điểm), `accept()` trên ngày `Active`, `itinerary.invalid_state`.
  - Màn nhận `initialTrip` vẫn gọi `GET /trips/{tripId}` và khóa nút chấp nhận tới khi xong (dữ liệu mới từ API quyết định hộp thoại vượt giờ).
  - **Tải lại chuyến bị lỗi khi `_trip` cũ vẫn còn:** vẫn hiển thị header/tab cũ, hiện nút `"Thử lại"`, và **khóa nút chấp nhận**; bấm `"Thử lại"` thành công thì mở khóa lại.
  - Chuyển tab qua `GoRouter` dùng `pushReplacement` (state mới & Back thoát đúng).
  - Ẩn `"Tạo nhóm du lịch"` khi `tripId != null`, giữ khi `tripId == null`.
  - Hộp xác nhận liệt kê ngày nháp khác `lateMinutes > 0`; nút chấp nhận hiện khi ngày hiện tại `Active` mà ngày khác còn `Draft`; reload sau accept/edit/regenerate; fallback `403`.
- [ ] Chạy test → FAIL. Cài đặt → PASS. Commit Task 9.

---

### Task 10: Kiểm tra toàn bộ, chạy thử bản debug trên emulator & viết kịch bản UAT Mobile
- [ ] Chạy đầy đủ kiểm tra bắt buộc trên worktree:
  - `flutter pub get` (giữ sạch `pubspec.lock`)
  - `dart format --set-exit-if-changed .`
  - `flutter analyze`
  - `flutter test`
- [ ] Build & chạy thử bản debug trên emulator với cờ tắt (`MULTI_DAY_TRIPS_ENABLED=false`) và cờ bật (`--dart-define=MULTI_DAY_TRIPS_ENABLED=true`) nếu môi trường có sẵn emulator (ghi nhận trung thực kết quả hoặc giới hạn môi trường nếu không có emulator).
- [ ] Viết kịch bản UAT Mobile (ví dụ `docs/UC-10-multi-day-trips-mobile-uat.md` hoặc trong `Handoff/` nếu cần — lưu trong repo Mobile `docs/UC-10-multi-day-trips-mobile-uat.md`), commit Task 10.
- [ ] Rà soát `git status`, `git log` (mỗi task 1 commit theo Conventional Commits, không ghi công AI, không secrets/env).
- [ ] Báo cáo đầy đủ và hỏi người dùng lựa chọn bước tiếp theo (push / mở PR / merge / giữ nhánh / UAT đọc thật `tr05`).
