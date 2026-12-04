# Share location in chat (Messenger-style)

Scope: let a user share their live location as a message bubble inside a chat
thread — both Travel Group chat (`ChatKind.group`) and 1-1 Direct chat
(`ChatKind.direct`) — the same way Facebook Messenger does it. The bubble shows
the sharer's name and a mini-map preview; tapping it opens the full live
group-location map for that thread.

Decisions already made by the developer (do not re-litigate):
1. Both group chat and 1-1 direct chat must support this (not group-only).
2. Sharing creates an actual message in the chat timeline (a "location card"),
   not just a shortcut button that jumps away silently.
3. The card shows: sharer's display name + a mini-map preview image.

## Current state (read before designing)

- Live location sharing already exists, but only for Travel Groups, keyed by
  `groupId`: `GroupLocationRepository` (`lib/features/traveler/domain/repositories/group_location_repository.dart`)
  — `getEnabledGroupIds`, `getSetting(groupId)`, `updateSetting(groupId, enabled)`,
  `getLocations(groupId)`, `publish(groupId, DeviceGroupLocation, sessionVersion)`,
  `clear(groupId)`. The live map screen is `LocationSharingPage` /
  `GroupLocationMap` (`lib/features/traveler/presentation/pages/location_sharing_page.dart`,
  `.../widgets/group_location_map.dart`).
- `ChatThreadRef.id` for `ChatKind.group` **is** the Travel Group id — see
  `itinerary_share_repository_impl.dart:88` (`ChatKind.group => 'travel_group'`)
  and `messaging_repository_impl.dart` (many `thread.kind == ChatKind.group`
  checks). So for group chats, the existing `GroupLocationRepository` can be
  reused as-is with `thread.id`.
- For `ChatKind.direct` (1-1) there is **no backend concept** of a location
  sharing session today — `GroupLocationRepository` is hard-keyed to a Travel
  Group id, not to an arbitrary chat thread. This is the main backend gap:
  decide whether to (a) generalize the existing session concept to key by
  `(ChatKind, threadId)` instead of bare `groupId`, or (b) add a parallel
  "direct location share" session on the backend with the same shape. Prefer
  (a) for one code path on both FE and BE, unless BE constraints make (b)
  cheaper — confirm with backend owner before writing the plan.
- There is already a proven pattern for "a special card rendered from a plain
  text message" — **do not add a new `ChatMessageType` enum value** (that
  touches the wire format, SignalR real-time payloads, and both chat kinds'
  send/receive paths). Follow the itinerary-share precedent instead:
  - `lib/features/messaging/domain/entities/itinerary_share.dart`: a marker
    string embedded in normal message `content`, matched by
    `itineraryShareId(content)` via a regex
    (`tripmate:itinerary-share:<uuid>`), only when it is the *entire* message
    content.
  - `lib/features/messaging/presentation/widgets/messaging_message_tile.dart`
    `_buildTextCard()` (around line 163): checks `itineraryShareId(message.content)`
    first; if present, renders a dedicated share card widget (backed by
    `ItineraryShareRepository`) instead of plain text.
  - Mirror this for location: a `tripmate:location-share:<shareId>` marker,
    a `locationShareId(content)` helper, a `LocationShareRepository`, and a
    new case in `_buildTextCard()` that renders the mini-map card instead of
    plain text when the marker matches.
- Sending a location share message still needs the same device-side publish
  loop used by groups today — reuse
  `lib/features/traveler/data/services/foreground_group_location_publisher.dart`
  (`ForegroundGroupLocationPublisher`) rather than writing a second GPS
  sampling path.

## Required behavior

- A "Share location" action in the chat composer (both group and direct
  threads) starts live sharing for that thread and posts one location-card
  message announcing it (sender name + mini-map preview thumbnail of the
  sharer's current position).
- Tapping the card navigates to the live map for that thread (existing
  `LocationSharingPage`/`GroupLocationMap` for `ChatKind.group`; the
  equivalent generalized screen for `ChatKind.direct` once the backend gap
  above is resolved).
- Mini-map preview: reuse whatever static-map rendering approach already
  exists in the repo for previews (check Mapbox static image usage before
  introducing a new one) — do not embed a full interactive `MapboxMap` widget
  inside the message tile list.
- Stopping sharing mirrors today's group behavior (`updateSetting(.., false)`
  / `clear`) — decide whether stopping also posts a "stopped sharing" system
  note in the thread, or only changes the live map silently (not yet
  decided — raise this as an open question in the implementation plan for
  developer sign-off, do not guess).

## Acceptance

- Works for both `ChatKind.group` and `ChatKind.direct` threads.
- The location card shows the sharer's display name and a mini-map preview,
  matching the itinerary-share card's visual weight/placement in the tile.
- Tapping the card opens a live map scoped to that specific thread's shared
  locations only (never another thread's).
- No new `ChatMessageType` enum value; the marker-in-content pattern is used
  so existing SignalR/send/receive plumbing is untouched.
- Direct-chat location sharing does not silently reuse another user's Travel
  Group session — if the backend keys sessions by `(ChatKind, threadId)`,
  verify a direct thread's id never collides with a Travel Group id.

## Validation

- Unit/widget tests for the new `_buildTextCard` branch (marker detection,
  card rendering with name + preview, fallback to plain text when the marker
  is only part of a longer message).
- Cubit tests for starting/stopping a share from a direct thread and from a
  group thread.
- Repository-layer tests for whichever backend key strategy is chosen.
- Follow the repo's standard local verification: `flutter pub get`,
  `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test`.

## Before implementation starts

Per this repo's CLAUDE.md/AGENTS.md workflow: this spec needs developer
approval, then an implementation plan (`plans/messenger-location-share-plan.md`)
before any code is written — especially the backend session-keying decision
and the "stop sharing" system-note question flagged above, since both are
still open.
