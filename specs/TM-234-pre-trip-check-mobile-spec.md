# TM-234 (slice D) — Pre-trip check in the Mobile app

Status: covered by the approved TM-234 spec (`Capstone_BE/specs/TM-234-spec.md`, APPROVED 09/12/2026, §7–§9).
The developer chose option 1 for Manual itineraries on 09/12/2026.
Backend: Capstone_BE PR #301 (endpoint, `indoorOnly`) and #302 (evening job, push `type = PreTripCheck`).

## Scope

1. **Itinerary detail** (`ItineraryDetailPage`) checks only an **Active** itinerary whose first visit is **today or
   tomorrow** (Vietnam time). For such an itinerary:
   - `ItineraryPreTripCheckCubit` calls `GET /itineraries/{id}/pre-trip-check` once per version shown, so a swap
     (new version) is checked again. A failure, or an itinerary that is not due, shows nothing.
   - `PreTripCheckBanner` appears under the cost summary when stops are flagged. It shows each stop's name and
     risk texts. A `pre_trip.storm` stop gets "Tìm điểm trong nhà", which opens the existing suggestions sheet
     with `indoorOnly=true`. A closure risk gets "Tìm điểm thay thế" (normal Replace). When `weatherAvailable` is
     false, the banner says only closures were checked.
   - Each flagged stop card shows "Cần xem lại: <risk text>".
   - The actions appear only when the stops can be edited (`canEditNow`), suggestions are available, and the
     itinerary has a scheduling request (`schedulingRequestId > 0`). A Manual itinerary shows the risks without
     actions.
   - A chosen place is applied with the existing `replaceStop` (`PUT /items`). The mandatory-stop confirmation
     is unchanged.
2. **Push**: data `{ "type": "PreTripCheck", "itineraryId", "date" }` becomes `TravelerPreTripHint`.
   - A tap opens `/traveler/itineraries/{itineraryId}`.
   - In the foreground, the app shows the existing in-app SnackBar with "Mở".
   - Nothing from the payload is shown. The page reads REST itself.

## Out of scope

Info weather tips (the existing weather card shows them), new routes, and changes to Android notification channels.

## Acceptance

- Tomorrow + storm stop: the banner and the stop card warning appear, and the indoor action requests `indoorOnly=true`.
- A draft, or a trip after tomorrow: no request.
- A Manual itinerary: the banner shows without actions.
- A push tap on `PreTripCheck` opens the itinerary.
- `flutter pub get`, `dart format --set-exit-if-changed`, `flutter analyze` and `flutter test` all pass.
