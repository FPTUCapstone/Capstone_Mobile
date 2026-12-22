# UC-10 · Start later and open days in the "cannot plan" dialog

Status: **approved by the project owner on 22/12/2026** with the Backend change
`specs/UC10-same-day-travel-realism-spec.md` (§3.5, decision D5) in `Capstone_BE`.

## Scope

The preview response (`POST /api/v1/scheduling-requests/preview`) gains two additive fields:

- `options[].kind = "StartLater"`: the same window length, started later, when a chosen place opens after the start.
- `blockedPlaces[].openDays`: the days a place closed that day opens (0 = Sunday), null for any other reason.

## Behaviour

- `PlanFeasibilityModel` reads `startLater` and `openDays` (integers 0–6 only). An offer kind this build does not know is
  now skipped. Before, it was shown as "drop places", so a newer Backend could show a wrong button.
- `InfeasibleScheduleDialog` shows "Bắt đầu muộn hơn (hh:mm) & tạo lại" and applies the offer through the existing
  start-time handler, as for "Bắt đầu sớm hơn".
- A place closed that day reads "Đóng cửa ngày bạn chọn · Mở cửa: Thứ 4, Thứ 5, Chủ nhật" (Monday first). Without
  `openDays` the old sentence stays.

## Out of scope

The other Backend changes of the same release need no Mobile change: they arrive as planned times and Vietnamese
messages the form already shows.

## Release note

A Mobile build without this change reads `StartLater` as "drop places". Ship this build with the Backend release.
