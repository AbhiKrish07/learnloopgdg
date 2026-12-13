# LearnLoop (Flutter)

A notebook with a proactive AI: write or draw on a page, and a Spotter flags slips after you pause. A Studio turns your sources and notes into cited briefings, study guides, FAQs, literature reviews, flashcards, quizzes, mind maps and simulations.

Bring your own key (Groq, OpenAI, OpenRouter or any OpenAI-compatible URL) in Settings. It stays on the device.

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
