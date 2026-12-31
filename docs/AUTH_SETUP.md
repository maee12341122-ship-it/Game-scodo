# Supabase Auth setup — MIND ORBIT

Project ref: `culfutvnfyouaibyphtu`

## App flows
- Email/password sign-up and sign-in.
- Password-reset email request.
- Password-reset form at `/reset-password`.
- Android deep-link callback: `mindorbit://reset-password`.
- Local guest play with device-only profile and progress.
- Session restore after app restart is handled by Supabase Auth.

The database Auth trigger creates a profile, settings, wallet, player statistics and a starter companion for each new Supabase Auth user.

## Public client configuration
- `SUPABASE_URL=https://culfutvnfyouaibyphtu.supabase.co`
- `SUPABASE_PUBLISHABLE_KEY`: supply the project's publishable key through the local build environment or Codemagic.

Only the publishable key belongs in Flutter. Never put service-role keys, secret keys, database passwords, SMTP credentials or signing secrets in client code.

## Supabase dashboard configuration still required
In Authentication → URL Configuration → Redirect URLs:
- Add the deployed Web origin and the exact `/reset-password` callback.
- Add `mindorbit://reset-password` for the Android custom-scheme recovery callback.
- Keep the Site URL set to the actual deployed Web origin.
- For iOS, add the final Universal Link URL only after an iOS runner, bundle id and associated domain exist.

The repository currently has no `ios/` project folder, so iOS recovery and iOS builds are not yet implemented. Do not guess a production Web domain or configure a callback the app does not own.

## Email delivery
Enable the Email provider and choose the email-confirmation policy. The built-in email service may be rate-limited; it is not proof of reliable public email delivery. For production confirmation and recovery, configure a verified custom SMTP provider in Supabase. SMTP credentials belong only in protected Supabase settings.

## End-to-end verification still required
- Confirm sign-up and email confirmation using a real external mailbox.
- Test Android recovery after adding `mindorbit://reset-password` to the Supabase redirect allowlist.
- Test Web recovery using the final deployed origin.
- Test expired and reused recovery links.
- Test session restore after app restart and token refresh.
- Complete guest profile merge with conflicts before claiming cross-device guest migration.
