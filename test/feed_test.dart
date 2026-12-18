import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/docview.dart';
import 'package:learnloop/src/services.dart';

Widget host(Widget c) => MaterialApp(home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: c)));

void main() {
  test('feed cards: keeps good ones, drops malformed ones, errors when none are usable', () {
    final out = feedCards([
      {'type': 'fact', 'title': 'Slope', 'text': 'A derivative is a slope.'},
      {'type': 'flash', 'title': 'What is f(x)=2x+1 at 3?', 'text': '7'},
      {'type': 'question', 'title': 'Q', 'text': 'why', 'options': ['a', 'b'], 'answer': 1},
      {'type': 'question', 'title': 'bad answer', 'options': ['a', 'b'], 'answer': 5},
      {'type': 'question', 'title': 'one option', 'options': ['a'], 'answer': 0},
      {'type': 'fact', 'title': 'no text', 'text': ''},
      {'type': 'video', 'title': 'x', 'text': 'y'},
      'junk',
    ]);
    expect(out.map((c) => c['type']), ['fact', 'flash', 'question']);
    expect(() => feedCards([]), throwsA(isA<AiException>()));
  });

  testWidgets('feed: swipe to the next card, flip a flashcard, answer a question and report the score once', (t) async {
    int? right, total;
    await t.pumpWidget(host(FeedView(const [
      {'type': 'fact', 'title': 'Slope', 'text': 'A derivative is a slope.'},
      {'type': 'flash', 'title': 'Derivative of x^2?', 'text': '2x'},
      {'type': 'question', 'title': 'Pick the slope', 'text': 'Because.', 'options': ['wrong', 'right'], 'answer': 1},
    ], onScore: (r, tt) { right = r; total = tt; })));
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('A derivative is a slope.'), findsOneWidget);
    await t.drag(find.byKey(const ValueKey('feed0')), const Offset(0, -500));
    await t.pumpAndSettle();
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('Tap to see the answer'), findsOneWidget);
    await t.tap(find.text('Derivative of x^2?'));
    await t.pump();
    expect(find.text('2x'), findsOneWidget);
    await t.tap(find.byTooltip('Next card'));
    await t.pumpAndSettle();
    expect(find.text('3 of 3'), findsOneWidget);
    expect(right, isNull);
    await t.tap(find.text('right'));
    await t.pump();
    expect(find.text('Because.'), findsOneWidget);
    expect((right, total), (1, 1));
  });
}
