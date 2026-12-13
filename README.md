# LearnLoop (Flutter)

A notebook that reads what you write and the PDFs you add, then answers with citations, compares sources, flags slips and tracks a concept path. Everything runs on your device: no server, no database to host.

- **Storage:** Hive on-device (IndexedDB on web). Accounts are local, passwords are salted and hashed.
- **PDFs:** text is extracted in the app, split into passages (about 220 words, 30 overlap) that keep their page number, and ranked by keyword match. No OCR, so scanned PDFs are rejected with a message.
- **AI:** the only network call is to the OpenAI-compatible provider you choose in Settings (Groq, OpenAI, OpenRouter or custom). It receives your notes, saved memory, recent chat for follow-ups and the top passages. Citations must match passages that were sent; uncited claims are dropped.
- **Demo:** "Try the demo notebook" on the Library needs no key.

```bash
flutter pub get
flutter test
flutter run -d chrome
```

## Notebook memory

Open a notebook and choose **Studio → AI memory → Add memory**. Save a short fact such as “Our lab uses g = 9.8 m/s².” In **Coach → Ask** or **Studio → Ask your sources**, ask “Which value of g should I use?” The answer can cite the saved memory. You can save up to 1,000 characters without an API key.

- Hive stores memory and chat locally for the active account and notebook. There is no cross-device sync. Existing notebooks start with empty memory.
- With permission, the app sends relevant notebook material to your configured AI provider. Follow-up questions include up to six previous messages, each limited to 1,000 characters. Only completed question and answer pairs enter chat history.
- **Edit memory** and save an empty field to remove the fact. **Clear chat** separately removes conversation history from both views. Earlier generated materials and their citations may still contain that information.
- **Settings → Allow AI to read my work** controls sharing for the current account and provider endpoint. Earlier device-wide consent needs to be granted again. API configuration is still shared on this device.

Design tokens live in `lib/src/theme.dart`.
