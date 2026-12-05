# TM-77 / TM-58 Mobile audit fixes (P2-TM77-3, P1-TM58-1)

Source: 2026-12-04 comprehensive acceptance audit. Scope limited to the two Mobile findings
assigned to this session; A-09 (filter Published/Approved) is out of scope — handoff already
confirmed it does not reproduce.

## P2-TM77-3 (Mobile) — commercial booking availability 404

Finding: `commercial_booking_page.dart` shows a generic error when a service's availability
endpoint 404s (service/provider removed or no longer offering the POI), instead of a clear
"service unavailable" message like Web PR #244
(`fix/tm77-service-availability-ui`, `isAvailabilityUnavailableError`: 404 or MSG75 ⇒ unavailable,
not a generic error).

Current Mobile behavior (`CommercialBookingPage._select` → `CommercialBookingCubit.availability`
→ `CommercialBookingApi.availability` → `GET /api/v1/commercial-services/{serviceId}/availability`):
a 404 is mapped by `ErrorMapper._mapDioException` to the generic `NotFoundFailure()` message
"Không tìm thấy nội dung yêu cầu.", shown by the slot `FutureBuilder.hasError` branch as the
generic "Không tải được lịch · Thử lại" retry button. Retrying is pointless once the service is
gone — the Web side already treats this as a terminal "service unavailable" state, not a
retryable load error.

Acceptance criteria:
- When the availability call for the selected option fails with a 404 (service/provider removed)
  or the existing booking-closed signal (MSG75, which the API already turns into
  `ConflictFailure('Dịch vụ hiện không mở nhận yêu cầu.')`), the slot picker area shows a
  dedicated "dịch vụ hiện không khả dụng" message instead of the generic retry button, and the
  rest of the booking form (contact fields, submit button) stays hidden, matching the Web pattern
  of replacing the form with an explanation instead of a dead-end retry.
- A real transient/network failure (not 404/MSG75) keeps the existing retry affordance — do not
  turn every availability error into a dead end.
- No change to `/api/v1/commercial-services/{serviceId}/availability`'s contract or to the
  `submit` 404/409 handling, which already has explicit messages.
- Mirrors only the classification Web already shipped (404 or MSG75 ⇒ unavailable); no new
  backend contract assumptions.

## P1-TM58-1 (Mobile) — itinerary_detail allows adding POI to a finished itinerary

Finding: `itinerary_detail_page.dart` does not filter out Completed/Cancelled itineraries before
offering "Thêm POI" (add stop) actions; only `ItineraryDetail.canEdit` (`canManage &&
!isNavigationInProgress`) gates editing, which says nothing about the itinerary's own
`status` field. Backend fix in parallel
(`AdjustItineraryItemsCommandHandler`, TripMate.Application) now rejects adjustments when
`Itinerary.Status` is `Completed` or `Cancelled` (`ItineraryErrorCodes.InvalidState`, HTTP 422)
even when no navigation is in progress. Mobile's own status model only carries `status` as a raw
string; the backend's three real values are `Draft`, `Active`, `Completed`, `Cancelled` (there is
no itinerary status called `RouteFinished` — that is a navigation-session `completionReason`,
unrelated to `ItineraryDetail.status`).

Acceptance criteria:
- `canAddFood` (lunch card + "Thêm quán ăn" button) and the mandatory add/replace/remove stop
  actions in `_actionsFor`/`_openEditor`/reorder entry points must not be offered once
  `detail.status` is `Completed` or `Cancelled`, even when `canManage` is true and no navigation
  is in progress (covers the gap the backend fix closes).
- Implement as a single derived flag on `ItineraryDetail` (e.g. `canEdit` already exists for
  manage/navigation; add the status check there, or a new helper) rather than scattering string
  comparisons across the page, so every call site (`canAddFood`, `_actionsFor`,
  `detail.canEdit` header actions, sticky bar "Sắp xếp"/"Chỉnh sửa thứ tự") is covered
  consistently.
- If the backend still rejects an adjustment with the new 422 `itinerary.invalid_state` (e.g.
  a race where the trip finished between page load and submit), the page must show a clear,
  specific message (not the generic "chưa cập nhật được lịch trình" or the unrelated
  ConstraintFailure default about budget/time infeasibility) — add an explicit mapping in
  `ErrorMapper` for `itinerary.invalid_state` → a Vietnamese message naming that the itinerary
  already finished, surfaced through the cubit's existing `_message` failure plumbing.
- Do not touch `AdjustItineraryItemsCommandHandler` or any other Backend file (separate agent).
- Do not add Administrator features or alter `/auth/*`, `/traveler/*`, `/operator/*` role
  boundaries.

## Verification

`flutter analyze` and `flutter test` (existing suite plus new/updated focused tests for both
findings) must pass. No commit/push/PR in this session.
