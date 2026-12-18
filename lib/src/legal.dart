import 'package:flutter/material.dart';
import 'theme.dart';

const privacyPoints = [
  ('What is sent to Google', 'When you use an AI feature, LearnLoop sends the text of the page you are on, the passages of your sources and PDFs that match your question, a one-line summary of slips you made before on that topic (so the Coach can spot repeats), the script of an audio overview you ask for (Google turns it into speech), and, for handwriting checks, an image of your page, to Google\'s Gemini service. Nothing is sent until you allow it, and only when you use a feature or the page checker is on.'),
  ('What Google does with it', 'Google processes it under its own terms for the Gemini API. Do not send confidential, unpublished or personal information you are not allowed to share. Check Google\'s current terms on data use for your key type.'),
  ('What is stored where', 'With an account, your notebooks, ink, text sources, progress and settings are saved on this device and synced to your LearnLoop account, so you can sign in elsewhere; other users cannot read them. The text of PDF and other file sources, and any PDF pages you bring into a notebook as pages, are part of the notebook and sync with it. Voice recordings and audio overviews stay on this device. A notebook you share is a copy anyone with its code can open. Without an account, everything stays on this device only. Deleting the app or clearing browser data removes the device copy.'),
  ('What we collect', 'Your email and name for the account, the notebook data above, and a count of AI requests per day for the daily limit. There is no advertising or analytics tracking. If the app breaks it can send a crash report: an error message, a few lines of technical detail, your app version and device type, never your notes, PDFs, keys or email. Turn this off in Settings, Send crash reports.'),
  ('Using it responsibly', 'AI can be wrong. Mistake flags, answers, quizzes and courses are study aids, not authority: check important claims against your sources. Citations only show where text came from, not that it is correct.'),
  ('Your control', 'Turn AI access off in Settings at any time, set a daily limit on AI requests, or delete all notebooks.'),
];

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(backgroundColor: C.bg, elevation: 0, title: Text('Privacy and terms', style: serif(24))),
        body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Centered(max: 640, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final p in privacyPoints) Padding(padding: const EdgeInsets.only(bottom: 18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 4),
            Text(p.$2, style: const TextStyle(height: 1.55, fontSize: 15)),
          ])),
          const Text('This is a beta. It is provided as is, without warranty.', style: TextStyle(color: C.mute)),
        ])))),
      );
}

/// Shown once after sign-in: what the app does, what leaves the device, and the consent choice.
class Welcome extends StatefulWidget {
  const Welcome({super.key, required this.onDone});
  final void Function(bool allowAi) onDone;
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  int step = 0;
  bool agree = false, ai = false;
  static const steps = [
    (Icons.edit_note_rounded, 'Write like paper', 'Write or draw in a notebook. After you pause, the Coach quietly checks the page and flags a possible slip. It never rewrites your notes.'),
    (Icons.menu_book_rounded, 'Add what you are studying', 'Upload PDFs or paste text in the Studio tab. Ask questions and get answers that cite your sources and your own notes, or compare sources.'),
    (Icons.route_rounded, 'Learn a topic', 'In Path, type any course title to get levels with lessons and questions. Growth shows what you have actually proved.'),
  ];

  @override
  Widget build(BuildContext context) {
    final last = step == steps.length;
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(child: Centered(max: 560, child: Padding(padding: const EdgeInsets.all(28), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('LearnLoop', style: h1(34)),
        const Spacer(),
        if (!last) ...[
          Icon(steps[step].$1, size: 64),
          const SizedBox(height: 18),
          Text(steps[step].$2, style: serif(34, h: 1.15)),
          const SizedBox(height: 12),
          Text(steps[step].$3, style: const TextStyle(fontSize: 17, height: 1.55)),
        ] else ...[
          Text('Before you start', style: serif(34)),
          const SizedBox(height: 12),
          const Text('AI features send your page text, matching passages from your sources, a one-line summary of slips you made before on that topic, the script of an audio overview you ask for and, for handwriting checks, an image of the page to Google Gemini. Everything else stays on this device.', style: TextStyle(fontSize: 16, height: 1.55)),
          const SizedBox(height: 14),
          CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: ai, activeColor: C.ink, onChanged: (v) => setState(() => ai = v ?? false), title: const Text('Let AI read my work. I can change this in Settings.')),
          CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: agree, activeColor: C.ink, onChanged: (v) => setState(() => agree = v ?? false), title: const Text('I have read the privacy and terms. AI can be wrong.')),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen())), child: const Text('Read privacy and terms')),
        ],
        const Spacer(),
        Row(children: [
          for (var i = 0; i <= steps.length; i++) Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(shape: BoxShape.circle, color: i == step ? C.ink : C.track)),
          const Spacer(),
          if (step > 0) NbBtn('Back', primary: false, onTap: () => setState(() => step--)),
          const SizedBox(width: 10),
          NbBtn(last ? 'Start' : 'Next', onTap: last ? (agree ? () => widget.onDone(ai) : null) : () => setState(() => step++)),
        ]),
      ])))),
    );
  }
}
