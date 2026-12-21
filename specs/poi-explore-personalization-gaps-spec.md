# Mobile: POI Explore "Dành cho bạn" gaps

Status: draft for approval, 2026-12-21.
Base: `origin/develop` at `fb16c2dc`. Branch: `feat/poi-explore-recommendations`.
Backend counterpart: `Capstone_BE/specs/poi-explore-personalization-gaps-spec.md` (context, data check, ranking
rules). Owner decision (2026-12-21): supplementary feature, Report 3 not changed.

## 1. What already exists on `develop`

`ExplorePoiPage` has the "Dành cho bạn" chip for Travelers, city auto-detect and the city picker, the reason on
each promoted `PoiListCard`, and "N địa điểm phù hợp được xếp trước." `PoiListState.hasPreferences` is stored but
never shown.

## 2. Scope

### M1. Guests see the chip and are invited to sign in

- The guest chip row gets a "Dành cho bạn" chip. Tapping it shows a SnackBar
  "Đăng nhập để nhận gợi ý theo sở thích." with a "Đăng nhập" action to `AppRoutes.login`, the same pattern the
  page already uses for favorites. No API call.

### M2. Hint when the traveler has no interests

- Feed "Dành cho bạn", the page has loaded and `hasPreferences == false`: show under the result count
  "Chọn sở thích để nhận gợi ý phù hợp hơn." with a "Chọn sở thích" button that opens `/traveler/preferences`.
- Coming back from that page refreshes the list.

### M3. "Không quan tâm" on promoted cards

- Shown only when: Traveler, feed "Dành cho bạn", the card has a `recommendationReason`, and the place is not a
  favorite.
- Tapping it removes the card from the list at once and keeps the id in a cubit-level dismissed set, which also
  filters later pages and refreshes for the rest of the session.
- SnackBar "Đã ẩn khỏi gợi ý." with "Hoàn tác", 5 seconds. Undo restores the card at its position and sends
  nothing. When the SnackBar closes for any other reason, the cubit sends
  `POST /api/v1/recommendation-feedback`
  `{ clientEventId: Uuid().v4(), eventType: 'Dislike', poiId, itineraryId: null, source: 'Explore' }`.
- A failed request is ignored for the user (logged only); the card stays hidden for the session.
- Flow: Page → `PoiListCubit` → new use case → `PoiDiscoveryRepository.sendNotInterested` → remote data source.
  No raw Dio in the page or cubit.

## 3. Files (expected)

- `lib/features/poi/presentation/pages/explore_poi_page.dart` (M1, M2, M3 SnackBar)
- `lib/features/poi/presentation/widgets/poi_list_card.dart` (optional `onNotInterested`)
- `lib/features/poi/presentation/cubit/poi_list_cubit.dart`, `poi_list_state.dart` (dismiss / undo / send)
- `lib/features/poi/domain/repositories/poi_discovery_repository.dart`, `domain/usecases/poi_discovery_use_cases.dart`
- `lib/features/poi/data/datasources/poi_discovery_remote_data_source.dart`,
  `data/repositories/poi_discovery_repository_impl.dart`
- `lib/core/di/service_locator.dart` (wire the use case)
- Tests under `test/features/poi/`.

## 4. Acceptance criteria

1. Guest sees "Dành cho bạn"; tapping shows the sign-in SnackBar; no discover request.
2. Traveler without interests sees the hint and button; the button opens the preferences page.
3. The button appears only on promoted, non-favorite cards in the personalized feed.
4. Dismiss removes the card; closing the SnackBar sends one request with the body above.
5. Undo restores the card and sends nothing.
6. A dismissed id never reappears in later pages or a pull-to-refresh in the same session.
7. `flutter pub get`, `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` pass.

## 5. Out of scope

A "like" button, a separate recommendation carousel (the chip already fills that role), Report 3 changes.
