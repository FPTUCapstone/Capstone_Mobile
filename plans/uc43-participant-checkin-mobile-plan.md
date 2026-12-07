# UC-43 Mobile participant checkin plan

Base: `develop`. Spec: `specs/uc43-participant-checkin-mobile-spec.md`.

1. Domain model: add `BookingParticipantPresence` to `operator_check_in_models.dart`; add
   `participants = const []` to `CheckInResult` (+ `props`); add `ticketNotScanned`/
   `participantNotFound` to `CheckInFailureKind`.
2. JSON: add `OperatorCheckInJson.participantPresence`/`participantPresenceList`; parse
   `participants` in `checkInResult`.
3. Repository interface: add `markParticipantPresence`/`getParticipantChecklist` to
   `OperatorCheckInRepository`. Implement both in `OperatorCheckInRepositoryImpl` (POST/GET against
   the two new endpoints) and extend `_parseFailure`'s error-code switch. Implement both in
   `DemoOperatorCheckInRepository` with an in-memory 2-3 participant sample + toggle, and give
   `DemoOperatorCheckInRepository.scanCheckIn` a non-empty `participants` list. Add minimal
   implementations of both new methods to the 4 test-double classes (`_MockCheckInRepository`,
   `_ControlledRepository`, `_FakeCheckInRepository`, `_Repository`) so they keep compiling.
4. Use cases: add `MarkParticipantPresenceUseCase`, `GetParticipantChecklistUseCase`; register both
   plus the extra cubit constructor params in `service_locator.dart`.
5. Cubit/state: add `activeChecklist`/`clearActiveChecklist` and `checklistActionFailure` to
   `OperatorCheckInLoaded`; set `activeChecklist` on scan success; add `toggleParticipantPresence`;
   clear the checklist everywhere `clearLastResult` already clears.
6. Widget: new `CheckInParticipantChecklist` (card + checkbox rows, busy-disables); wire into
   `operator_check_in_page.dart` below `CheckInResultBanner`.
7. Add failing-first tests per the spec's table (JSON parsing, repository impl request/response,
   failure-code mapping, cubit success/failure/clear behavior, widget rendering/tap), then make them
   pass.
8. Run `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test`; fix any break; confirm
   the 5 untouched pre-existing test files still pass unmodified.
9. Report status and ask: merge / open PR / keep branch / discard — no remote action without explicit
   approval.
