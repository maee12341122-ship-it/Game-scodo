# Arabic and English UI status

The application now stores the selected app language locally as an app preference. Arabic and English are the supported language codes. The selected locale drives MaterialApp directionality and the language-aware labels in the game library, settings screen, and stage map.

The stage map reads each published stage's difficulty from the current content version in Supabase and stores the returned stage-to-difficulty map in local settings. When network access is unavailable, it falls back to the last cached map. This prevents the stage map from guessing difficulty based only on the stage number, which would mislabel several current packs.

The language preference is device-local at this stage; it is not synchronized through the user_settings table.

Important limitation: the twelve gameplay screens still contain many Arabic-only status messages, instructions, controls, and accessibility labels. Therefore, this change enables language selection and translates the settings and stage-map surfaces, but it does not complete end-to-end English localization. The remaining gameplay text needs a separate localization pass with widget tests for each engine.
