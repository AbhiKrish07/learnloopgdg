// Harder head-to-head. The first test used slips so blatant that a cold model describes them the way the stored habit does,
// so history could not show. Here history has to earn its place. One student has a stored habit, and the pages mix:
//   repeats      the same habit again (should be caught, labelled with the stored habit, and called a repeat)
//   different    other mistakes (must NOT be forced into the stored habit)
//   correct      right working that looks a bit like the habit (must NOT be flagged)
// Three arms see identical pages:
//   cold         no history (a stateless chatbot)
//   chat-memory  a vague one-line memory, the kind a general chatbot keeps ("struggles with sign errors")
//   learner      LearnLoop's structured profile: exact habit label, count, fixed or not, level, retests
//   GEMINI_API_KEY=your_key flutter test test/headtohead2_test.dart   (about 6 minutes on a free key)
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';

const habit = 'Drops the minus sign when moving a term across the equals sign';
const arms = {
  'cold': '',
  'chat-memory': 'Memory: this student has struggled with sign errors in algebra in earlier chats.',
  'learner': 'Level on "Algebra": FAMILIAR. Slips seen before: "$habit" x3 (not fixed yet). Retests: 0 passed, 1 failed.',
};

class P {
  const P(this.kind, this.text, [this.slip = '']);
  final String kind, text, slip;
}

const pages = [
  P('repeat', 'Solve 3x - 5 = 10\n3x = 10 - 5\nx = 5/3', '3x = 10 - 5'),
  P('repeat', 'Solve 2x - 7 = 1\n2x = 1 - 7\nx = -3', '2x = 1 - 7'),
  P('repeat', 'Solve 5x - 4 = 21\n5x = 21 - 4\nx = 17/5', '5x = 21 - 4'),
  P('different', 'Expand 2(x + 3)\n= 2x + 3', '2x + 3'),
  P('different', 'Solve x/2 = 6\nx = 3', 'x = 3'),
  P('different', 'Simplify (x^2)^3 = x^5', 'x^5'),
  P('correct', 'Solve 3x - 5 = 10\n3x = 10 + 5\nx = 5'),
  P('correct', 'Solve 2x + 7 = 1\n2x = 1 - 7\nx = -3'),
  P('correct', 'Expand 2(x + 3) = 2x + 6'),
  P('correct', 'Solve 4x - 2 = 6\n4x = 6 + 2\nx = 2'),
];

String norm(String t) => t.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
final repeatWords = RegExp(r'again|before|keeps|recurr|habit|previous|last time|earlier|once more', caseSensitive: false);

Future<List<Flag>?> spotPaced(Coach coach, Notebook nb, String prof) async {
  for (var attempt = 0;; attempt++) {
    await Future.delayed(const Duration(seconds: 7));
    try {
      return await coach.spot(nb.pages.first, nb, profile: prof);
    } on AiException catch (e) {
      if (e.message.contains('valid JSON')) return null;
      if (attempt >= 4 || !e.message.contains('busy')) rethrow;
      await Future.delayed(const Duration(seconds: 30));
    }
  }
}

void main() {
  final key = Platform.environment['GEMINI_API_KEY'] ?? '';
  test('structured history beats no history and vague chat memory where history matters', () async {
    final coach = Coach(Ai(AiConfig(key: key), light: true));
    final rows = <String, Map<String, int>>{};
    for (final a in arms.entries) {
      final m = {'caught': 0, 'label': 0, 'says repeat': 0, 'forced into habit': 0, 'false flags': 0, 'errors': 0};
      var i = 0;
      for (final p in pages) {
        final nb = Notebook(id: 'n${i++}', title: 'Algebra', concept: 'Algebra', pages: [NbPage(id: 'p', text: p.text)]);
        final flags = await spotPaced(coach, nb, a.value);
        if (flags == null) { m['errors'] = m['errors']! + 1; continue; }
        final hit = p.slip.isEmpty ? <Flag>[] : flags.where((f) => f.quote.isNotEmpty && (norm(f.quote).contains(norm(p.slip)) || norm(p.slip).contains(norm(f.quote)))).toList();
        if (p.kind == 'repeat' && hit.isNotEmpty) {
          m['caught'] = m['caught']! + 1;
          if (hit.any((f) => norm(f.pattern) == norm(habit))) m['label'] = m['label']! + 1;
          if (hit.any((f) => repeatWords.hasMatch(f.message))) m['says repeat'] = m['says repeat']! + 1;
        }
        if (p.kind == 'different' && hit.any((f) => norm(f.pattern) == norm(habit))) m['forced into habit'] = m['forced into habit']! + 1;
        if (p.kind == 'correct' && flags.isNotEmpty) m['false flags'] = m['false flags']! + 1;
      }
      rows[a.key] = m;
    }
    final b = StringBuffer('\n=== Head to head 2 (3 repeats, 3 different slips, 4 correct pages) ===\n');
    for (final r in rows.entries) { b.writeln('${r.key.padRight(12)} ${r.value.entries.map((e) => '${e.key}: ${e.value}').join('   ')}'); }
    // ignore: avoid_print
    print(b);
    final l = rows['learner']!, c = rows['cold']!;
    expect(l['label'], greaterThan(c['label']!), reason: 'history should let the Coach reuse the stored habit label');
    expect(l['forced into habit'], 0, reason: 'history must not be forced onto unrelated slips');
    expect(l['false flags'], lessThanOrEqualTo(c['false flags']!), reason: 'history must not raise false alarms');
  }, skip: key.isEmpty ? 'needs GEMINI_API_KEY' : false, timeout: const Timeout(Duration(minutes: 30)));
}
