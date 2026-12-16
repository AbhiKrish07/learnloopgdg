// Runs every AI job against the real Gemini API. Skipped unless a key is provided:
//   GEMINI_API_KEY=your_key flutter test test/live_test.dart
// The key is read from the environment only; it is never printed.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';

void main() {
  final key = Platform.environment['GEMINI_API_KEY'] ?? '';
  final skip = key.isEmpty ? 'set GEMINI_API_KEY to run live checks' : null;
  final ai = Ai(AiConfig(key: key));
  final coach = Coach(ai);

  Notebook nb() => Notebook(id: 'n', title: 'Backprop', concept: 'Chain rule', sources: [
        Paper(id: 's1', title: 'Chain rule primer', kind: 'note', abstract: 'The derivative of f(g(x)) is f prime of g(x) times g prime of x. The inner derivative must always be multiplied in.'),
        Paper(id: 's2', title: 'Backprop primer', kind: 'note', abstract: 'Backpropagation applies the chain rule backwards through a computational graph, multiplying local gradients.'),
      ], pages: [NbPage(id: 'p', text: "d/dx sin(x^2) = cos(x^2)\nSo the answer is cos(x^2).")]);

  test('connects and answers JSON', () async {
    expect((await ai.json('Reply with {"ok":true}.', 'ping'))['ok'], true);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

  test('spotter flags the missing inner derivative, and not a correct page', () async {
    final bad = await coach.spot(nb().pages.first, nb());
    // ignore: avoid_print
    print('flags on wrong page: ${bad.map((f) => f.message).toList()}');
    expect(bad, isNotEmpty);
    final good = NbPage(id: 'g', text: "d/dx sin(x^2) = cos(x^2) * 2x");
    final none = await coach.spot(good, nb());
    // ignore: avoid_print
    print('flags on correct page: ${none.map((f) => f.message).toList()}');
    expect(none, isEmpty, reason: 'false positive on correct work');
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

  test('ask answers with valid citations only', () async {
    final m = await coach.ask(nb(), 'Why is my answer wrong and how does it relate to backprop?');
    // ignore: avoid_print
    print(m.text);
    expect(m.refs, isNotEmpty);
    expect(RegExp(r'\bE\d+\b').hasMatch(m.text), isFalse);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

  test('document, compare, flashcards, quiz, mindmap, simulation', () async {
    for (final k in ['briefing', 'compare']) {
      final a = await coach.document(k, nb());
      expect(a.data['text'], contains('['));
    }
    expect((await coach.flashcards(nb())).data['cards'], isNotEmpty);
    expect((await coach.quizArtifact(nb())).data['questions'], isNotEmpty);
    expect((await coach.mindmap(nb())).data['branches'], isNotEmpty);
    expect((await coach.simArtifact(nb(), 'quadratic function')).data['expr'], isNotEmpty);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));

  test('course outline and a lesson from a title', () async {
    final items = await coach.course('Calculus basics', 'Beginner', 'Steady', '');
    expect(items.length, greaterThan(5));
    await coach.fillLesson(items.first, 'Calculus basics');
    expect(items.first.questions.length, greaterThanOrEqualTo(3));
    // ignore: avoid_print
    print(items.first.concept);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('diagnose finds the broken step', () async {
    final r = await coach.diagnose('2x + 3 = 11\n2x = 14\nx = 7', 'Algebra');
    expect(r['break'], greaterThanOrEqualTo(0));
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));
}
