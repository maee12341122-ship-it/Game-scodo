# Codemagic setup

## Add the repository
1. Sign in to Codemagic and add `maee12341122-ship-it/Game-scodo`.
2. Configure the app to use the committed root file `codemagic.yaml`.
3. Select `mind_orbit_android_debug_apk` for the first build. It needs no release keystore and produces an installable debug APK.
4. Select `mind_orbit_web_release` for a Web build.

## Persistent Android release signing
The signed APK and AAB workflows reference the Codemagic Android keystore identity named exactly `mind-orbit-release-key`.

1. Use the existing upload/release keystore if this app already has a published identity. Otherwise decide on a new permanent signing identity and keep a separate secure backup.
2. In Codemagic Team settings → codemagic.yaml settings → Code signing identities → Android keystores, upload the keystore.
3. Set its reference name to `mind-orbit-release-key`.
4. Enter the keystore password, key alias and key password in Codemagic's protected signing configuration.
5. Run `mind_orbit_android_release_apk` for a signed APK or `mind_orbit_android_release_aab` for a Play Store bundle.

Codemagic injects the signing credentials as `CM_KEYSTORE_PATH`, `CM_KEYSTORE_PASSWORD`, `CM_KEY_ALIAS`, and `CM_KEY_PASSWORD`. The keystore must remain the same for future app updates. It is not stored in GitHub.

## Public Supabase client configuration
The workflows use the selected project URL and its publishable API key. These are client-side public configuration values protected by RLS. No service-role key, secret key, database password, SMTP password, GitHub token or signing key is in the source repository.

## Artifacts
- Debug APK: `build/app/outputs/flutter-apk/app-debug.apk`
- Signed release APK: `build/app/outputs/flutter-apk/app-release.apk`
- Signed release bundle: `build/app/outputs/bundle/release/app-release.aab`
- Web: `build/web/`

A successful configuration commit does not mean a hosted Codemagic build has already run. Downloadable artifacts exist only after the corresponding workflow completes.
