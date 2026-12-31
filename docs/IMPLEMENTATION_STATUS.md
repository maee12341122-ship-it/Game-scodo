# MIND ORBIT — verified implementation status

Last verified: 2026-12-31

## Connected resources
- GitHub: `maee12341122-ship-it/Game-scodo`, branch `main`.
- Supabase: existing project `culfutvnfyouaibyphtu` (Game scode).
- Existing project/free-tier setup is reused. No paid service, replacement project, Node server, Edge Function or Firebase messaging integration was introduced.

## Supabase — verified state
- Migrations `202612310001` through `202612310035` are applied.
- 44 public application tables and 2 private validation tables exist; RLS is enabled on all 46.
- 50 public RLS policies are present.
- 12 games each have 501 published stages (500 generated plus the original starter stage): **6,012 published stages in total**.
- 6,012 private answer-key rows are present, matching the stage count.
- A direct count found 0 public stage rows with solution/placement/winning-path metadata keys.
- A database check constraint prevents solution-bearing keys being reintroduced into public `rating_metadata`.
- Private answer/validation tables remain default-deny to API roles. Authenticated users can call the protected verification RPC; anonymous users cannot. Client roles cannot directly update XP, level, wallets or inventory.
- Daily challenge rewards are issued by a private trigger only after a matching verified-stage result. Entry state and reward changes are committed atomically and are idempotent.
- Structural RLS/security SQL assertions and the synthetic two-user business workflow smoke test both completed successfully (empty result set; no raised assertion).
- Shop, achievement, badge, task and social catalogs/RPC foundations are present. Store purchases use in-game coins only, not real-money platform billing.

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
- All 12 games have a route, playable starter interface and stage-number navigation for the generated pack.
- Seven-piece classic Tangram replaced the earlier four-triangle demo screen.
- Engine tests cover game rules, movements and snapshots. Generated-pack tests validate the 500-stage packs and their seeded solution conditions.
- Every game persists/restores a local session. Guest stage progress stays local and is deduplicated by player/stage; authenticated completion is queued for server verification.
- Supabase checks submitted final-state payloads against private answer keys and grants baseline rewards once. This is not a signed move transcript and is not full anti-cheat.
- Drift v2 upgrades existing local installations.
- Authentication UI supports email/password sign-up, sign-in, password recovery and guest play. Recovery redirect URLs still need to be allow-listed and end-to-end tested in Supabase.
- Player dashboard shows profile, wallet, statistics, tasks, achievements and badges. Shop and equipment actions call protected RPCs.
- Social screens provide player search, friend requests, blocking/removal, friend challenges, daily/weekly challenge summaries and leaderboard data.
- Daily challenge assignment and verified completion/rewards are connected to Supabase.

## Build verification
- GitHub Actions pins JDK 17 and passes the public Supabase URL/publishable key to Android and Web builds. Codemagic also passes the same public configuration.
- Earlier CI completed Flutter analysis, tests, Web release build, Android debug APK assembly and artifact upload successfully, before the latest generated content additions.
- The latest CI run is still being validated. The current revision must pass analysis, all engine/generator tests, Web release build, Android debug APK assembly and artifact upload before it can be called debug-build-ready.
- No signed Release APK/AAB has been produced through Codemagic in this work.

## Remaining production work
- Visual polish, tutorials, accessible controls, level maps, game-specific help and richer mechanics are still needed across the 12 game screens.
- Stage-pack editorial review, true uniqueness/solver evidence for all nontrivial generators, more diverse puzzle patterns and calibrated progression remain necessary; 6,012 database rows do not by themselves certify 6,012 production-quality puzzles.
- The full tournament/challenge-result lifecycle and rich real-time social interactions are incomplete.
- Full companion artwork, animated companions, cosmetic artwork and a draggable companion overlay are not included.
- Guest-to-account merge, cross-device conflict resolution and offline sync for all entities (shop, tasks, achievements, social, inventory) are incomplete.
- Time/streak challenges need stronger server-side activity evidence.
- Google Play/App Store billing, refunds and real-money purchases are not implemented.
- Email confirmation, SMTP delivery and native password-recovery deep links need end-to-end verification.
- An iOS project and device-level iOS tests are not present; Android/Web device tests also remain.
- A signed Release APK/AAB requires a permanent Android keystore uploaded to Codemagic with reference name `mind-orbit-release-key`. No signing key is stored in GitHub.

**Do not start a release build until the latest CI run passes.** A generated pack count or passing analyzer is not proof of production readiness.
