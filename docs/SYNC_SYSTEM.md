# Sync and offline persistence

## Local-first storage
- Drift is initialized before Supabase so the game can open without internet.
- Game sessions are written to the local database.
- The session snapshot and outbox update are committed in one Drift transaction.
- Repeated unsynced snapshots for the same session are coalesced.
- Stage completion creates a local result record in the same transaction. For an authenticated account it also creates one idempotent completion outbox operation.
- Guest sessions and results remain local. They are not uploaded to whichever account may later sign in; explicit guest-account merge is not implemented.

## Connectivity
The sync worker checks the platform's connectivity state and then makes a real HTTP request to the configured Supabase Auth health endpoint with a timeout. A Wi-Fi/cellular interface by itself is not considered proof of internet access.

## Cloud synchronization
- `sync_game_session` accepts a snapshot only for a published stage/content version, verifies session ownership and uses an operation UUID recorded in `sync_receipts`.
- `complete_verified_stage` receives the completed stage answer and metrics. The server compares the submission with the private answer key, writes a verified result and grants baseline XP/coins once. A repeated stage completion does not grant another reward.
- Completion outbox operations are marked verified/rejected locally after the server result is received.
- Interrupted operations marked `syncing` are reset to `pending` on next start. Idempotency keys make retry safe after a response is lost.
- Retry uses capped exponential backoff; after repeated failures an operation is retained in a `failed` state for inspection.

## Limitations
- Current processors cover game-session snapshots and verified demo-stage completion only. Progress projections beyond the verified-stage SQL trigger, achievements/tasks, inventory, purchase receipts and other data types still need their own sync processors.
- Background execution after app termination is not guaranteed on iOS or Web.
- Guest-to-account merge and conflict resolution are not yet implemented.
- Server answer checking is not full anti-cheat: the app does not yet submit a signed/verifiable move transcript for every game.
- The current cloud library has one starter stage per game, not full stage packs.