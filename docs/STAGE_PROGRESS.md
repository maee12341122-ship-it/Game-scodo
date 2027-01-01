# Stage unlock and offline progress

The stage map reads progression from the authenticated player's own
`user_game_progress` row. The table's `user_game_progress_select_self` RLS
policy restricts the read to the authenticated owner. The last successful
response is cached with both the user ID and game ID in the cache key. An
offline signed-in player only receives their own cached progression; the app
never falls back to the guest row.

For guest play, progression is read from the local Drift
`local_game_progress` table. Guest completions remain device-local and do not
become cloud rewards.

Stages from 1 through `current_stage_number` are unlocked, bounded to the
500-stage map. Value 501 represents completion of the complete generated pack.
Locked stages remain visible but cannot be opened from the stage map. A refresh
action reloads the latest progression after returning from a game.

## Server-side enforcement

The stage map is not treated as a security boundary. The
`enforce_stage_unlock_order_before_insert` trigger checks every verified
`stage_results` insert against the player's current game progression. If the
player has no progress row, only stage 1 is eligible. A later stage is rejected
with `stage_locked` until all preceding progression has been recorded by a
verified completion. The trigger serializes the check with the player's wallet
and progress row, so concurrent submissions cannot race to skip the order.
Failed attempts and rejected locked-stage submissions do not create verified
results or grant rewards.

The SQL regression test
`supabase/tests/stage_unlock_order_test.sql` verifies that stage 2 is blocked
before stage 1, stage 1 unlocks stage 2, stage 2 then unlocks stage 3, and
replaying a completed stage cannot grant a duplicate reward.

Guest progress remains local and account progress is advanced by the verified
database completion transaction. Private answer keys, published stage content,
existing progress rows, and existing reward data are not rewritten by this
guard migration.

## Friend challenge eligibility

A friend challenge is created only when the selected stage is already unlocked
for both participants. The database checks each participant as the challenge is
created; an invitation for a stage beyond either player's verified progress is
rejected with `challenge_stage_locked`. This prevents sending an invitation
that the recipient cannot yet play. The app reports that both players must have
access to the selected stage.
