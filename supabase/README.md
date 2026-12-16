# LearnLoop backend (Supabase)

Project: `learnloop` (`ysxsxwpncyylmumllmwm`, ap-southeast-1).

## What it does
- **Accounts:** Supabase Auth, email and password.
- **Sync:** `public.user_data` holds one JSON document per user. Row Level Security: a user can only read and write their own row. Last write wins.
- **AI proxy:** the `ai` edge function holds the Gemini key, requires a signed-in user, forces the model, and limits each user to `DAILY_CAP` requests per day (default 300) using `public.take_ai_call`.

## One-time setup
1. **Tables:** open the Supabase dashboard, SQL editor, paste `migrations/20261216000000_sync_and_usage.sql` and run it.
2. **Gemini key:** Project settings, Edge Functions, Secrets: add `GEMINI_API_KEY`. Optional: `DAILY_CAP`, `GEMINI_MODEL`, `GEMINI_LIGHT_MODEL`.
3. **Email confirmation:** for a small beta, Authentication, Providers, Email: turn off "Confirm email", or testers must click a link before signing in.
4. **Function:** deployed as `ai` with JWT verification on. Redeploy from `functions/ai/index.ts` after any change.

The app embeds the project URL and the publishable key (safe to publish; Row Level Security protects the data). Run without a backend using `--dart-define=LOCAL_ONLY=true`.

## Check it works
Sign up in the app, add a notebook, wait a few seconds, sign in on another browser: the notebook appears. Settings shows the sync status.
