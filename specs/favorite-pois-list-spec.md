# Favorite places list (Mobile)

Status: agreed 2026-12-10. Scope: Mobile only. Backend and Web already ship this.

## Why

Travelers can heart a place on its detail page, but Mobile has no screen that lists those places. Web has one at
`/account/favorites`. A later task adds them to the planning form; this task only lists them.

## Behaviour

- Entry: Profile → "Du lịch & Cá nhân" → "Địa điểm yêu thích". Route `/traveler/favorites` (Traveler only).
- Calls `GET /api/v1/pois/favorites?page&pageSize` (page size 20, newest favorite first, inactive places already
  filtered out by the API).
- Shows the place card used on Explore. Scrolling near the end loads the next page. Pull to refresh.
- Tapping a card opens the place detail. Coming back reloads the list (the heart may have been turned off there).
- Each card has a red heart button beside the name (tooltip "Bỏ yêu thích", spinner while removing). The place leaves the list once the API confirms; a failure keeps it and shows a
  message. A second tap while removing is ignored.
- States: loading skeleton, error with "Thử lại", empty with a button to Explore.

## Out of scope

Adding favorites to the planning form, hearts on Explore cards, city filter, preference ranking.

## Acceptance

1. A traveler with favorites sees them, newest first, and more load on scroll.
2. Tapping the red heart removes the place; a failed call keeps it and says so.
3. No favorites → empty state with a way to Explore.
4. Network failure on first load → error with retry.
