# LearnLoop (Flutter)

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
