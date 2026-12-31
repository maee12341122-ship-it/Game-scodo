# Supabase Auth setup — MIND ORBIT

Project ref: `culfutvnfyouaibyphtu`

## Current app flows
The app now contains email/password sign-up, email/password sign-in, password-reset request and local guest entry. The database Auth trigger creates a profile, settings, wallet, player statistics and a starter companion for each new Supabase Auth user.

## Public client configuration
- `SUPABASE_URL=https://culfutvnfyouaibyphtu.supabase.co`
- `SUPABASE_PUBLISHABLE_KEY`: supply the project's publishable key through the local build environment or Codemagic.

Only the publishable key belongs in Flutter. Never put service-role keys, secret keys, database passwords, SMTP credentials or signing secrets in client code.

## Supabase dashboard configuration still required
In Authentication → URL Configuration:
- Add the deployed Web origin to Site URL and Redirect URLs.
- Add the actual production Web callback URL.
- For Android, decide the final verified App Link domain and publish its Digital Asset Links association, then add that exact HTTPS callback URL.
- For iOS, add the final Universal Link URL after the bundle id and associated domain have been established.

Do not guess a production domain or configure a callback the app does not own.

## Email delivery
Enable the Email provider and choose the email-confirmation policy. The built-in email service may be rate-limited; it is not proof of reliable public email delivery. For production confirmation and recovery, configure a verified custom SMTP provider in Supabase. SMTP credentials belong only in protected Supabase settings.

## Verification still required
- Confirm sign-up and email confirmation end-to-end using a real external mailbox.
- Test password recovery through final Android, iOS and Web callbacks.
- Test expired and reused recovery links.
- Test session restore after app restart and token refresh.
- Complete guest profile merge with conflicts before claiming cross-device guest migration.
