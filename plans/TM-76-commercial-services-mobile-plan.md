# TM-76 / UC-30 — Commercial Services Mobile Plan

> Execution gate: Implement after the Backend contract in `specs/TM-76-spec.md` is finalized and this plan is reviewed. No Mobile fixture catalog and no booking endpoint are permitted.

## Objective

Provide a public Flutter list/detail flow for Vehicle, Hotel, and Restaurant services. It makes the offer understandable—price/unit, tax/fee disclosure, deposit, provider/venue context, freshness and terms—without implying a reservation exists.

## Constraints

- Follow Page → Cubit → use case → repository → remote source.
- Both Guest and signed-in callers use anonymous GET requests with `skipAuth: true`.
- Do not send booking, payment, coupon, click-log, cancellation, or refund mutations.
- Missing/failed media uses a neutral category placeholder; never invent provider imagery.
- Convert 404 to a neutral unavailable state; do not render raw Dio/HTTP messages.
- Search is debounced; stale/disposed async operations cannot overwrite current state; near-end paging does not duplicate requests.

## Tasks

### 1. Add contract-first data/domain tests

**Files:**
- Create `test/features/commercial_services/data/models/commercial_service_page_model_test.dart`
- Create `test/features/commercial_services/data/models/commercial_service_detail_model_test.dart`
- Create `test/features/commercial_services/data/repositories/commercial_service_repository_impl_test.dart`

**Steps:**
1. Parse every approved list/detail disclosure field, including VND and nullable values.
2. Cover malformed data, unknown attributes and non-object responses safely.
3. Assert routes/query params, anonymous options and neutral 404 mapping.

### 2. Implement feature domain/data layers and DI

**Files:**
- Create entities for category, summary, detail, query and paged result under `lib/features/commercial_services/domain/entities/`.
- Create repository and list/detail use cases under `lib/features/commercial_services/domain/`.
- Create models, Dio remote source and repository implementation under `lib/features/commercial_services/data/`.
- Modify `lib/core/di/service_locator.dart`.

**Steps:**
1. Use typed category/price-unit/attribute representations; money formatting stays in the UI.
2. Treat `lastUpdatedAtUtc` as an instant and display in the user’s local format.
3. Register remote source/repository lazily and use cases/Cubits as factories, following POI/Tour Search.

### 3. Implement safe list/detail Cubits

**Files:**
- Create `lib/features/commercial_services/presentation/cubit/commercial_service_list_cubit.dart`
- Create `lib/features/commercial_services/presentation/cubit/commercial_service_list_state.dart`
- Create `lib/features/commercial_services/presentation/cubit/commercial_service_detail_cubit.dart`
- Create `lib/features/commercial_services/presentation/cubit/commercial_service_detail_state.dart`
- Create matching Cubit tests.

**Steps:**
1. Model initial loading, content, empty, paging, retry/error and unavailable states explicitly.
2. Support category filter, 300–400ms debounced search, refresh, retry and append paging.
3. Use an operation token or equivalent for every query reset and Cubit close; discard late results.
4. Prevent duplicate page loads and preserve visible results while an append request is pending.

### 4. Build accessible list/detail pages and widgets

**Files:**
- Create `lib/features/commercial_services/presentation/pages/commercial_service_list_page.dart`
- Create `lib/features/commercial_services/presentation/pages/commercial_service_detail_page.dart`
- Create card, category filter, price disclosure, attributes and image/placeholder widgets under `lib/features/commercial_services/presentation/`.
- Create page/widget tests under `test/features/commercial_services/presentation/pages/`.

**Steps:**
1. List cards show category, provider, VND price/unit, tax/fee label and category placeholder.
2. Detail shows capacity, safe typed attributes, disclosed deposit, location, instructions, cancellation summary, freshness and contact data when available.
3. Explain availability is a snapshot and UC-31 will recheck price, availability and terms. Do not simulate booking.
4. Implement loading, empty/reset, retry, unavailable and pull-to-refresh states.
5. Test 320px width, larger text scale, semantics and tap targets.

### 5. Add public navigation

**Files:**
- Modify `lib/app/router/app_routes.dart`
- Modify `lib/app/router/app_router.dart`
- Modify the current Explore surface only at a non-disruptive entry point.
- Add route/navigation tests if the repository convention supports them.

**Steps:**
1. Add `/explore/services` and `/explore/services/:id`.
2. Provide Cubits from the service locator at router boundaries, as current POI routes do.
3. Verify guest route access and predictable list/back navigation.

### 6. Verify and hand off

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build apk --debug
git diff --check
```

Manual emulator/device: guest and Traveler browse; three categories; search reset; near-end paging; empty/retry/offline; 404 deep link; missing image; VND/tax/deposit/freshness copy; small screen and large text.

## Review focus

- Real Backend data only, no hidden mock catalog.
- No accidental booking/click side effect.
- 404 and stale async behavior are safe and intelligible.
- Optional disclosures are displayed honestly rather than inferred.

