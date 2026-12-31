# Sync and offline persistence

## Local-first storage
- Drift is initialized before Supabase; local play does not require an internet connection.
- Game sessions are written to Drift, and session/outbox writes are committed in one transaction.
- Repeated unsynced snapshots for the same session are coalesced.
- Local result identity is stable per owner and stage, so reopening or restarting the same stage does not increase guest stage progress repeatedly.
- Guest completions update device-local progress only. They do not create cloud reward operations and are not silently attached to a future account.
- An authenticated completion stores one local result and a UUID-keyed outbox operation for server verification.
- The local Drift schema is version 4. It upgrades previous installations with fields needed to bind pending purchases to the account that created them.

## Connectivity and retries
- The sync worker checks platform connectivity and then probes the configured Supabase Auth health route with a timeout. A Wi-Fi/cellular interface alone is not treated as internet availability.
- Interrupted `syncing` operations are reset to `pending` on startup.
- Failed requests use capped exponential backoff; after repeated failures the operation remains in a `failed` state for inspection. The task, achievement and notification repositories can explicitly requeue a failed operation with its original UUID.
- Session snapshots, stage completions, cosmetic purchase requests, task reward claims, achievement reward claims and notification read updates use separate operation types and stable idempotency keys.

## Cloud verification
- `sync_game_session` verifies session ownership and published stage/content version, with an operation UUID stored in sync receipts.
- `complete_verified_stage` checks a submitted final-state answer against the private answer key, writes a verified result and grants baseline XP/coins once.
- `purchase_cosmetic` verifies the signed-in user's wallet and catalog eligibility before recording ownership. Offline purchase requests remain local-only until the server confirms them.
- `claim_task_reward` and `claim_achievement` verify account/task or account/achievement state in Supabase before issuing rewards. The same local operation is retried after transient failure; permanent rejection never creates local currency or XP.
- `mark_notification_read` updates only the notification row matching both the notification ID and the signed-in owner ID. The RLS policy also restricts all row mutations to the authenticated owner.
- A rejected or underfunded purchase is marked rejected; it never creates local ownership or a local currency spend.
- The account ID is stored with each queued purchase and task claim, achievement claim and notification read. The sync worker leaves an operation pending when another account is signed in, then retries it when the owning account returns.
- The player dashboard caches the last server-confirmed profile, wallet, task, achievement and badge snapshot in local Drift settings for offline viewing. The cache is informational only; it does not provide offline wallet spending.
- The client cannot read private answer keys or write wallet balances directly.
- Retried or duplicate stage completion and purchase operations use idempotency keys to avoid duplicate rewards or purchases.
- Older v2 stage-result outbox rows that used the session UUID as the entity ID remain readable by the current sync worker.

## Limitations
- Current processors cover game-session snapshots, verified-stage completion, cosmetic purchase intents, task reward claims, unlocked achievement reward claims and notification read receipts. Inventory projections, notification preference changes and social changes still need their own complete offline processors.
- Guest-to-account merge and cross-device conflict resolution are not implemented.
- Background execution after app termination is not guaranteed on iOS or Web.
- Server answer checking is not full anti-cheat: no signed/verifiable move transcript is submitted for every game.
- The client game screens currently use deterministic local generators for their stage packs; the Supabase catalog is the authoritative verification/reward catalogue. Content download/update management and cache version migration across devices still need more work.
