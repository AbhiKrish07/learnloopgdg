# Wrenote (Flutter)

A notebook that reads what you write and the PDFs you add, then answers with citations, compares sources, flags slips and tracks a concept path. Everything runs on your device: no server, no database to host.

- **Storage:** Hive on-device (IndexedDB on web). Accounts are local, passwords are salted and hashed.
- **PDFs:** text is extracted in the app, split into passages (about 220 words, 30 overlap) that keep their page number, and ranked by keyword match. No OCR, so scanned PDFs are rejected with a message.
- **AI:** the only network call is to the OpenAI-compatible provider you choose (Google Gemini only; the key is read from `.env`). It receives your notes plus the top passages. Citations must match passages that were sent; uncited claims are dropped.
- **Demo:** "Try the demo notebook" on the Library needs no key.

```bash
flutter pub get
flutter test
flutter run -d chrome
```

Then open Settings and paste your Gemini key. (Optional: `GEMINI_API_KEY` in `.env` plus `./run.sh` sets a default.)

The key is compiled into the build, so use a personal key and do not host the web build publicly.

## Notebook toolkit
- **Pens:** ballpoint, fountain (width follows speed), pencil, highlighter. Strokes are smoothed. Tap an active tool again for its options (colour, thickness, pen type).
- **Shapes:** line, arrow, rectangle, ellipse, triangle. Or hold at the end of a stroke to turn it into a clean line, rectangle or ellipse.
- **Erasers:** whole stroke, or just the touched part. A fast swipe cannot skip a line.
- **Select (lasso):** draw a loop, then drag to move, pull the corner dot to resize, copy, cut, paste, duplicate, recolour or delete. Works on ink and pictures.
- **Pictures:** add an image (up to 1.2 MB) and move or resize it with the select tool.
- **Pages:** thumbnails, drag to reorder, duplicate, clear, delete; paper colour (white, cream, gray) and template (grid, ruled, dot, blank, cornell, problems).
- **Zoom:** buttons, the percent label resets to 100%, or pinch with two fingers. Move page tool to pan.
- **Laser pointer:** a fading red trail that is not saved.
- **Search:** across all notebooks in the Library and inside a notebook. Handwriting is searchable after "Handwriting to text" (AI).
- **Handwriting to text:** reads the page with Gemini; copy it or add it as a typed page.
- **Export:** PDF of the whole notebook (paper, pictures, text and ink as vector lines), or Markdown.
- **Library:** favourites (star), rename (long press), search.

Not built yet (compared with GoodNotes): annotating imported PDFs, text boxes you can drag anywhere, stickers, a ruler, table of contents and outline, folders, audio recording, shared notebooks, and Apple Pencil pressure and tilt. Handwriting-to-text replaces nothing on the page; it creates text beside it.

## Study buddy, study tools, folders
- **Study buddy:** pick Ghost (default), Shadow or Loop in Settings. All three are drawn in code (`lib/src/buddy.dart`). It is the Coach button and the panel header, and changes mood: calm, alert when the Coach finds a slip, thinking while the AI works.
- **Study tab (AI):** tidy my notes, summarise, key terms, cheat sheet, 5-day study plan, explain simply. Results come from your own notes only; add any result as a new page or copy it.
- **Folders:** create folders in the Library, move notebooks into them with the folder icon, delete a folder without losing its notebooks.
- **Files tab:** every source (PDF, paper, pasted text) from every notebook in one list, with search, type filters, open its notebook, and remove. Files are still added from a notebook's Studio tab.

## Library and Files extras
- Sort the Library by favourites, recently changed, or A to Z.
- Long-press a notebook: rename, duplicate, or change the cover colour.
- Files tab: "Add PDF" lets you pick the notebook and the file. Scanned PDFs still go through a notebook's Studio tab so AI can read them.
- The pet shows in the empty Library and empty Files screens.


## Text boxes and PDF annotation

- **Text box tool.** Tap anywhere on a page to place a box and type in it; drag a box to move it; tap it to edit, resize (size and width sliders), recolour or delete. Boxes are part of undo, are searched, are read by the Coach, show in page thumbnails and are included in PDF export.
- **Annotate a PDF** (notebook ⋯ menu). Each PDF page (the first 40) is rendered on this device and becomes a notebook page with the PDF as a locked picture behind your ink, so the pen, highlighter, shapes, eraser and text boxes all work on top of it. The lasso ignores the locked background. Export as PDF includes the page and your marks.
- **Limits.** Marks are drawn on a picture of the PDF page, not written into the original file, so the PDF text is not selectable and the file size grows (about 100 to 300 KB per page). Annotated notebooks are large to sync. Text boxes do not support rotation, bold or lists. Rendering was checked in a desktop browser with a two-page sample; it has not been tried on the iPad simulator or with large scanned PDFs.

## Ruler and stickers

- **Ruler** (toolbar). While on, the pen and highlighter draw straight lines from where you press to where you lift, rounded to the nearest 15 degrees. Tap it again to turn it off.
- **Stickers** (toolbar). 16 emoji stickers (star, tick, light bulb and so on). Each is placed as a large text box you can drag, edit or delete. Emoji cannot be written with the PDF font used for export, so stickers are left out of exported PDFs.
- **Still not built:** audio recording, shared notebooks, handwriting-to-shape beyond lines, circles and rectangles, rotation of text boxes, Apple Pencil pressure and tilt.

## Toolbar, voice recordings and sharing

- **Toolbar** wraps onto a second line on narrow screens instead of scrolling sideways, so every button is visible.
- **Voice recordings** (notebook ⋯ menu). Record up to 5 minutes (16 kHz mono) and replay it from the same sheet. The sound is kept only in a local box on the device that made it; it is never uploaded, never synced and not included in shares or PDF exports. The notebook keeps only the title and length, so on another device a recording shows as "on another device". Recordings are not transcribed.
- **Share (read-only copy)** (notebook ⋯ menu, signed-in accounts only). Uploads a snapshot to the `shared_notebooks` table and gives you a share code (a random UUID). Anyone with the code can use **Open shared** in the Library to get their own copy; it never changes yours. Only you can list, update or delete your snapshots (row-level security); other people can read a snapshot only by its exact code through the `get_shared_notebook` function, which does not reveal who owns it. Share again to refresh the snapshot, or choose Stop sharing to turn the code off. Snapshots are limited to 3 MB, and recordings, folder and favourite are left out. This is a link-with-code model: there are no named collaborators and no live editing.
- Migration: `supabase/migrations/20261218000000_shared_notebooks.sql` (already applied to the project).
- **Sign-up check (yours to do).** Email confirmation is on, so a new account needs a real inbox. To test it yourself: build without `LOCAL_ONLY`, create an account, click the confirmation email, then sign in. For a private beta you can turn confirmation off in Supabase Auth → Providers → Email.

## Study feed
Studio, Study feed turns your sources and notes into a scrollable feed of about 12 cards: key ideas, flashcards (tap to flip) and quick multiple-choice questions. Swipe up for the next card, or use the arrows. Answering the questions counts toward your learner record, the same as a quiz. It needs a source or typed notes and one AI call to make.

## Audio overviews
Studio, Audio overview writes a short two-host conversation (Alex and Sam) about your sources, grounded only in them, then Gemini's speech model turns it into audio. The words always appear; the sound is stored on this device only (not synced or shared), so another device shows the conversation and a "Make the audio" button. It needs a source or typed notes and uses a few AI calls (one for the script, one per few turns for the sound). The speech model is `gemini-2.5-flash-preview-tts` and can be changed with `--dart-define=GEMINI_TTS_MODEL=...`. Signed-in users go through the Supabase `ai` function, which needs redeploying once so it knows the new `tts` action. Not yet tried against the real speech service.

## Password reset and isolation test
Online accounts can reset a password from the sign-in screen (email code or link). Local-only accounts have no email and cannot. `supabase/tests/isolation.sql` is a self-rolling-back check that users cannot reach each other's data; see BETA_CHECKLIST.md.

## Word, text and Markdown files
Studio (Upload) and Files (Add file) accept `.docx`, `.txt`, `.md` and `.markdown` as well as PDFs. Text and Markdown can be up to 5 MB, Word files up to 10 MB. Word files are read on this device: paragraphs, headings, lists and table cells; images, comments and tracked deletions are skipped, and old `.doc` or password-protected files are refused with a message. Markdown keeps its words and loses its markup; the title comes from the first heading. The text is cut into numbered sections that are searched and cited like PDF pages ("section 3"). Adding the same content twice to one notebook is refused.

## Crash reports
When the app breaks, signed-in users send an anonymous report to the `error_reports` table (message, a few stack lines, app version, device type; secrets and emails are scrubbed first). It is on by default for the beta and can be turned off in Settings. Reports are write-only for users and capped at 100 a day each. See BETA_CHECKLIST.md for how to read them.

## Journey test
`test/journey_test.dart` drives the real screens in one run, offline against a fake AI service: sign up, consent, notebook, pasted source, flashcards, course, lesson with six questions, progress, restart, sign out, a second account that must see none of the first person's data, a wrong password, and signing back in. It does not cover the online account, the real AI, handwriting, PDF picking or sharing.

## Concept map, mastery and next steps (ported from the Python API)

The hand-built concept map from `learnloop-api` now lives in the Flutter app, so it works offline with no server:

- `lib/src/ontology.dart` + `ontology_data.dart`: seven concepts (Functions to Gradient descent) with prerequisites, 21 named misconceptions (each with a probe question and a fix hint) and 14 placement questions whose wrong options map to a misconception. The Coach is told the known slips for a topic so it reuses their names.
- `lib/src/mastery.dart`: level and confidence worked out from the evidence log, with a 14-day half-life, variance-adjusted confidence, and a cap at "Familiar" when the same slip appears three times.
- `lib/src/policy.dart`: six fixed rules, in priority order, that turn the state into one next step with a reason (go back to a shaky prerequisite, re-teach, practise, advance, continue). Growth shows it under each topic.
- `lib/src/calibration.dart` + `placement.dart`: an adaptive placement quiz (Elo-style rating; questions picked near your rating; after a wrong answer, questions probing the same misconception come first). Results go into Growth.
- Library search now also covers the text of sources and the titles of study material.

## Story cards, streaks, spaced repetition, share rules

- `lib/src/story.dart`: 9:16 Story cards (1080 x 1920 PNG made on the device). Eight kinds (quote, highlight, flashcard, formula, quiz, streak, progress, completion), five templates, four fonts, accent colour, your name and brand line, optional QR code, system share sheet. Open from Growth ("Share as a Story card") or from a flashcard.
- `lib/src/progress.dart`: XP (proof earns points, time spent earns none), daily streak, and Leitner-box spaced repetition for flashcards ("Knew it" / "Missed it"; gaps 0, 1, 3, 7, 16, 35 days). Schedules sync with the account.
- Share rules: expiry (1, 7, 30 days or until stopped), revoke (stop sharing deletes the share and its comments), viewer comments. Needs `supabase/migrations/20261222000000_share_expiry_comments.sql` applied to the project.

Not built: Stripe billing (needs your Stripe account and keys, and a server to receive webhooks), JPG export, and the FastAPI server itself (the Supabase Edge Function plays that role).

## Trash, JPG, formulas, local model, billing (draft)

- **Trash**: deleting a notebook moves it to the Trash for 30 days (Library > Trash) where it can be restored or deleted for good. Trash syncs with the account.
- **Story cards** export as PNG or JPG.
- **Formulas**: a text box whose whole text is wrapped in dollar signs, such as `$\frac{a}{b}$`, is drawn as maths. A broken formula shows as plain text.
- **Local model backup** (Settings): an Ollama or LM Studio address and model name. Used only when the online AI cannot be reached; text only, never handwriting images.
- **Stripe billing is a draft and is not deployed.** `supabase/functions/billing` (checkout + webhook with signature check, covered by `deno test`) and `supabase/pending/…subscriptions.sql` are written but untested against Stripe. Needs your Stripe test keys, a deploy with `verify_jwt` off for the webhook, and the table applied. There is no Upgrade button in the app yet.

Real-device, monitoring, load and beta-trial work is in `BETA_TRIAL.md`.
