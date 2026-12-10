# Favorite places list (Mobile): plan

Spec: `specs/favorite-pois-list-spec.md`. Branch `feature/phuctv-favorite-pois-list`.

| # | Task | Files | Verify |
|---|---|---|---|
| 1 | List call: data source → repository → use case, reusing `PoiPageModel` (same item fields as Explore) | `poi_favorite_remote_data_source.dart`, `poi_favorite_repository*.dart`, `list_favorite_pois_use_case.dart` | `poi_favorite_repository_impl_test.dart` |
| 2 | `FavoritePoisCubit`: load, refresh, next page, remove | `presentation/cubit/favorite_pois_*.dart` | `favorite_pois_cubit_test.dart` |
| 3 | `FavoritePoisPage`, route `/traveler/favorites`, DI, profile entry | `favorite_pois_page.dart`, `app_routes.dart`, `app_router.dart`, `service_locator.dart`, `traveler_profile_view.dart` | `favorite_pois_page_test.dart` |
| 4 | Checks | — | `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` |
