# TM-253 · Service terms and deadlines (Mobile): plan

| # | Task | Files | Tests |
|---|---|---|---|
| M1 | Domain rules and the table widget | `domain/service_terms.dart`, `presentation/service_cancellation_terms.dart` | `service_terms_test.dart` |
| M2 | Request and slip models, API body, slip parsing, new error codes | `commercial_booking_repository.dart`, `commercial_booking_api.dart` | `service_terms_test.dart`, `commercial_booking_api_test.dart` |
| M3 | Booking page (slot filter, deadline, table, expected price), detail page, slip, wording | `commercial_booking_page.dart`, `commercial_service_detail_page.dart`, `service_confirmation_slip.dart`, `service_payment_text.dart` | `service_terms_test.dart`, `commercial_booking_page_test.dart` |

Before the PR, run `dart format`, `flutter analyze` and `flutter test`.
