# Architecture

## Target architecture
- Flutter + Dart client for Android, iOS and Web.
- Riverpod for application state.
- GoRouter for stable route configuration and deep links.
- Drift/SQLite for durable local-first state.
- Supabase Auth and PostgreSQL for cloud identity and authoritative shared state.
- PostgreSQL functions and constraints for sensitive atomic operations.
- No Node.js, Firebase, Edge Functions, or separate backend.

## Layers
1. Presentation: responsive screens, game boards and accessible controls.
2. Application: Riverpod controllers and use cases.
3. Domain: game engines, rules, stage models, scoring and hint providers.
4. Data: Drift DAOs, Supabase repositories and sync adapters.
5. Infrastructure: connectivity probe, retry policy, telemetry and content packs.

## Game engine boundary
Each game engine must be pure Dart and testable without Flutter widgets. Engines expose game-specific legal moves, validation, snapshot/restore and completion evaluation. Shared interfaces must not force nonsensical operations on a game.

## Offline-first invariants
- Persist a meaningful move locally before acknowledging it in the UI.
- Keep local projections separate from cloud-authoritative wallet and ownership.
- Use UUID idempotency keys for outbound events.
- Never delete an outbox event until the server confirms acceptance.
- A Realtime disconnect must not block single-player gameplay.

## Security invariants
- Never ship service-role or secret keys in the app.
- Enable RLS on every exposed table.
- Never expose private answer keys through the Data API.
- Reward, purchase and challenge authority must be enforced in PostgreSQL.
