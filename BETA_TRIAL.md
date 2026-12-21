# Real-device checks, monitoring, load and the 20-30 person trial

None of this has been done. It needs real devices and people. Tick as you go.

## Devices (one pass each: iPhone, Android phone, iPad or Android tablet)
- [ ] Sign up, sign in, sign out, password reset by email code
- [ ] New notebook; write with finger and with a pencil/stylus; palm rejection on and off
- [ ] Import a PDF, a Word file, a Markdown file; export a notebook to PDF
- [ ] Coach flags a real slip within about 10 seconds; "Check my work" with a photo
- [ ] Flashcards: Knew it / Missed it; placement quiz; Growth shows streak, XP, next step
- [ ] Story card: PNG and JPG, share sheet opens, picture is 9:16 and readable
- [ ] Share with code: 1-day expiry, comments on, comment arrives, stop sharing kills the code
- [ ] Delete a notebook, restore it from Trash
- [ ] Turn on airplane mode, write, turn it off: notes appear on a second device
- [ ] Tablet: layout uses the width; nothing is cut off in both orientations

## Monitoring
- Crash reports already arrive in the `error_reports` table (see BETA_CHECKLIST.md for the query).
- Add: a Supabase alert on Edge Function error rate, and a weekly look at `ai_usage`.

## Load (before inviting people)
- The `ai` function is capped per user per day (300). Simulate 30 users x 100 calls against a staging project, not production; watch 429s and cold starts.
- Check the free-tier limits of Supabase and Gemini against 30 users.

## Backup restore
- [ ] Take a backup, restore it into a scratch project, sign in, confirm a notebook is there.

## The trial
- 20-30 people, 2 weeks. Ask them to do the full path: sign up, make a notebook, import notes, generate study material, take a quiz, see Growth, make a Story card, share, reload.
- Record what they did, not whether they liked it. Count: signed up, finished the path, came back on day 3, day 7; slips flagged vs dismissed as wrong.
