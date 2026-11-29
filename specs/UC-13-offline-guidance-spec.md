# UC-13 Offline Guidance — Spec

Source: SRS (Google Doc, rev10+) §3.3.4 Navigate Route — BR-40, abnormal case 5.a1.
Test: Report 5 UC-13 F4-TC8.

## Problem

The UC-16 offline package already stores each leg as a `NavigationRoute`
(geometry + turn-by-turn steps), but nothing reads it for guidance.
Offline, `ActiveTripPage` fails at metadata / session start (server calls) and
the Traveler gets a network error instead of the downloaded guidance.

## Decision

Offline guidance reuses the unified Coastal Heritage full-bleed map + navigation
HUD (`OfflineItineraryMapPage` + `OfflineGuidanceCubit`), embedded directly
inside `ActiveTripPage` when starting offline with a readable UC-16 package. The
navigation session stays server-authoritative in `ActiveTripCubit`; BR-40 keeps
server-confirmed functions unavailable offline.

## Behaviour

1. When `ActiveTripPage` cannot load (metadata or session start) **and** the
   device is offline **and** a readable UC-16 package exists for the
   itinerary, `ActiveTripPage` seamlessly renders the unified read-only offline
   navigation screen with guidance started and an online-retry action (no
   intermediate error wall). When no readable package exists, a calm offline
   card is shown.
2. Stops = visit items by `sequenceNo`, then the end location if any. Each stop
   is paired with the saved leg that ends at it, rebuilt with the same rule the
   downloader uses (a leg exists only between two different coordinates). If the
   saved leg count does not match, every stop falls back to straight-line.
3. Default target = first visit whose planned departure is still ahead;
   otherwise the first stop. [Điểm tiếp theo] or selecting a stop in the
   read-only stops sheet switches targets immediately using the last known GPS
   position.
4. Per GPS fix with a saved leg: `RouteProgressTracker` gives next maneuver,
   distance to it, remaining distance and time. Off route after 3 consecutive
   fixes beyond 60 m + accuracy allowance (same rule as online) → show
   straight-line distance and compass direction to the stop, plus
   "Tính lại tuyến cần kết nối mạng".
5. Without a saved leg → straight-line distance and direction only.
6. `ArrivalDetector` (same radius/dwell as online) shows "Đã tới …" — it records
   nothing.
7. A fixed notice: offline guidance only, progress is not recorded.

## Out of scope (YAGNI / BR-40)

- Reaching / skipping stops, starting or ending a session offline.
- Recording progress offline and syncing later — that is UC-70 (not built).
- Re-routing offline; automatic advance to the next stop.
- Checking the itinerary is still Active offline (cannot be verified offline).

## Tests

- Cubit: leg pairing (incl. coincident stops, count mismatch), default target by
  planned time, step progression along a leg, off-route fallback after 3 fixes,
  arrival, next stop.
- Widget: ActiveTripPage offers the button only when offline with a readable
  package; offline map page shows the guidance panel after GPS is granted.
