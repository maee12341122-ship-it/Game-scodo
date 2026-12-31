# Sync and offline persistence

## Local-first storage
- Drift is initialized before Supabase; local play does not require an internet connection.
- Game sessions are written to Drift, and session/outbox writes are committed in one transaction.
- Repeated unsynced snapshots for the same session are coalesced.
- Local result identity is stable per owner and stage, so reopening or restarting the same stage does not increase guest stage progress repeatedly.
- Guest completions update device-local progress only. They do not create cloud reward operations and are not silently attached to a future account.
- An authenticated completion stores one local result and a UUID-keyed outbox operation for server verification.

## Connectivity and retries
- The sync worker checks platform connectivity and then probes the configured Supabase Auth health route with a timeout. A Wi-Fi/cellular interface alone is not treated as internet availability.
- Interrupted `syncing` operations are reset to `pending` on startup.
- Failed requests use capped exponential backoff; after repeated failures the operation remains in a `failed` state for inspection.
- Session snapshots and stage completions use separate operation types and idempotency keys.

## Cloud verification
- `sync_game_session` verifies session ownership and published stage/content version, with an operation UUID stored in sync receipts.
- `complete_verified_stage` checks a submitted demo-stage answer against the private answer key, writes a verified result and grants baseline XP/coins once.
- The client cannot read private answer keys or write wallet balances directly.
- Retried or duplicate stage completion requests cannot award the same user/stage twice.
- Older v2 stage-result outbox rows that used the session UUID as the entity ID remain readable by the current sync worker.

## Limitations
- Current processors cover game-session snapshots and verified demo-stage completion. Progress projection beyond the verified-stage SQL trigger, achievements/tasks, inventory, purchase receipts and other entities still need their own complete offline processors.
- Guest-to-account merge and conflict resolution are not implemented.
- Background execution after app termination is not guaranteed on iOS or Web.
- Server answer checking is not full anti-cheat: no signed/verifiable move transcript is submitted for every game.
- The cloud library contains one starter stage per game, not the complete stage library.
