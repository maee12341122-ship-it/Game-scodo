# Arabic and English localization status

The app language preference is stored locally and controls MaterialApp locale and text direction. Arabic and English are supported. The settings screen and stage map labels are translated. The language preference is currently device-local and is not synchronized through the user_settings table.

All twelve gameplay screens now use the active locale for their visible game instructions, status messages, stage and difficulty labels, tooltips, actions, controls, counters, and Tangram piece names. The shared gameText helper selects Arabic or English from the current BuildContext locale. The test suite includes a widget test that switches the locale and verifies that game copy changes accordingly.

Stage-map difficulty names are loaded from the current published content version in Supabase and cached locally. The stage map uses the authenticated user's own progress row under the existing self-only RLS policy, or the device-local guest progress when no user is signed in. Authenticated progress caches are scoped by user ID and game ID; guest progress is never used as a fallback for an authenticated account.

The translation pass covers UI copy in all 12 games. It does not change puzzle rules, generated content, solutions, progression records, or Supabase schema. Full editorial review of game instructions and visual QA in native Android/iOS devices are still required before commercial release.
