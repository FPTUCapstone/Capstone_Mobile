# UC-52 · Estimated opening hours (batch C) — Mobile

Status: **approved by the developer (datmnt-dev) on 22/12/2026.** Backend contract and decisions: Capstone_BE
`specs/UC52-opening-hours-status-spec.md` (H1–H5). Staff marks hours that are a TripMate planning window (a public
bridge, a beach) as `Estimated`; travelers should see that they are not published hours.

## Scope

| Screen | Change |
| --- | --- |
| POI detail, card "Giờ mở cửa" | "Giờ mở cửa ước tính: …" above the weekly table when `openingHoursStatus` is `Estimated`. |
| Place picker of the scheduling form | The hours badge reads "05:00–23:00 (ước tính)" when `Estimated`. |

The field is optional: an older backend without it, or `Verified`, shows the hours as today. No new screen, no offline
storage change (the offline manifest keeps the hours only).

## Acceptance criteria

1. `PoiDetail.hoursEstimated` and `SelectablePoi.hoursEstimated` are true only for `"Estimated"`.
2. The detail card and the picker badge show the label only then.
3. `dart format`, `flutter analyze` and the touched tests pass.
