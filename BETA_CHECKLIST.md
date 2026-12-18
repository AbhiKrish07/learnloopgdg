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
- iOS (TestFlight): needs an Apple Developer account. Open `ios/Runner.xcworkspace` in Xcode, pick your Team under Signing, bundle id is `app.learnloop.learnloop` (change it if taken), then `flutter build ipa` and upload with Transporter, or Product, Archive, Distribute. Add testers under TestFlight in App Store Connect.
- Web: `flutter build web --release` and host the `build/web` folder.
- Tell testers: notebooks live on the device and sync when signed in; recordings stay on one device; sharing is a read-only copy; early builds can lose data.

## Password reset (one dashboard step for you)
The app sends the reset email and accepts either the **code** from it or the **link** in it. For the code to appear, open Supabase, Authentication, Email Templates, Reset Password, and add this line to the template body (keep the existing link):

```
Your reset code: {{ .Token }}
```

Then test once: Sign in screen, "Forgot your password?", enter your email, use the code and a new password. The link needs a redirect address that opens the app (the web address on web); until you set one, use the code.

## Database isolation test
`supabase/tests/isolation.sql` checks, as two throwaway users, that neither can read, change or delete the other's notebooks, shares or AI usage, and that signed-out visitors see nothing. It rolls itself back. A pass ends with the message "ISOLATION OK (all 18 checks passed, rolled back)". Re-run it after any change to the database policies.
