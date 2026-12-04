# Implementation Plan — Messenger Location Share, Chat Push & Chat UX Fixes

Branch: `feature/messenger-location-share` (branched from `origin/develop` in both `Capstone_BE` and `Capstone_Mobile`).

## Approved Decisions
1. **End-to-end scope:** Implement both `Capstone_BE` and `Capstone_Mobile`.
2. **Backend location session keying:** Generalize by `(conversationKind, conversationId)` for all 3 chat kinds (`travel_group`, `chat_group`, `direct`), mirroring `ItineraryShares`, while keeping existing `GroupLocationsController` (`/api/v1/travel-groups/{groupId}/...`) backwards-compatible and synced for `travel_group`.
3. **Stop sharing & Push content:** Stopping sharing is silent (no system message posted in thread). Push notifications show sender/group title and short message preview (with technical markers translated to human-readable Vietnamese).
4. **Combined UX scope:** Include the 3 added requirements (remove gray highlight & silent mark-read on back; unread count badges on thread list & Home/Operator AppBar; Messenger-style FCM push + foreground heads-up/tap deep-link) plus all audited chat UI/UX bug fixes.

## Phase 1 — Backend (`Capstone_BE`)
1. **Database-First SQL Migration (`database/migrations/20261204_add_conversation_location_sharing.sql`):**
   - Idempotent script creating `social.ConversationLocationSessions` and `social.LocationShares` (unique retry index on `(actor_id, client_request_id)`, `conversation_kind` check constraint for `travel_group`, `chat_group`, `direct`).
2. **Domain & Persistence:**
   - Add `ConversationLocationSession` and `LocationShare` entities in `TripMate.Domain/Entities/`.
   - Add EF configurations in `TripMate.Infrastructure/Persistence/Configurations/` with `.AsUtcDateTime2()` and `DbSet<>` on `IApplicationDbContext` & `ApplicationDbContext`.
3. **Application & API (`LocationShares`):**
   - Add MediatR commands/queries/handlers under `TripMate.Application/Features/LocationShares/` (`ShareLocation`, `GetLocationShare`, `GetActiveLocationSessions`, `GetConversationLocationSetting`, `UpdateConversationLocationSetting`, `PublishConversationLocation`, `GetConversationLocations`, `ClearConversationLocation`).
   - Add `LocationSharesController` (`api/v1/messaging/location-shares`) supporting all 3 conversation kinds, reusing SignalR hubs and triggering chat push notifications.
4. **Chat Push Notifications (FCM):**
   - Add `IChatPushNotifier` + `ChatPushMessageFormatter` in `TripMate.Application/Common/Interfaces/` (translates `tripmate:itinerary-share:*` and `tripmate:location-share:*` markers to friendly previews).
   - Add `FirebaseChatPushNotifier` in `TripMate.Infrastructure/Services/` reusing `PushDeviceTokens`, `IPushTokenProtector`, and `FirebaseMessaging.DefaultInstance` with Android channel `tripmate_chat_messages`.
   - Wire into `DirectConversationsController.Send`, `ChatGroupsController.Send`, `GroupMessagesController.SendMessage`, `ItinerarySharesController.Share`, and `LocationSharesController.Share`.
5. **BE Tests & Verification:**
   - Unit tests for `LocationShare` domain/handlers and `ChatPushMessageFormatter`.
   - Run `dotnet build TripMate.slnx` and targeted `dotnet test`.

## Phase 2 — Mobile (`Capstone_Mobile`)
1. **Location Share Domain, Data & Foreground Publisher:**
   - Add `location_share.dart`, `location_share_repository.dart`, `location_share_repository_impl.dart`, and `mapbox_static_map.dart` helper.
   - Extend `ForegroundGroupLocationPublisher` to manage conversation-keyed sessions (`ChatThreadRef`) on the single existing GPS stream without creating a second GPS loop.
2. **Location Share Card & Generalized Live Map Screen:**
   - Add `LocationShareCard` (`lib/features/messaging/presentation/widgets/location_share_card.dart`) showing sharer name + Mapbox static mini-map preview (with offline/no-token fallback), matching `ItineraryShare` card weight.
   - Add `ConversationLocationCubit` & `ConversationLocationPage` (scoped strictly to `ChatThreadRef`, with `WidgetsBindingObserver` permission refresh on resume and `GroupLocationMap`).
   - Wire `locationShareId(message.content)` into `MessagingMessageTile._buildTextCard()` (preserving `_ReadReceiptAvatar` for all card types) and add `Chia sẻ vị trí trực tiếp` to `_openToolsMenu` for `group`, `chatGroup`, and `direct`.
3. **Chat Push Notifications & Deep-Link Navigation:**
   - Add `ChatPushHint` parsing in `trip_push_messaging.dart` and `PushDeviceCoordinator` (`chatHints` stream + cold-start `getInitialChatHint`).
   - Create Android `tripmate_chat_messages` high-importance notification channel in `MainActivity.kt`.
   - Handle foreground chat push banner + tap-to-open exact `ChatThreadRef` in `TripMateApp`, `app_router.dart`, and `MessengerRoutePage` / `MessengerCubit`.
4. **Unread Count Badges & Back-Navigation Fix:**
   - Add `MessengerCubit.clearSelection()` and call it in `_backToThreads()` so mobile list no longer stays shaded gray or silently marks new messages read.
   - Improve thread list unread display (bold title/subtitle, timestamp, prominent red badge) and add total unread chat badge on `TravelerShellPage` and `OperatorShellPage` AppBar chat buttons.
5. **Audited Chat UI/UX Bug Fixes:**
   - Fix `NewChatGroupSheet` phone search label/keyboard to match BE `PhoneRegex`.
   - Fix inverted `_navigateToMatch` scroll math in reversed `ListView`.
   - Normalize share markers in thread search, message search, and thread preview.
   - Clear `_messageSearchController` & `_currentSearchMatch` on thread switch; hoist `_lastReadMessageIndex` & `_computeMatchIndices` out of `itemBuilder`.
   - Allow viewing `Quan trọng` in closed groups; hide dead `N thành viên >` tap for `TourOperator`; deduplicate AppBar back/forum & group-details icons; add `chatGroup` header affordance; show retry in tools menu on member load error; polish `_NewDirectSheet`; fix `LocationSharingPage` resume refresh & copyWith sentinel.
6. **Mobile Tests & Verification:**
   - Add/update unit & widget tests for `locationShareId`, `LocationShareCard`, `_buildTextCard`, `ConversationLocationCubit`, `ChatPushHint`, `MessengerCubit.clearSelection`, and UX fixes.
   - Run `flutter pub get`, `dart format --set-exit-if-changed .`, `flutter analyze`, and `flutter test`.
