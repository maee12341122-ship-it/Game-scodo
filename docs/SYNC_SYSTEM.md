# Sync and offline persistence

## Local-first rules
- Drift is initialized before Supabase.
- Each Sudoku board update is saved locally.
- The local write and outbox update occur in a single Drift transaction.
- Pending snapshots for one unsynced session are coalesced instead of accumulating old snapshots.
- Guest sessions have no cloud user binding and are deliberately not uploaded to whichever account may later sign in.
- Guest-to-account merge must be an explicit conflict-aware operation; it is not yet implemented.

## Online probing
The sync manager checks the platform connectivity state and then performs an actual HTTP request against the configured Supabase Auth health route with a timeout. Wi-Fi or a cellular interface alone is not treated as proof of internet access.

## Current synchronization scope
The first RPC, `sync_game_session`, accepts an authenticated player's snapshot only for a published stage/content version. Each operation carries a UUID idempotency key stored in `sync_receipts`. The RPC verifies session ownership and will not downgrade a completed cloud session to in-progress.

Retries use capped exponential backoff. Failed operations remain on the device and become inspectable after the retry limit; they are not deleted. Sync is retried at app launch, connectivity changes, Auth changes and while the app is foregrounded.

## Limitations
- Background execution after app termination is not guaranteed on iOS or Web.
- The current adapter handles game-session snapshots only.
- Progress, achievement, task-event, inventory and purchase queues still require their own processors and conflict rules.
- The sample Sudoku stage is the only published content stage at this time.
