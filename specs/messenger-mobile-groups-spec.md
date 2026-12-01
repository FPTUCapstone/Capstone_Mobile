# Mobile messenger groups

User-authorized implementation on feature/khanhpq-messenger-ux-friends; preserve
existing friendship work. Mobile only, no commit/push or emulator.

Acceptance: independent persistent groups use the exact BE contract in
../messenger-ux-be/specs/messenger-chat-groups-spec.md for creation (2–49 other
users selected by display-name search), listing, history, text send and read.
Separate conversation identities and pagination from travel groups and DMs.
Retain creation/send retry keys for the same payload after uncertain failures.
Use authenticated GroupChat invalidations; never join a travel room for an
independent group. Keep travel member/location/invitation and live GPS navigation
exclusive to travel groups. Invite-code entry opens existing UC23. Group senders
remain visible; compact controls retain accessible touch targets. Travel polls
and announcements have fixed access outside the message scroll.

Singer's follow-up specifies GET /chat-groups/{g}/members with userId,
displayName, avatarUrl and isHost, and the travel important-message query.
Integrate those reads and MessageUpdated refetches. Creator editor and voter sheets are connected to the validated edit/vote contracts.
Travel-group GPS uses the restored UC22 foreground publisher and dedicated server endpoints. Independent groups have no invented location/invite endpoints.

Plan: add contract/routing/domain tests first; extend chat kind, DTO, repository,
use cases, Cubit and realtime; add group creation sheet and travel entry points;
verify scoped format/analyze/messaging and relevant UC19/22/23 tests. No emulator;
parent owns Web. Perform spec compliance and code quality self-review.


Follow-up: UC22 is restored from the existing approved location-sharing branch with active-account/group checks. The messaging location action now opens the integrated setting screen. App lifecycle suspends/clears foreground positions in background or on sign-out; explicit opt-out clears server rows; server reads filter positions older than two minutes and require active membership. Permission alone is not a confirmed delivered fix. Device validation remains pending until the latest APK runs on Pixel_8.
