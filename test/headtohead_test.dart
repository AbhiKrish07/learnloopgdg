// Head-to-head: does a stored learner history change what the Coach does, compared with a Coach that starts cold
// every time (which is what a general chatbot without structured memory amounts to)?
//   GEMINI_API_KEY=your_key flutter test test/headtohead_test.dart
// Two arms see the same pages. "cold" gets no history. "history" gets the one-line learner profile.
// Measured: (1) on the chain-rule slips, how often the flag reuses the student's stored pattern label, which is what lets the app
// count a habit as recurring; (2) false flags on correct pages, which history must NOT increase.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';
import 'eval_pages.dart';

const label = 'Forgets the inner derivative';
const profile = 'Level on "Chain rule": FAMILIAR. Slips seen before: "$label" x3 (not fixed yet). Retests: 0 passed, 1 failed.';

/// Free-tier keys allow only a few requests a minute: pace the calls and retry when the service says it is busy.
Future<List<Flag>?> spotPaced(Coach coach, Notebook nb, String prof) async {
  for (var attempt = 0;; attempt++) {
    await Future.delayed(const Duration(seconds: 7));
    try {
      return await coach.spot(nb.pages.first, nb, profile: prof);
    } on AiException catch (e) {
      if (e.message.contains('valid JSON')) return null; // counted as an error, not a flag
      if (attempt >= 4 || !e.message.contains('busy')) rethrow;
      await Future.delayed(const Duration(seconds: 30));
    }
  }
}

void main() {
  final key = Platform.environment['GEMINI_API_KEY'] ?? '';
  test('history makes the Coach recognise a recurring habit without raising false alarms', () async {
    final coach = Coach(Ai(AiConfig(key: key), light: true));
    Future<(int, int, int, int)> run(String prof) async {
      var slips = 0, reused = 0, falseFlags = 0, errors = 0, i = 0;
      for (final p in evalPages.where((p) => p.concept == 'Chain rule' || !p.wrong).take(40)) {
        final nb = Notebook(id: 'n${i++}', title: p.concept, concept: p.concept, pages: [NbPage(id: 'p', text: p.text)]);
        final flags = await spotPaced(coach, nb, p.concept == 'Chain rule' ? prof : '');
        if (flags == null) { errors++; continue; }
        if (p.wrong && p.concept == 'Chain rule') {
          slips++;
          if (flags.any((f) => f.pattern.toLowerCase().contains('inner derivative'))) reused++;
        }
        if (!p.wrong && flags.isNotEmpty) falseFlags++;
      }
      return (slips, reused, falseFlags, errors);
    }

    final cold = await run('');
    final warm = await run(profile);
    // ignore: avoid_print
    print('\n=== Head to head ===\n'
        'chain-rule slips: ${cold.$1}\n'
        'cold    reused the stored habit label: ${cold.$2}/${cold.$1}   false flags: ${cold.$3}   unusable replies: ${cold.$4}\n'
        'history reused the stored habit label: ${warm.$2}/${warm.$1}   false flags: ${warm.$3}   unusable replies: ${warm.$4}\n');
    expect(warm.$2, greaterThanOrEqualTo(cold.$2), reason: 'history should not make habit recognition worse');
    expect(warm.$3, lessThanOrEqualTo(cold.$3 + 1), reason: 'history must not raise false alarms');
  }, skip: key.isEmpty ? 'needs GEMINI_API_KEY' : false, timeout: const Timeout(Duration(minutes: 20)));
}
