# LearnLoop beta plan

Goal: find out whether students trust the Coach and come back to the notebook, using 10 to 20 testers for 2 to 3 weeks.

## Status
| Area | State |
|---|---|
| Notebook, ink, Coach, Studio, Path, Check, Growth | Built, not yet used by real students |
| Accounts, sync, server-held key, per-user limit | Built; **needs the Supabase tables and `GEMINI_API_KEY` secret, then an end-to-end test** |
| Cost controls | Built (throttle, light model, daily cap) |
| Error log, privacy text, onboarding | Built |
| Live AI tests | Written (`test/live_test.dart`), **never run with a real key** |
| iPad handwriting, scanned PDFs, paraphrase search | Not done |

## Phase 0: make it run end to end (about 3 days)
Exit criteria, all required:
1. Supabase project healthy; SQL migration applied; `GEMINI_API_KEY` set; email confirmation off.
2. Sign up, add a notebook, sign in on a second browser: notebook appears.
3. `GEMINI_API_KEY=... flutter test test/live_test.dart` passes. Record the false-positive result: the Spotter must return no flags on the correct sample page.
4. One AI request from the app goes through the `ai` function and increments `ai_usage`.
5. Wrong password, offline and a revoked session each show a clear message, not a blank screen.

## Phase 1: fix the trust risks (about 1 week)
- **False alarms.** Build a set of 30 short pages (15 correct, 15 with one slip). Run the Spotter on all of them. Target: at most 1 false flag in 15 correct pages, and at least 10 of 15 slips caught. Tune the prompt and the 0.8 confidence threshold until met.
- **Scanned PDFs.** Add page rendering and one vision call per scanned page, capped at 20 pages.
- **Paraphrase search.** Add embeddings through the server function (new `embed` action), stored per passage; fall back to keywords if it fails. Check with 20 paraphrased questions against 3 PDFs.
- **iPad.** Build to a real iPad, test Apple Pencil: latency, palm rejection, undo, pen versus finger, zoom. Fix what feels wrong. Run `flutter build ios` and `flutter build macos` once and fix build errors.
- **Phone.** Walk every screen at 375 px and 768 px wide, at large text size.

## Phase 2: closed beta (2 to 3 weeks)
- **Who:** 10 to 20 students who study from PDFs or notes weekly; at least 5 on iPad. Mix of subjects with maths and without.
- **Setup:** invite links, one short consent note (what is sent to Google, what is stored), a feedback form linked from Settings, and a group chat for quick questions.
- **First session:** onboarding, demo notebook, then their own notebook and one real PDF. Watch 3 of them do it on a call without helping.
- **Weekly:** read the error reports testers copy from Settings; read `ai_usage` per user; a 10-minute call with 3 testers.

## What to measure
| Question | Signal | Good enough |
|---|---|---|
| Do they trust the Coach? | Share of flags marked "This is correct, ignore" (logged as `disputed`) | under 20% |
| Is it useful? | Share of flags marked fixed or retested | over 40% |
| Do they come back? | Testers with a notebook edit on 3 or more different days in week 2 | over 50% |
| Does it break? | Crash reports per tester per week | under 1 |
| Is the cost sane? | Average AI requests per tester per day; the cap is 300 | under 100 |
| Is the study material good? | Ask 5 testers to rate 10 generated items | 7 of 10 usable |

## Go or no-go for wider release
Go only if: false-alarm rate is under 20%, crash reports under 1 per tester per week, at least half return in week 2, no data-loss or privacy incident, and cost per active tester is known and acceptable.
Stop and fix first if: any tester loses notebooks, a key or private data appears anywhere it should not, or the Spotter is wrong on more than one flag in three.

## Risks and answers
- **Wrong flags lose trust:** confidence filter, "this is correct" button, Phase 1 evaluation set.
- **Cost spike:** server cap per user, light model, throttled checks. Alert when daily total passes a set budget.
- **Data loss:** sync is last write wins; a second device editing at once can overwrite. Add a version history or merge by notebook before opening to more than 20 users.
- **Privacy:** work is sent to Google. Keep the consent step, do not invite anyone studying confidential material, and re-read Google's data-use terms for your key type.
- **One person's key and bill:** one Gemini key serves everyone. Set a billing alert and rotate the key after the beta.
- **iPad unknowns:** treat iPad results from the first real test as likely to change the plan.

## Not in the beta
Collaboration, payments, institution features, native App Store packaging, spaced repetition scheduling.

## Phase 1 progress
| Item | State |
|---|---|
| Spotter evaluation set (15 correct, 15 slips) and runner | Done: `GEMINI_API_KEY=... flutter test test/eval_test.dart`. **Not yet run with a key; the numbers are unknown.** |
| Scanned PDFs | Built: Gemini reads the PDF directly (first 20 pages, up to 14 MB). Tested with mocks only; the `ai` function with the new `ocr` action is deployed. |
| Paraphrase search | Built: embeddings (256 numbers per passage) blended with keyword search; indexed lazily on the first question; falls back to keywords on any failure. Tested with mocks only. |
| Phone walkthrough | Library, notebook, flag sheet, Growth, Path, Check, Settings checked at 390 px wide. Studio and large-text size not checked. |
| iPad, iOS and macOS builds | Not started. Needs a Mac with Xcode set up and an iPad with Pencil. |

## iPad simulator check (iPad Pro 11-inch M5, iOS 27.2 simulator)
- `flutter build ios --simulator` works; CocoaPods is not needed (Swift Package Manager is used).
- App starts, onboarding, sidebar layout, notebook toolbar and a finger-drawn stroke work.
- Found and fixed: pages were vertically centred on tall screens (home row now stretches).
- **Still needs a real iPad with Apple Pencil:** pressure, latency, palm rejection, undo, zoom; and a device build with your Apple signing team.
