# TM-89: don't render N/A ticket fields for "uncertain" check-in failures

Status: approved by task owner (Mai Nguyễn Tiến Đạt), 2026-12-03.
Base: `develop` at `2f6e8d7`. Scope: `check_in_result_banner.dart` display only. No cubit/repository/API change.

## 1. Problem

Production screenshot: scanning a QR ticket shows "Chưa thể xác nhận điểm danh" together with:
"Mã đơn đặt tour: Không có thông tin", "Tên hành khách: Không có thông tin",
"Số lượng hành khách: Không có thông tin", "Trạng thái vé: Không xác định".

Traced to `CheckInResultBanner._failureFields` (called unconditionally for every rejection, including
`uncertain` ones where `fail.kind` is `network` or `system`). In the `uncertain` case the backend
(`CheckInTravelerCommandHandler`) rejects before ever reading the ticket/booking (see
`Capstone_BE` spec `TM-89-checkin-audit-journal-diagnostics-spec.md`, companion to this one), so
`CheckInFailure.bookingCode`/`passengerName` are genuinely never populated — not missing data, but
fields that were never looked up. Rendering them as "Không có thông tin" implies the server tried and
found nothing, which is misleading and makes a clear infrastructure-availability problem look like a
data problem.

## 2. Goal and non-goals

Goal: when `uncertain` is `true` (kind `network` or `system`), the banner shows only the icon, the
"Chưa thể xác nhận điểm danh" headline, and the explanatory message — no ticket/booking/status field
lines, since none of them were resolved.

Non-goals:
- No change for `alreadyUsed` or other non-uncertain rejection kinds (`invalidQr`, `ticketNotFound`,
  `wrongSchedule`, `bookingCancelled`, `bookingNotConfirmed`, `ticketInvalid`, `invalidInput`,
  `unauthorized`, `forbidden`, `scheduleNotFound`, `scheduleForbidden`, `departureNotToday`) — the
  server did resolve enough to classify these, so the existing field block (with its own "Không có
  thông tin" fallback for a genuinely absent optional field) stays as-is.
- No change to `CheckInFailure`, the cubit, the repository, or any network/error-mapping code.
- No change to the success (`result != null`) branch or the `alreadyUsed` branch.

## 3. Design

Split `_failureFields` into two cases by introducing a parameter (or a second method) so the
`uncertain` branch (lines ~193-197 today) calls a reduced renderer that returns only the retry hint —
no field `Text` widgets at all — while the non-uncertain rejected branch keeps calling the existing
full `_failureFields`.

```dart
List<Widget> _uncertainFailureHint() => const [
  Text(
    'Không thể xác định trạng thái vé do sự cố hệ thống/kết nối. Vui lòng thử quét lại; '
    'nếu vé đã được dùng trước đó, lần quét tiếp theo sẽ báo "đã sử dụng".',
    style: TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
  ),
];
```

In the `uncertain` branch's `Column.children`, replace `..._failureFields(fail, ticketStatus:
'Không xác định', result: uncertain ? 'Chưa xác nhận' : 'Từ chối')` with:

```dart
...uncertain ? _uncertainFailureHint() : _failureFields(fail, ticketStatus: 'Không xác định', result: 'Từ chối'),
```

(`result:` parameter becomes unconditionally `'Từ chối'` since `_failureFields` is now only reached
for the non-uncertain case; `ticketStatus: 'Không xác định'` stays for that same non-uncertain case
where the server rejected for a reason that doesn't resolve a concrete ticket status, e.g.
`invalidInput`.)

## 4. Tests (TDD, written first)

New file `test/features/operator_check_in/presentation/widgets/check_in_result_banner_test.dart`
(or extend if one already exists on `develop` — check before creating):

| Test | Expectation |
|---|---|
| `uncertain system failure hides ticket field lines` | `CheckInFailure(kind: .system)` → widget tree contains "Chưa thể xác nhận điểm danh" but does NOT contain "Mã đơn đặt tour", "Tên hành khách", "Số lượng hành khách", or "Trạng thái vé". |
| `uncertain network failure hides ticket field lines` | same as above for `kind: .network`. |
| `invalidQr failure still shows ticket field lines` | `CheckInFailure(kind: .invalidQr, bookingCode: null)` → widget tree DOES contain "Mã đơn đặt tour: Không có thông tin" (regression guard: non-uncertain path unchanged). |
| `alreadyUsed failure still shows ticket field lines` | unchanged from current behavior (regression guard). |

## 5. Acceptance

- New tests fail on current `develop` code (red), pass after the change (green).
- `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` all pass.
- No change to any file outside `check_in_result_banner.dart` and its new test file.
