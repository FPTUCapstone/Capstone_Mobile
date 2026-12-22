# TM-253 · Service terms and deadlines (Mobile)

The project owner approved this on 22/12/2026. Backend contract: Capstone_BE `specs/TM-253-service-terms-and-deadlines-spec.md`.

## Acceptance

1. Slots that start less than 1 hour from now are not offered. `ServiceBooking.TooSoon` (422) explains the rule and forgets the pending idempotency key.
2. The confirmation dialog shows "Đối tác trả lời trước <min(now + 24 h, start − 30 min)>" and TripMate's cancellation table. No text says "trong 24 giờ" any more.
3. The service detail shows TripMate's cancellation table, with the provider text as "Lưu ý từ đối tác".
4. The submission sends `expectedPriceAmount` and `expectedPriceUnit`. `ServiceBooking.PriceChanged` explains the change.
5. The slip shows the table and when the terms were frozen. A booking without `termsSavedAtUtc` says its details are the provider's current ones. A missing `cancellationRule` falls back to the payment policy.
