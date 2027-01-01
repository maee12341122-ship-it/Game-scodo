# Arabic and English localization status

The app language preference is stored locally in Drift and controls the MaterialApp locale and text direction. Arabic and English are supported. The language choice remains device-local and is not synchronized through the Supabase user_settings table.

## Localized application surfaces

- Main game library: game names, introductory copy, progress descriptions, and navigation tooltips.
- Settings: language selector, theme, accessibility text size, and account/sync labels.
- Stage map: game names, actual published difficulty labels, completion count, unlocked-through count, locked-stage indicators, refresh action, and navigation copy.
- All twelve gameplay screens: instructions, status messages, stage/difficulty labels, tooltips, buttons, counters, directional controls, and Tangram piece names.
- Hint flow: hint type selection, hint levels, solver feedback, unavailable-hint explanations, and the Debug-only mock rewarded-ad dialog.
- Account and password reset: form labels, validation feedback, account creation, sign-in, password recovery, and guest-play copy.
- Player profile: tasks, achievement and badge titles/descriptions, reward states, account status, statistics, and navigation.
- Shop: item names/descriptions when English catalog fields exist, rarity labels, purchase/equip actions, balances, and offline/server-verification states.
- Friends and challenges: game/difficulty labels, challenge pickers/results, invitation actions, rankings and empty/error states.
- Notifications: title/body locale columns, preferences, read/unread actions, sync/retry messages, and empty/error states.

The shared gameText helper selects Arabic or English using the active BuildContext locale. A widget test verifies that its output changes when the application locale switches between Arabic and English. The app-settings controller tests verify persistence and reject unsupported language codes.

## Data and fallback behavior

When a server catalog provides title_en or description_en, the English interface prefers those fields. If an English field is absent, some catalog surfaces fall back to the Arabic field rather than hiding the item. Player-entered display names and usernames are intentionally shown as entered and are not machine-translated. Notifications prefer title_en and body_en, with Arabic fallback for older records that do not contain those columns.

Stage-map difficulty names come from the current published content version in Supabase and are cached locally. The map uses the authenticated user's own progress row under the existing self-only RLS policy, or the device-local guest progress when no user is signed in. Authenticated progress cache keys are scoped by user ID and game ID; guest progress is never used as an authenticated fallback.

## Scope and release qualification

This is a presentation/localization change. It does not modify puzzle rules, generated stage content, stage IDs, solutions, reward logic, progression records, database schema, migrations, or Supabase data. The language preference is device-local.

The automated suite checks localization helper behavior, app preference persistence, static analysis, widget/unit tests, the generated-pack audit, Android Debug APK, and Web Release. Editorial review of every translated string, screen-reader/accessibility review, and visual QA on physical Android/iOS devices remain necessary before commercial release. iOS builds, production push notifications, real ad SDK integration, real-money billing, and signed store release configuration remain separate production tasks.
