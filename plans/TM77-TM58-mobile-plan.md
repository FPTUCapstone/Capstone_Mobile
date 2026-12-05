# TM-77 / TM-58 Mobile audit fixes — implementation plan

## Task 1 — P2-TM77-3: availability 404 ⇒ "service unavailable" state

Files: `lib/features/commercial_services/presentation/commercial_booking_page.dart`,
`lib/core/error/failures.dart` (read only, no change expected),
`test/features/commercial_services/commercial_booking_page_test.dart`.

1. In `_CommercialBookingPageState`, track whether the currently selected option's availability
   is unavailable (404) vs. a retryable load error. Simplest shape: let `_select` reset a
   `_optionUnavailable = false` flag, and in the `_slots` `FutureBuilder.hasError` branch check
   `snapshot.error` — if it is a `NotFoundFailure` (404) or a `ConflictFailure` whose message
   matches the "booking closed" MSG75 text, set state so the branch renders the dedicated
   message instead of the retry button.
   - Reuse the existing `AppAlert`/plain `Text` + icon pattern already in this file (see the
     `_options` FutureBuilder's `cloud_off_outlined` error branch) for visual consistency; do not
     invent a new shared widget for one screen.
   - Message: "Dịch vụ hiện không khả dụng. Vui lòng chọn dịch vụ khác." (mirrors Web's "Dịch vụ
     tạm ngừng nhận yêu cầu" framing, phrased for the 404/closed case Mobile sees here).
   - Keep the rest of the form (contact fields, submit) hidden in this state, same as Web: only
     render when `slot != null`, and `slot` stays null while unavailable.
2. No change needed to `commercial_booking_api.dart` or `ErrorMapper`: `NotFoundFailure` (404)
   and `ConflictFailure('Dịch vụ hiện không mở nhận yêu cầu.')` (MSG75) already exist and are
   exactly the two "treat as unavailable" cases from Web's `isAvailabilityUnavailableError`.
3. Any other error type (`NetworkFailure`, `ServerFailure`, etc.) keeps today's "Không tải được
   lịch · Thử lại" retry button — do not widen the unavailable branch beyond 404/MSG75.
4. Tests (`commercial_booking_page_test.dart`): add a widget test using a `_Repository` whose
   `availability` throws `NotFoundFailure()` for one option, asserting the unavailable message
   shows and the contact form / submit button are absent. Add a second case with a generic
   failure (e.g. `NetworkFailure()`) asserting the existing retry button still appears, to pin
   down the boundary.

## Task 2 — P1-TM58-1: block POI edits once Completed/Cancelled

Files: `lib/features/traveler/domain/entities/itinerary_detail.dart`,
`lib/features/traveler/presentation/pages/itinerary_detail_page.dart`,
`lib/core/error/error_mapper.dart`,
`test/features/traveler/presentation/pages/itinerary_detail_edit_test.dart` (helper),
`test/features/traveler/presentation/pages/itinerary_detail_suggestions_test.dart` (new cases).

1. `itinerary_detail.dart`: extend `canEdit` so it also requires the itinerary not be finished:
   ```dart
   static const _finishedStatuses = {'Completed', 'Cancelled'};
   bool get isFinished => _finishedStatuses.contains(status);
   bool get canEdit => canManage && !isNavigationInProgress && !isFinished;
   ```
   This one change automatically fixes every call site that already gates on `detail.canEdit`
   (header "Chỉnh sửa thứ tự"/"Tạo lại lịch trình" actions, sticky bar "Sắp xếp" button,
   `ItineraryDetailCubit.updateStops`'s own `!before.canEdit` guard) without touching them.
2. `itinerary_detail_page.dart`: `canAddFood = state.canEditNow && suggestionRepository != null`
   already derives from `canEditNow` → `detail.canEdit`, so it is fixed by step 1 too — verify,
   do not duplicate the status check here. Double check `_actionsFor` (replace/remove) also only
   depends on `state.canEditNow`, confirming no second place needs editing.
   - Grep for any other direct `canManage`-only check that bypasses `canEdit` (e.g. the
     "Tạo nhóm du lịch" button legitimately uses `canManage` alone and must stay — travel-group
     creation is not a POI edit and is out of scope).
3. `error_mapper.dart`: in `_mapDioException`, in the `statusCode == 422` branch, add a case
   for `errorCode == 'itinerary.invalid_state'` before the generic `ConstraintFailure()` fallback,
   returning e.g.
   `const ConstraintFailure('Lịch trình này đã kết thúc hoặc bị hủy và không thể chỉnh sửa thêm.')`.
   This flows through `ItineraryDetailCubit._message`'s existing
   `ConstraintFailure failure => failure.message` case with no cubit change needed.
4. Tests:
   - `itinerary_detail_edit_test.dart`: add an optional `String status = 'Draft'` parameter to
     `editablePlan(...)` and pass it through to `ItineraryDetail(status: status, ...)`.
   - `itinerary_detail_suggestions_test.dart`: add a test
     `'a finished itinerary hides add/replace/remove even when the owner can manage'` using
     `editablePlan(status: 'Completed', validTo: vn(15, 0))` (and ideally a second with
     `'Cancelled'`), asserting `find.text('Thêm quán ăn')` is absent and the stop-options menu
     (`Tùy chọn cho ...` tooltip) no longer offers "Thay địa điểm"/"Bỏ khỏi lịch" (reviews may
     still be offered, matching the existing group-member test's pattern).
   - Add a focused `error_mapper_test.dart` case (or extend an existing one if present) for
     422 `itinerary.invalid_state` → the new message. Check first whether
     `test/core/error/error_mapper_test.dart` exists; if not, check whether other features test
     `ErrorMapper` indirectly only, and add the most consistent minimal test (do not create a
     whole new error-mapper suite if the codebase tests this mapping only through feature-level
     cubit tests already).

## Verification

Run, in this worktree:
```
flutter pub get
flutter analyze
flutter test
```
Report results honestly, including anything skipped. No `dart format --set-exit-if-changed .`
skip unless environment-limited — run it too since AGENTS.md requires it. No commit, push, PR.
