# Stage unlock and offline progress

The stage map now uses the existing progression source instead of treating every numbered tile as immediately playable.

For authenticated players, the current stage and completed-stage count are read from the caller's own user_game_progress row. The table's user_game_progress_select_self RLS policy restricts that read to the authenticated owner. The last successful response is cached with both the user ID and game ID in the cache key. An offline signed-in player only receives their own cached progression; the app never falls back to the guest row.

For guest play, stage progression is read from the existing local Drift local_game_progress table. Guest completions remain device-local and do not become cloud rewards.

Stages from 1 through current_stage_number are unlocked. Values are bounded to the 500-stage map; 501 represents completion of the complete generated pack. Locked stages remain visible but cannot be opened from the map. A refresh action reloads the latest progression after returning from a game.

The progress model has unit tests for the initial state, normal advancement, full completion, invalid bounds and non-stage values. No database tables, RPCs, migrations, published stage rows, or answer keys were changed.
