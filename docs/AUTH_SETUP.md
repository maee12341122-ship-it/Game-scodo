# Supabase Auth setup — MIND ORBIT

Project ref: `culfutvnfyouaibyphtu`

## Flutter client
The Flutter bootstrap reads only these public client configuration values:

- `SUPABASE_URL=https://culfutvnfyouaibyphtu.supabase.co`
- `SUPABASE_PUBLISHABLE_KEY`: the project's publishable key, supplied via Codemagic environment or a local untracked environment file.

Never add a service-role key, secret key, database password or SMTP credentials to a client build.

## Supabase dashboard configuration
In Authentication → URL Configuration:
- Add the deployed Web origin to Site URL / Redirect URLs.
- Add the production Web callback URL.
- For local development, add only the local callback URLs actually used.
- Keep callback URLs restricted to the app's controlled origins.

For native Android deep links, the current package is `com.maeentech.mindorbit`. Before enabling email callbacks, decide the final Android App Link domain and its Digital Asset Links association, then add that exact HTTPS callback URL to Supabase Redirect URLs. Do not use a guessed domain.

## Email delivery
Enable Email provider and email confirmation according to the desired account policy. The built-in email service may be rate-limited and is not evidence of reliable public delivery. For production confirmation and password recovery, configure a verified custom SMTP provider in the Supabase dashboard. SMTP secrets belong only in Supabase's protected settings, never in Flutter, GitHub, or Codemagic build variables.

## Current implementation status
The Flutter Supabase client bootstrap is configured, and the database trigger creates the initial profile, settings, wallet, statistics and starter companion when an Auth user is inserted. Signup, login, email confirmation, recovery deep-link handling, guest account linking and a complete Auth UI are not yet implemented or tested. Do not claim public email sign-up is operational until SMTP and end-to-end verification are complete.
