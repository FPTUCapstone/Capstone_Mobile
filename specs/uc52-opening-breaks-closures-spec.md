# UC-52 · Lunch breaks and special closures (batch D) — Mobile

Status: **approved by the developer (datmnt-dev) on 22/12/2026** (option "full"). Backend contract and decisions:
Capstone_BE `specs/UC52-opening-breaks-closures-spec.md` (B1–B7). Stacked on `feature/uc52-opening-hours-status`
(batch C, Mobile#207). Staff tools stay on the Web.

## Scope

| Screen | Change |
| --- | --- |
| POI detail, status under the title | "Đang nghỉ trưa" (amber) when `isOnBreakNow`; otherwise as today. |
| POI detail, card "Giờ mở cửa" | A day with a break reads "07:30 – 11:30, 13:30 – 17:00"; "Lịch nghỉ đặc biệt" lists `upcomingOpeningExceptions` ("06/02/2027: Đóng cửa · Tết"). |

Every new field is optional: an older Backend shows the page as before. The planner and the pre-trip check use the
breaks and special days on the Backend, so the itinerary screens need no change.

## Acceptance criteria

1. `PoiDetail.openingBreaks`, `upcomingSpecialDays` and `isOnBreakNow` read the new fields and drop malformed items.
2. The detail page shows the break, the break state and the special days only when present.
3. `dart format`, `flutter analyze` and the touched tests pass.
