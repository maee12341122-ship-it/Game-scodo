# MIND ORBIT

Flutter + Dart puzzle collection for Android, iOS and Web.

## Current implementation
- 12 playable puzzle engines with local session persistence and generated stage packs.
- Supabase Auth, protected stage verification, wallet rewards, tasks, achievements, social/challenge foundations and shop.
- Drift local persistence and idempotent sync for sessions, verified stage results, cosmetic purchases, task and achievement reward claims, and notification read status.
- Arabic-first Material 3 interface with persistent theme and text-scale settings.
- GitHub Actions checks analysis, tests, Web Release and Android Debug APK.

See [docs/IMPLEMENTATION_STATUS.md](docs/IMPLEMENTATION_STATUS.md) for verified scope and remaining production work.

## Constraints
- Flutter/Dart client; Supabase PostgreSQL/Auth/Realtime.
- Drift for offline-first local persistence.
- No Node.js, Firebase, Edge Functions, or separate backend.
- Never commit secrets, signing keys, or service-role credentials.
