# Implementation plan

1. Add focused friendship tests, then entity/DTO, remote/repository and use cases
   under messaging. Verify all action permissions and exact API contract.
2. Add a route-scoped friends Cubit and panel, register dependencies centrally,
   reuse active-user search, and integrate friend/direct-message controls.
   Verify errors, retries, stale requests, disposal and confirmation.
3. Update messenger navigation, unread filtering and theme typography. Keep all
   existing messaging capabilities. Verify with widget tests and existing tests.
4. Format changed Dart files, run pub get, focused analysis/tests sequentially,
   and inspect the final diff. Record any environment limits.

## Delivery status

Implementation and focused tests are written. The original messaging suite
passed 18 tests before the changes (its dependency resolution also completed).
After the user made a scoped validation slot available, all 15 new tests passed
in one run with `--no-pub --concurrency=1`. The navigation widget test initially
stalled in teardown after its assertions passed; explicitly unmounting the
widget and closing its Cubit before leaving the widget test fixed the cleanup.
Analysis of all 17 changed Dart files passed with no issues. The first analysis
reported one missing-braces lint in the friends-to-chat callback; it was fixed
and the same scoped analysis passed. No full analysis, build, or emulator run
was started.

Changed Dart files were formatted; `git diff --check` passed. Backend source was
read without edits to verify controller routes, DTO fields, status/action casing,
204 success, and crossed-request behavior. No commit or push was performed.

## Changed files

- `lib/core/di/service_locator.dart`
- `lib/features/messaging/data/datasources/messaging_remote_data_source.dart`
- `lib/features/messaging/data/models/friendship_dto.dart`
- `lib/features/messaging/data/repositories/friendship_repository_impl.dart`
- `lib/features/messaging/domain/entities/friendship.dart`
- `lib/features/messaging/domain/repositories/friendship_repository.dart`
- `lib/features/messaging/domain/usecases/friendship_use_cases.dart`
- `lib/features/messaging/presentation/cubit/friends_cubit.dart`
- `lib/features/messaging/presentation/pages/friends_panel.dart`
- `lib/features/messaging/presentation/pages/messenger_page.dart`
- `lib/features/messaging/presentation/widgets/messaging_message_tile.dart`
- `lib/features/messaging/presentation/widgets/viet_qr_sheet.dart`
- `plans/messenger-ux-friends-plan.md`
- `specs/messenger-ux-friends-spec.md`
- `test/features/messaging/data/friendship_repository_test.dart`
- `test/features/messaging/domain/friendship_use_cases_test.dart`
- `test/features/messaging/presentation/cubit/friends_cubit_test.dart`
- `test/features/messaging/presentation/friends_panel_test.dart`
- `test/features/messaging/presentation/messenger_navigation_test.dart`

## Scoped validation commands

- `flutter test --no-pub test/features/messaging/domain/friendship_use_cases_test.dart test/features/messaging/data/friendship_repository_test.dart test/features/messaging/presentation/cubit/friends_cubit_test.dart test/features/messaging/presentation/friends_panel_test.dart test/features/messaging/presentation/messenger_navigation_test.dart --concurrency=1` — 15 passed.
- `flutter analyze --no-pub <17 changed Dart files>` — no issues.
- `dart format --output=none --set-exit-if-changed <17 changed Dart files>` — no changes.
- `git diff --check` — passed.

Authenticated live review remains with the parent after Web authentication.


Parent follow-up: independent groups, members, invite entry, important content, voter sheet and creator card editor integrated. Money/account entry uses digit filtering, existing votes lock original options while allowing append, operations retain retry keys. Restored UC22 real repository/foreground GPS transport and route; lifecycle suspension/logout, active group/account protection, remote opt-out conflict handling and late-restore/new-opt-in races tested. Scoped messaging/GPS/app-session suite80 passed; dedicated publisher13 tests pass after two race fixes. Analyzer was clear before final publisher patch; final check follows. APK x64 built successfully; final incremental rebuild/install and emulator review pending. No commit/push.


Parent follow-up 2026-11-28: actual Pixel_8 tests confirmed Web↔Mobile live SignalR without reload; old history retained; important poll/voters and members accessible. Foreground GPS published Da Nang coordinates, background cleared the server position after lifecycle transition, explicit opt-out returned an empty locations list. Found creation composer still accepted alphabetic money/account input: regression failed before fix, numeric formatters added, 4 composer/editor tests passed, actual APK retest retained only digits. Updated two old test repository fixtures and utility-button selectors; 23 workflow/publisher/important tests passed; full Flutter analyze no issues. APK rebuilt/installed. Full report outside repo: E:/A FPT/Capstone/tmp/messenger-qa-artifacts/qa_final_report_messenger_vi.md. No commit/push.
