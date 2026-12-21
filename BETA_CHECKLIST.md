# Beta checklist

Do these in order. Each one is something that has never been seen working end to end.

## 1. Sign-up with a real email (10 min)
Email confirmation is ON in Supabase, so a new tester must click a link in their inbox.
1. Build without LOCAL_ONLY: `flutter run` (or the TestFlight build).
2. Create an account with your own email, open the confirmation email, click the link.
3. Sign in. You should land on the Library.
Optional for a small beta: Supabase dashboard, Authentication, Providers, Email, turn off "Confirm email". Turn it back on before a public launch.

## 2. The AI works when signed in (10 min)
The `ai` Edge Function is deployed, but the Gemini key it uses is a Supabase secret that has to be set by you.
1. Supabase dashboard, Edge Functions, Secrets: confirm `GEMINI_API_KEY` exists (set it there yourself, never in chat or in the repo).
2. Signed in, open a notebook, write a wrong step ("2x = 14, x = 8"), tap Check page: the Coach should flag it.
3. Studio: make flashcards. Path: build a course for "Calculus basics".
4. Optional: `GEMINI_API_KEY=... flutter test test/live_test.dart test/eval_test.dart` runs the real-key tests.

## 3. First run on a device (5 min)
1. Fresh install, sign in or Continue as guest.
2. Swipe the intro, tick both consent boxes, Start.
3. Make a notebook, write, close and reopen the app: it should still be there.

## 4. Sharing (5 min, needs a signed-in account)
1. Open a notebook, ... menu, Share (read-only copy). Copy the code.
2. Library, Open shared, paste the code: a copy opens titled "... (shared)".
3. Change the original, share again, open the code again: you get the new version.
4. Stop sharing, open the code again: it should say not found.

## Also try once
- Voice recordings: ... menu, Voice recordings, Record, Stop and save, Play. Allow the microphone prompt.
- Annotate a PDF (notebook menu) and Files, Add PDF with a real PDF.
- Library: long-press a notebook for the menu.
- Apple Pencil on a real iPad: pressure, palm rejection, ruler, lasso.

## Getting it to testers
- iOS (TestFlight): needs an Apple Developer account. Open `ios/Runner.xcworkspace` in Xcode, pick your Team under Signing, bundle id is `app.wrenote.wrenote` (change it if taken), then `flutter build ipa` and upload with Transporter, or Product, Archive, Distribute. Add testers under TestFlight in App Store Connect.
- Web: `flutter build web --release` and host the `build/web` folder.
- Tell testers: notebooks live on the device and sync when signed in; recordings stay on one device; sharing is a read-only copy; early builds can lose data.

## Password reset (one dashboard step for you)
The app sends the reset email and accepts either the **code** from it or the **link** in it. For the code to appear, open Supabase, Authentication, Email Templates, Reset Password, and add this line to the template body (keep the existing link):

```
Your reset code: {{ .Token }}
```

Then test once: Sign in screen, "Forgot your password?", enter your email, use the code and a new password. The link needs a redirect address that opens the app (the web address on web); until you set one, use the code.

## Database isolation test
`supabase/tests/isolation.sql` checks, as two throwaway users, that neither can read, change or delete the other's notebooks, shares or AI usage, and that signed-out visitors see nothing. It rolls itself back. A pass ends with the message "ISOLATION OK (all 25 checks passed, rolled back)". Re-run it after any change to the database policies.

## Seeing crash reports from testers
Signed-in testers' apps send an error report when something breaks (they can turn this off in Settings, Send crash reports). Reports hold an error message, a few lines of technical detail, the app version and the device type, with keys, emails and tokens removed. They cannot be read from the app by anyone, only by you: open Supabase, Table Editor, `error_reports`, or run:

```sql
select created_at, platform, app_version, kind, count, message
from public.error_reports order by created_at desc limit 50;
```

A user can add at most 100 reports a day. When you build a release, pass `--dart-define=APP_VERSION=1.0.0+2` so reports show which build broke.

## Status as of 2026-12-22 (read this first)
Verified: 133 tests pass; web, macOS and iOS-simulator builds compile; account data isolation (25 + 11 live checks); the core (notebooks, handwriting, import, trash, Growth, Story cards, local storage) does not need AI to run.

Blocking before inviting anyone:
1. **Working Gemini key.** The key in `.env` is refused (403: its Google project has no free tier). Use a key from "Create API key in new project" in AI Studio, or turn on billing. Set it as the Supabase secret `GEMINI_API_KEY`. Without it Coach, Studio, courses, OCR and audio return an error; everything else works.
2. **Reset-code email template** (`Your reset code: {{ .Token }}`) and the Wrenote name in all Supabase email templates; a custom SMTP sender before more than a handful of sign-ups.
3. **One real-phone pass** (BETA_TRIAL.md).

After the key works, measure handwriting: `test/eval_hand_test.dart` (before: `--dart-define=STRICT_INK=false`, after: default). Not yet measured. Ink flags now need a legible, matching, recomputed-wrong second check.

Left for later on purpose: Stripe billing (draft only), real-device and load testing, the 20-30 person trial.
