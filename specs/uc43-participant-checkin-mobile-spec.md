# UC-43 Mobile: per-participant presence checklist after e-ticket scan

Status: draft for approval, 2026-12-07.
Base: `develop`. Scope: `operator_check_in` feature module only (models, repository, cubit, one new
widget, wiring in `operator_check_in_page.dart` and `service_locator.dart`).

## 1. Problem

The backend (`Capstone_BE`, see `specs/uc43-participant-checkin-spec.md` there) now exposes, in
addition to the unchanged `POST /api/v1/operator/check-in/scan`:

- `POST /api/v1/operator/check-in/participants/{bookingParticipantId}/presence` — body
  `{"present": bool}`, returns the booking's full checklist.
- `GET /api/v1/operator/check-in/tickets/{ticketCode}/participants` — re-opens the same checklist.
- The scan response's `CheckInResultDto` has a new field `participants:
  [{bookingParticipantId, fullName, isPresent}]`.
- `checkin.ticket_not_scanned` (409) and `checkin.participant_not_found` (404) are new error codes.

Today `OperatorCheckInPage` only shows `CheckInResultBanner` (ticket-level accept/reject) after a
scan — there is no UI anywhere in `Capstone_Mobile` for the operator to confirm which of a multi-pax
booking's named travelers are actually present. `CheckInResult`
(`domain/entities/operator_check_in_models.dart`) has no `participants` field and
`OperatorCheckInJson.checkInResult` does not parse one, so the new scan-response field is silently
dropped today even though the backend already sends it.

## 2. Goal and non-goals

Goal: after a successful scan, show a checklist of the booking's named participants (from the new
`participants` field) with a tap-to-toggle present/absent control per row, backed by the new presence
endpoint. The checklist must be re-openable (via the GET endpoint) without requiring another scan.

Non-goals:
- No change to the QR scanner, the manual-code dialog, or `scanCheckIn`'s single-use semantics — the
  ticket scan flow (`CheckInCameraScannerView`, `submitScan`, `CheckInResultBanner`) stays exactly as
  it is today.
- No change to `DepartureProgress`/`OperatorDepartureSummary` display logic — their numeric fields
  already just render whatever the backend now sends (post-presence counts), no client-side math to
  update.
- No offline queueing of presence toggles. A toggle is an ordinary authenticated API call like
  `scanCheckIn`; a failure shows a transient error and leaves the checklist as last known from the
  server, consistent with how `submitScan` failures are handled today.
- No re-opening the checklist from `CheckInRecentScansCard` (the scan history list) in this change —
  only from the just-completed scan's own banner. Re-opening an older scan's checklist via the GET
  endpoint can follow once the immediate post-scan flow is validated.

## 3. Design

### 3.1 Domain model

`domain/entities/operator_check_in_models.dart`:

```dart
class BookingParticipantPresence extends Equatable {
  const BookingParticipantPresence({
    required this.bookingParticipantId,
    required this.fullName,
    required this.isPresent,
  });

  final int bookingParticipantId;
  final String fullName;
  final bool isPresent;

  BookingParticipantPresence copyWith({bool? isPresent}) =>
      BookingParticipantPresence(
        bookingParticipantId: bookingParticipantId,
        fullName: fullName,
        isPresent: isPresent ?? this.isPresent,
      );

  @override
  List<Object?> get props => [bookingParticipantId, fullName, isPresent];
}
```

`CheckInResult` gains `this.participants = const []` (`List<BookingParticipantPresence>`, added to
`props`), with a default rather than `required`. A grep across the repo (`CheckInResult(`) found 6
existing construction sites outside this feature's own new code —
`demo_operator_check_in_repository.dart` plus 5 test files
(`operator_check_in_cubit_test.dart`, `operator_check_in_cubit_race_test.dart`,
`operator_check_in_page_test.dart`, `operator_check_in_result_fields_test.dart`,
`operator_check_in_scan_session_test.dart`) — none of which exercise the checklist feature, so forcing
every one of them to supply an irrelevant field would be pure churn with no correctness benefit. The
one site that does matter for this feature, `DemoOperatorCheckInRepository.scanCheckIn`, is updated
anyway in §3.3 to return a realistic non-empty `participants` list so the demo build can exercise the
checklist UI; the rest are left untouched.

`CheckInFailureKind` gains two values: `ticketNotScanned`, `participantNotFound`.

### 3.2 JSON parsing

`OperatorCheckInJson` gains:

```dart
static BookingParticipantPresence participantPresence(dynamic json) {
  final map = _asMap(json);
  return BookingParticipantPresence(
    bookingParticipantId: _asInt(
      map['bookingParticipantId'] ?? map['BookingParticipantId'],
    ),
    fullName: _asString(map['fullName'] ?? map['FullName']),
    isPresent: (map['isPresent'] ?? map['IsPresent']) == true,
  );
}

static List<BookingParticipantPresence> participantPresenceList(dynamic json) {
  if (json is! List) return const [];
  return json.map(participantPresence).toList();
}
```

`checkInResult` adds `participants: participantPresenceList(map['participants'] ?? map['Participants'])`.

### 3.3 Repository

`OperatorCheckInRepository` (interface) gains:

```dart
Future<List<BookingParticipantPresence>> markParticipantPresence({
  required int bookingParticipantId,
  required bool present,
});

Future<List<BookingParticipantPresence>> getParticipantChecklist(String ticketCode);
```

`OperatorCheckInRepositoryImpl` implements both against `$_base/participants/$bookingParticipantId/presence`
(POST, body `{'present': present}`) and `$_base/tickets/$ticketCode/participants` (GET), each parsed
with `OperatorCheckInJson.participantPresenceList`, with the same `_parseFailure` error-mapping
pattern as the existing methods. `_parseFailure`'s `kind` switch gains:

```dart
'checkin.ticket_not_scanned' => CheckInFailureKind.ticketNotScanned,
'checkin.participant_not_found' => CheckInFailureKind.participantNotFound,
```

and `_kindFromStatus` needs no change (404/409 already map to existing-enough fallbacks, but the
explicit error-code branch above takes priority so the fallback rarely triggers for these two calls).

`DemoOperatorCheckInRepository` implements both with an in-memory list (seeded from
`DemoOperatorCheckInData`, extended with a hardcoded 2-3 participant sample), toggling presence by
`bookingParticipantId` and returning the updated list — mirroring how its `scanCheckIn` already
fakes state transitions without a real backend.

Adding these two methods to the `OperatorCheckInRepository` interface is a breaking change for every
other class that `implements` it directly (Dart requires all abstract members implemented, so each
site fails to compile, not just mismatches an optional field). A grep for `implements
OperatorCheckInRepository` found 6 sites: `OperatorCheckInRepositoryImpl`,
`DemoOperatorCheckInRepository` (both get real/demo implementations above), plus 4 hand-written test
doubles — `_MockCheckInRepository` (`operator_check_in_cubit_test.dart`), `_ControlledRepository`
(`operator_check_in_cubit_race_test.dart`), `_FakeCheckInRepository` (`operator_check_in_page_test.dart`),
`_Repository` (`operator_check_in_scan_session_test.dart`). None of these four exercise the checklist
feature, so each gets the minimal addition that keeps it compiling without changing its existing
test behavior: a `markParticipantPresence`/`getParticipantChecklist` pair that returns `const []` (or,
where the fake already has a `failureToThrow`-style hook, honors it for consistency with its other
methods — a judgment call per file, not a fixed template).

### 3.4 Use cases

`MarkParticipantPresenceUseCase` and `GetParticipantChecklistUseCase`, same thin pass-through shape as
`ScanCheckInUseCase`. Registered in `service_locator.dart` next to the existing three check-in use
cases, and injected into `OperatorCheckInCubit`'s constructor.

### 3.5 Cubit and state

`OperatorCheckInLoaded` gains `activeChecklist` (`List<BookingParticipantPresence>?`, default `null`)
and a `clearActiveChecklist` flag on `copyWith`, following the existing `lastResult`/`clearLastResult`
pattern.

`OperatorCheckInCubit`:
- `submitScan`'s success branch sets `activeChecklist: result.participants.isEmpty ? null :
  result.participants` (an empty list means the booking has no named participants to tick — e.g. a
  manual-code check-in on a legacy booking — so the checklist widget simply does not render; see 3.6).
- New method `toggleParticipantPresence(int bookingParticipantId, bool present)`: guarded the same way
  `submitScan` is (`isClosed`, no-op if `current is! OperatorCheckInLoaded` or `activeChecklist` is
  null or doesn't contain that id); calls `markParticipantPresence`, and on success replaces
  `activeChecklist` with the returned list (never merges client-side — the server's checklist is the
  single source of truth, matching the backend's design note that a duplicate "present" mark must stay
  idempotent and never double-count). On `CheckInFailure`, keeps the current `activeChecklist`
  unchanged and surfaces the error via a new state field `checklistActionFailure` (`CheckInFailure?`,
  transient — cleared the next time any checklist action starts) rather than replacing `lastFailure`
  (which remains reserved for scan-level failures, so the ticket-level banner and a transient toggle
  error never fight over the same field).
- Every place that already does `clearLastResult: true` (switching departure, `clearActiveBanner`)
  also sets `clearActiveChecklist: true`, so the checklist never survives past the scan/banner it
  belongs to.

### 3.6 UI

New widget `presentation/widgets/check_in_participant_checklist.dart`:
- Takes `participants: List<BookingParticipantPresence>`, `onToggle: void Function(int
  bookingParticipantId, bool present)`, `busy: bool` (disables rows while a toggle request is in
  flight, mirroring `isSubmittingScan`'s disabling of the scan button elsewhere on this page).
- Renders a card (same `AppCard`/`AppColors` visual language as `CheckInDepartureHeader`) with a title
  ("Xác nhận hành khách có mặt"), a count line ("x/y đã có mặt"), and one row per participant: name +
  a `Checkbox`/`CheckboxListTile` bound to `isPresent`, `onChanged` calling `onToggle`.
- Does not render at all when `participants` is empty (per 3.5).

`operator_check_in_page.dart`: render `CheckInParticipantChecklist` directly below the existing
`CheckInResultBanner` block, gated on `state.activeChecklist != null &&
state.activeChecklist!.isNotEmpty`, wired to `context.read<OperatorCheckInCubit>().toggleParticipantPresence`.

## 4. Approaches considered

| Option | Verdict |
|---|---|
| A. Store checklist only inside `lastResult.participants`, mutate it via `CheckInResult.copyWith` on toggle | Rejected: conflates a scan-result value object with live, server-confirmed mutable state; a toggle failure would have no natural place to report separately from a scan failure. |
| B. Separate `activeChecklist` field in `OperatorCheckInLoaded`, refreshed in full from the server on every toggle (this spec) | Chosen: single source of truth per toggle, matches the backend's own idempotent/authoritative response design, smallest new state surface. |
| C. Add a brand-new sub-screen/route for the checklist instead of inline on the check-in page | Rejected: adds navigation complexity for no benefit — the operator needs the checklist immediately after the scan that is already on this page, not on a separate screen. |

## 5. Tests (TDD, written first)

| Test | Expectation |
|---|---|
| `checkInResult parses participants array` (`operator_check_in_json_test.dart`, extend or create) | JSON with a `participants` array → `CheckInResult.participants` has matching `BookingParticipantPresence` entries; missing/absent key → `[]`. |
| `markParticipantPresence posts present flag and parses response` (repository impl test) | Verifies the POST body and URL, and that the response list round-trips through `participantPresenceList`. |
| `getParticipantChecklist` (repository impl test) | Verifies GET URL and response parsing. |
| `_parseFailure maps checkin.ticket_not_scanned and checkin.participant_not_found` | New error codes map to the two new `CheckInFailureKind` values. |
| `submitScan success sets activeChecklist from result.participants` (cubit test) | Non-empty `participants` → `state.activeChecklist` matches; empty `participants` → `state.activeChecklist` is `null`. |
| `toggleParticipantPresence success replaces activeChecklist with server response` (cubit test) | Mocked use case returns a list differing from the client's optimistic guess (e.g. a second device already ticked someone) → state reflects exactly the server's list, never a client-merged one. |
| `toggleParticipantPresence failure keeps activeChecklist, sets checklistActionFailure` (cubit test) | Mocked use case throws `CheckInFailure` → `activeChecklist` unchanged, `lastFailure` unchanged, `checklistActionFailure` set. |
| `clearActiveBanner / selectDeparture clear activeChecklist` (cubit test) | Existing clear-on-switch behavior extended to the new field. |
| `CheckInParticipantChecklist` widget test | Renders one row per participant with correct checked state; tapping a row invokes `onToggle` with the right id/bool; renders nothing for an empty list. |

## 6. Acceptance

- New tests fail on current `develop` code (red) where applicable (new files start red by having no
  implementation to call), pass after the change (green).
- `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` all pass.
- The 5 pre-existing test files listed in §3.1 still compile and pass unchanged in their existing
  assertions (default value keeps `CheckInResult(...)` construction green without edits);
  `DemoOperatorCheckInRepository.scanCheckIn` is the only pre-existing `CheckInResult` construction
  site actually touched. Separately, all 4 hand-written test-double classes listed in §3.3 gain the
  two new interface methods so they keep compiling at all.
- No change to `CheckInCameraScannerView`, `CheckInManualCodeDialog`, `CheckInRecentScansCard`, or the
  scan request/response contract beyond the new optional-to-read `participants` field.

## 7. Risks

- A toggle racing a concurrent scan on the same ticket (two operator devices) is resolved by the
  backend's own idempotent unique-constraint design (see BE spec §3.2); the mobile side only needs to
  render whatever the server returns, which this design already does by never merging client-side.
