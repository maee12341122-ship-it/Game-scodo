# MIND ORBIT — verified implementation status

Last verified: 2027-01-01

## Connected resources
- GitHub: `maee12341122-ship-it/Game-scodo`, branch `main`.
- Supabase: existing project `culfutvnfyouaibyphtu` (Game scode).
- Existing free-tier project is reused. No paid service, replacement project, Node server, Edge Function or Firebase messaging integration was introduced.

## Supabase — verified state
- 50 migrations are recorded in the connected Supabase project. The 50 local SQL files now use the exact, unique 14-digit versions from the remote migration ledger, so local and remote versions are aligned. One first-correct challenge migration had been recorded twice remotely; both recorded versions are represented separately in the repository without replaying or resetting data.
- 44 public application tables and 2 private validation tables exist; RLS is enabled on all 46.
- 50 public RLS policies are present.
- 12 games each have 501 published stages (500 generated plus the original starter stage): **6,012 published stages in total**.
- 6,012 private answer-key rows are present, matching the published stage count; all have a non-empty answer hash.
- A direct count found 0 public stage rows with solution/placement/winning-path metadata keys.
- A database check constraint prevents solution-bearing keys being reintroduced into public `rating_metadata`.
- Private answer/validation tables have explicit deny-all RLS policies for API roles. Authenticated users can call the protected verification RPC; anonymous users cannot. Client roles cannot directly read answer keys or directly update XP, level, wallets, inventory, challenge results or challenge events.
- Supabase Security Advisor currently returns no security findings. RLS is enabled on all 46 application tables; the two private tables have explicit deny policies.
- Public schema currently has zero SECURITY DEFINER functions; privileged logic is in the private schema with public invoker wrappers where an RPC is required.
- Daily challenge rewards are issued by a private trigger only after a matching verified-stage result. Entry state and reward changes commit atomically and are idempotent.
- Friend challenges select a current published stage that neither participant has completed. Results are created only from verified stage results and successful server-recorded attempts. `first_correct` challenges close at the first verified result; fewest-errors, fewest-moves and composite-score challenges wait for both accepted participants. Acceptance can backfill a participant's earlier verified result.
- Structural RLS/security assertions, synthetic two-user business workflow (purchase idempotency, friend requests, normal and first-correct challenges, winner selection and in-app notifications), and content-pack integrity assertions completed successfully (empty result sets; no raised assertion). Preference suppression for friend-request notifications was also tested with temporary accounts and passed; temporary QA accounts were removed.
- Shop, achievement, badge, task, companion and social catalogs/RPC foundations are present. Store items use in-game coins; real-money platform billing is not implemented.

## Content packs
Each game has a generated pack of 500 stages in addition to its original starter stage:
- Sudoku, Futoshiki, Nonogram, Kakuro, Shikaku and Skyscrapers.
- Memory Match, Battleships, Sokoban, Rush Hour, Laser Lab and Tangram.

Important content-quality qualifications:
- The 500 Kakuro levels use uniquely solvable 2×2 sum grids; this is a proof-oriented starter format rather than a full-size commercial Kakuro catalogue.
- Sokoban uses verified one-cell-wide corridors with 1–5 pushes; it is a valid introductory progression but not a broad library of box-pushing mechanics.
- Rush Hour uses a blocker/target-car structure with a two-move minimum solution, varied by board size and position; it is not a collection of deeply interlocking traffic jams.
- Laser Lab uses one-mirror reflection puzzles with a unique valid orientation.
- Tangram uses the classic seven tans, shows a preview of the selected piece, and validates a no-gap/no-overlap square tiling. The 500 generated stages vary scale, board position and global orientation; they reuse the same square silhouette rather than 500 distinct silhouettes.
- Several other generated packs are deterministic starter generators and still need editorial review, wider puzzle variety, difficulty calibration and independent solver benchmarking before commercial release.

## Flutter application
- Arabic-first Material 3 shell, GoRouter, Drift local storage, Android Gradle project and Codemagic workflows for Debug APK, signed Release APK, AAB and Web.
- All 12 games have a route, playable starter interface, a 500-number stage map and stage-number navigation.
- Seven-piece classic Tangram replaced the earlier four-triangle demo screen.
- Engine tests cover game rules, movements and snapshots. Generated-pack tests validate the 500-stage packs and their seeded solution conditions.
- Every game persists/restores a local session. Guest stage progress stays local and is deduplicated by player/stage; authenticated completion is queued for server verification.
- Sessions save the active content version, so stage-session sync targets the published version rather than a hard-coded version 1.
- Drift schema v4 upgrades local installations from v1, v2 and v3; dedicated migration tests preserve sessions and account-owned purchases while isolating unowned legacy purchase requests as local-only. These migration tests are part of the Flutter test suite.
- The shop caches the latest catalog, wallet display and owned/equipped state for offline viewing. Offline purchases are requests only: they do not grant ownership or spend currency until the signed-in account is checked by the server's protected `purchase_cosmetic` RPC. Foreground purchases persist a stable idempotency key before the RPC; an uncertain response is retried with the same key. The server binds each key to one item and rechecks it after locking the wallet, preventing duplicate debits under concurrent retries or key reuse for a different item.
- Authentication UI supports email/password sign-up, sign-in, password recovery and guest play. Recovery redirect URLs still need allow-listing and end-to-end email delivery verification.
- Player dashboard shows profile, wallet, statistics, tasks, achievements and badges. Shop and equipment actions call protected RPCs.
- The player dashboard caches the last successfully loaded account snapshot locally and restores it when the network is unavailable. Cached wallet values remain informational; the client does not spend or grant cloud currency offline.
- The notifications page caches up to 100 notifications for the active account, marks reads locally, and exposes a retry action for pending read receipts.
- Notification read updates and mark-all-read actions are saved to the outbox for the signed-in account and sent to the user-owned notification rows after connectivity returns.
- Completed task reward requests can be queued locally with a stable UUID, deduplicated by task, bound to the creating account and sent through the existing protected claim_task_reward RPC. Unlocked achievement reward claims are also queued and verified through the existing idempotent claim_achievement RPC. Notification read updates are queued per notification and owner. Transiently failed operations can be retried with the same UUID; requests remain bound to their original account. The UI displays pending, verified and rejected states; no local XP or coins are granted before server confirmation.
- All twelve game screens now expose a shared hint action. Release builds do not show a mock ad or grant free hints. Debug builds contain only a mock rewarded-ad dialog. Sokoban and Rush Hour use bounded search for a first solution move; Futoshiki, Kakuro and Skyscrapers derive candidates from their constraints; Laser Lab checks mirror orientation; Memory Match can identify a pair; other games provide their current engine guidance.
- Settings now persist theme mode and accessible text scale locally. Theme mode can sync to the account's user_settings row when signed in; text scale stays device-local.
- Social screens provide player search, friend requests, block/remove, friend challenges across the 12 games, verified challenge results, winner display, daily/weekly challenge summaries and leaderboard data.
- Daily challenge assignment and verified completion/rewards are connected to Supabase.
- In-app notifications are inserted server-side for friend requests and responses, challenge invitations/acceptances/completions, daily challenge completion, achievement unlocks and task reward claims. Notification preferences are enforced before insertion; notification events are deduplicated. Push notifications are not implemented.

## Build verification
- GitHub Actions pins JDK 17 and passes the public Supabase URL/publishable key to Android and Web builds. Codemagic defines Debug APK, signed Release APK, AAB and Web workflows.
- Earlier CI completed Flutter analysis, tests, Web release build, Android debug APK assembly and artifact upload successfully, before the latest changes.
- Latest CI result must be read from the Actions run for the current main commit. A successful analyzer/test/Web build is not a complete green run until Android Debug APK assembly and both artifact uploads also finish.
- No signed Release APK/AAB has been produced through Codemagic in this work.

## Remaining production work
- Visual polish, tutorials, accessible controls, richer game-specific mechanics and deeper help are still needed across the 12 game screens.
- Stage-pack editorial review, genuinely diverse puzzle patterns, difficulty calibration and independent solver benchmarking remain necessary; 6,012 database rows do not by themselves certify 6,012 production-quality puzzles.
- The full tournament lifecycle and richer real-time social updates/notifications are incomplete.
- Full companion artwork, animated companions, cosmetic artwork and a draggable companion overlay are not included.
- Guest-to-account progress merge and cross-device conflict resolution are not implemented.
- Offline processors cover sessions, verified stage completions, account-scoped cosmetic purchase requests, task reward claims, unlocked achievement reward claims and owner-scoped notification read updates. The signed-in notification page caches the last 100 notifications per account and overlays pending local read receipts. Offline social changes, local achievement progress and general inventory projections remain incomplete.
- Time/streak challenges need stronger server-side activity evidence.
- Google Play/App Store billing, refunds and real-money purchases are not implemented.
- Email confirmation, SMTP delivery and native password-recovery deep links need end-to-end verification.
- An iOS project and device-level iOS tests are not present; Android/Web device tests also remain.
- A signed Release APK/AAB requires a permanent Android keystore uploaded to Codemagic with reference name `mind-orbit-release-key`. No signing key is stored in GitHub.

**Do not start a release build until the latest CI run passes and the remaining production limitations are understood.** A generated pack count or passing analyzer is not proof of production readiness.
