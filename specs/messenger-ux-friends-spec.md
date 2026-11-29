# Mobile messaging and friendships

Scope: preserve the real messaging APIs and SignalR flow, add a friends panel
and active-account discovery through the existing display-name search. Use the
TripMate theme. Direct chat remains available regardless of friendship.

Acceptance:
- GET `/api/v1/friendships` maps the supplied array contract; PUT
  `/api/v1/friendships/{otherUserId}` sends one explicit action and requires 204.
- Only pending recipients accept/decline; only pending senders cancel.
  Accepted relationships can be removed after confirmation. History is retained.
- Loading, empty, failure and explicit retry states are visible. Closing screens
  or changing search terms invalidates stale async responses.
- Inbox includes unread filtering and clear back navigation, including deep links.
- Fonts and sizes come from the current theme. No mock product data.

Validation: domain authorization, transport contract/error handling, Cubit races,
and meaningful widget navigation/action tests. Run checks sequentially; no
emulator, commits, pushes, or changes outside this worktree.
